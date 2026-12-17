package providers

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func cardJSON(t *testing.T, p *Preview) string {
	t.Helper()
	raw, err := json.Marshal(p.CardsV2)
	if err != nil {
		t.Fatal(err)
	}
	return string(raw)
}

func TestForgeAPI(t *testing.T) {
	logins := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/api/v1/auth/login":
			if r.Method != http.MethodPost || !strings.HasPrefix(r.Header.Get("Authorization"), "Basic ") {
				w.WriteHeader(400)
				return
			}
			logins++
			_, _ = io.WriteString(w, `{"jwtToken":"jwt-1"}`)
		case "/api/v1/tickets/6650abc":
			if r.Method != http.MethodGet || r.Header.Get("Authorization") != "Bearer jwt-1" {
				w.WriteHeader(401)
				return
			}
			_, _ = io.WriteString(w, `{"_id":"6650abc","ticketKey":"OMNI-7","title":"Karten im Messenger","status":"inProgress","priority":"hoch","type":"task"}`)
		default:
			w.WriteHeader(404)
		}
	}))
	defer srv.Close()

	f := NewForge(ForgeConfig{BaseURL: srv.URL, Hosts: []string{"forge.deltastone.com"}, Username: "leser", Password: "x"}, srv.Client())
	link := "https://forge.deltastone.com/ticket/6650abc"
	if !f.Matches(link) || f.Matches("https://forge.deltastone.com/wiki-pages/p/s") || f.Matches("https://example.com/ticket/1") {
		t.Fatal("Matches falsch")
	}
	p, err := f.Fetch(context.Background(), link)
	if err != nil {
		t.Fatal(err)
	}
	got := cardJSON(t, p)
	for _, want := range []string{`"title":"OMNI-7"`, `"subtitle":"Karten im Messenger"`, `"text":"In Arbeit"`, `"text":"Hoch"`, `"text":"Aufgabe"`, `"In Forge öffnen"`, `"url":"` + link + `"`} {
		if !strings.Contains(got, want) {
			t.Errorf("Karte ohne %s: %s", want, got)
		}
	}
	// Zweiter Abruf nutzt das gemerkte Token.
	if _, err := f.Fetch(context.Background(), link); err != nil || logins != 1 {
		t.Fatalf("logins=%d err=%v", logins, err)
	}
}

func TestForgeEndpoint(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer geheim" {
			w.WriteHeader(401)
			return
		}
		var body struct{ URL string }
		_ = json.NewDecoder(r.Body).Decode(&body)
		if strings.Contains(body.URL, "/ticket/") {
			_, _ = io.WriteString(w, `{"cardsV2":[{"cardId":"x","card":{"header":{"title":"OMNI-7"}}}]}`)
			return
		}
		_, _ = io.WriteString(w, `{}`)
	}))
	defer srv.Close()
	f := NewForge(ForgeConfig{BaseURL: "https://forge.deltastone.com", PreviewURL: srv.URL, PreviewToken: "geheim"}, srv.Client())
	if !f.Matches("https://forge.deltastone.com/wiki-pages/p/s") {
		t.Fatal("mit Endpoint entscheidet Forge, also alle Pfade")
	}
	p, err := f.Fetch(context.Background(), "https://forge.deltastone.com/ticket/1")
	if err != nil || !strings.Contains(cardJSON(t, p), "OMNI-7") {
		t.Fatalf("p=%v err=%v", p, err)
	}
	if _, err := f.Fetch(context.Background(), "https://forge.deltastone.com/dashboard"); !errors.Is(err, ErrNoPreview) {
		t.Fatalf("{} muss ErrNoPreview sein, war %v", err)
	}
}

// fakeBearer: liefert erst ein abgelaufenes, nach renew ein frisches Token.
type fakeBearer struct{ renewals int }

func (b *fakeBearer) Token(_ context.Context, renew bool) (string, error) {
	if renew {
		b.renewals++
	}
	if b.renewals > 0 {
		return "neu", nil
	}
	return "alt", nil
}

func TestForgeEndpointOAuth(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer neu" {
			w.WriteHeader(401)
			return
		}
		_, _ = io.WriteString(w, `{"cardsV2":[{"cardId":"x","card":{"header":{"title":"OMNI-7"}}}]}`)
	}))
	defer srv.Close()
	// Ohne preview_token: OAuth allein reicht für den Endpoint.
	cfg := ForgeConfig{BaseURL: "https://forge.deltastone.com", PreviewURL: srv.URL, OAuth: ForgeOAuthConfig{Issuer: "https://user.deltastone.com"}}
	if !cfg.Configured() {
		t.Fatal("OAuth + preview_url muss als Zugang zählen")
	}
	f := NewForge(cfg, srv.Client())
	b := &fakeBearer{}
	f.UseOAuth(b)
	if !f.Matches("https://forge.deltastone.com/wiki-pages/p/s") {
		t.Fatal("mit OAuth entscheidet Forge, also alle Pfade")
	}
	// 401 auf das alte Token: einmal erneuern und neu versuchen.
	p, err := f.Fetch(context.Background(), "https://forge.deltastone.com/ticket/1")
	if err != nil || !strings.Contains(cardJSON(t, p), "OMNI-7") || b.renewals != 1 {
		t.Fatalf("p=%v err=%v renewals=%d", p, err, b.renewals)
	}
}

func TestGitHub(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer gh" {
			w.WriteHeader(401)
			return
		}
		switch r.URL.Path {
		case "/repos/denny99/messenger/pulls/12":
			_, _ = io.WriteString(w, `{"number":12,"title":"Vorschau-Dienst","state":"closed","merged":true,"user":{"login":"denny99"},"head":{"ref":"feat/x"},"base":{"ref":"main"},"changed_files":3,"additions":10,"deletions":2,"labels":[{"name":"server"}]}`)
		case "/repos/denny99/messenger/issues/5":
			_, _ = io.WriteString(w, `{"number":5,"title":"Bug","state":"open","user":{"login":"denny99"},"comments":2}`)
		case "/repos/denny99/messenger/commits/2349ad03f":
			_, _ = io.WriteString(w, `{"sha":"2349ad03f0000","commit":{"message":"feat: Karten\n\nLänger erklärt.","author":{"name":"Denny","date":"2026-12-17T10:00:00Z"}},"author":{"login":"denny99"},"files":[{},{}],"stats":{"additions":5,"deletions":1}}`)
		default:
			w.WriteHeader(404)
		}
	}))
	defer srv.Close()
	g := NewGitHub(GitHubConfig{Token: "gh", Owners: []string{"denny99"}, APIBase: srv.URL}, srv.Client())

	if g.Matches("https://github.com/other/repo/pull/1") || g.Matches("https://github.com/denny99/messenger") || g.Matches("https://github.com/denny99/messenger/issues/abc") {
		t.Fatal("Matches zu weit")
	}
	for link, want := range map[string][]string{
		"https://github.com/denny99/messenger/pull/12/files":           {`"title":"#12 Vorschau-Dienst"`, `"text":"Gemergt"`, `feat/x → main`, `3 Dateien, +10 −2`},
		"https://github.com/denny99/messenger/issues/5#issuecomment-1": {`"title":"#5 Bug"`, `"text":"Offen"`, `"text":"2"`},
		"https://github.com/denny99/messenger/commit/2349ad03f":        {`"title":"feat: Karten"`, `Commit 2349ad0`, `Länger erklärt.`, `"text":"17.12.2026 11:00"`},
	} {
		if !g.Matches(link) {
			t.Fatalf("%s nicht erkannt", link)
		}
		p, err := g.Fetch(context.Background(), link)
		if err != nil {
			t.Fatalf("%s: %v", link, err)
		}
		got := cardJSON(t, p)
		for _, w := range want {
			if !strings.Contains(got, w) {
				t.Errorf("%s: Karte ohne %s: %s", link, w, got)
			}
		}
	}
	if _, err := g.Fetch(context.Background(), "https://github.com/denny99/messenger/pull/99"); !errors.Is(err, ErrNoPreview) {
		t.Fatalf("404 muss ErrNoPreview sein, war %v", err)
	}
}
