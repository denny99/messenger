package api

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/rs/zerolog"

	"vorschau/pkg/cards"
	"vorschau/pkg/providers"
)

// fakeProvider: kennt Links auf forge.test; /ticket/ gibt eine Karte, alles andere {}.
type fakeProvider struct{ calls int }

func (p *fakeProvider) Name() string { return "fake" }
func (p *fakeProvider) Matches(link string) bool {
	return strings.HasPrefix(link, "https://forge.test/")
}
func (p *fakeProvider) Fetch(_ context.Context, link string) (*providers.Preview, error) {
	p.calls++
	if strings.Contains(link, "/ticket/") {
		return &providers.Preview{CardsV2: []cards.Card{{"cardId": "x", "card": map[string]any{"header": map[string]any{"title": "OMNI-7"}}}}}, nil
	}
	return nil, providers.ErrNoPreview
}

func setup(t *testing.T) (*httptest.Server, *fakeProvider, *int) {
	t.Helper()
	whoamis := 0
	hs := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/_matrix/client/v3/account/whoami" {
			w.WriteHeader(404)
			return
		}
		whoamis++
		switch r.Header.Get("Authorization") {
		case "Bearer denny":
			_, _ = io.WriteString(w, `{"user_id":"@denny:family-price.de"}`)
		case "Bearer fremd":
			_, _ = io.WriteString(w, `{"user_id":"@x:example.org"}`)
		default:
			w.WriteHeader(401)
			_, _ = io.WriteString(w, `{"errcode":"M_UNKNOWN_TOKEN"}`)
		}
	}))
	t.Cleanup(hs.Close)
	p := &fakeProvider{}
	allowed := func(u string) bool { return strings.HasSuffix(u, ":family-price.de") }
	srv := httptest.NewServer(New(hs.URL, allowed, []providers.Provider{p}, hs.Client(), zerolog.Nop()).Handler())
	t.Cleanup(srv.Close)
	return srv, p, &whoamis
}

func post(t *testing.T, srv *httptest.Server, token, body string) (int, map[string]any) {
	t.Helper()
	req, _ := http.NewRequest(http.MethodPost, srv.URL+Path, strings.NewReader(body))
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	resp, err := srv.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var out map[string]any
	_ = json.NewDecoder(resp.Body).Decode(&out)
	return resp.StatusCode, out
}

func TestPreviewAuth(t *testing.T) {
	srv, p, _ := setup(t)
	for _, c := range []struct {
		token, errcode string
		status         int
	}{
		{"", "M_MISSING_TOKEN", 401},
		{"falsch", "M_UNKNOWN_TOKEN", 401},
		{"fremd", "M_FORBIDDEN", 403},
	} {
		status, out := post(t, srv, c.token, `{"url":"https://forge.test/ticket/1"}`)
		if status != c.status || out["errcode"] != c.errcode {
			t.Errorf("token %q: %d %v", c.token, status, out)
		}
	}
	if p.calls != 0 {
		t.Fatalf("Anbieter ohne Zugriff gefragt: %d", p.calls)
	}
}

func TestPreviewCards(t *testing.T) {
	srv, _, whoamis := setup(t)

	status, out := post(t, srv, "denny", `{"url":"https://forge.test/ticket/1"}`)
	if status != 200 || out["url"] != "https://forge.test/ticket/1" {
		t.Fatalf("%d %v", status, out)
	}
	raw, _ := json.Marshal(out["cardsV2"])
	if !strings.Contains(string(raw), "OMNI-7") {
		t.Fatalf("Karte fehlt: %s", raw)
	}
	// Bekannt, aber keine Karte → {}; fremder Link → {}.
	for _, url := range []string{"https://forge.test/settings", "https://example.org/x"} {
		if status, out := post(t, srv, "denny", `{"url":"`+url+`"}`); status != 200 || len(out) != 0 {
			t.Errorf("%s: %d %v", url, status, out)
		}
	}
	// Kaputter Body → 400.
	if status, out := post(t, srv, "denny", `nicht json`); status != 400 || out["errcode"] != "M_BAD_JSON" {
		t.Errorf("Body: %d %v", status, out)
	}
	// Das Token wurde nur einmal beim Homeserver geprüft.
	if *whoamis != 1 {
		t.Fatalf("whoami %d mal", *whoamis)
	}
}

func TestOnlyPost(t *testing.T) {
	srv, _, _ := setup(t)
	resp, err := srv.Client().Get(srv.URL + Path)
	if err != nil {
		t.Fatal(err)
	}
	resp.Body.Close()
	if resp.StatusCode != http.StatusMethodNotAllowed {
		t.Fatalf("GET: %d", resp.StatusCode)
	}
}
