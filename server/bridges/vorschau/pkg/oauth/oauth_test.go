package oauth

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeAS: ein Authorization Server wie das User Management (DCR, PKCE S256, rotierende
// Refresh-Tokens, die nur einmal gelten).
type fakeAS struct {
	t   *testing.T
	srv *httptest.Server

	mu         sync.Mutex
	clientID   string
	registered map[string]any
	challenge  string
	code       string
	refresh    map[string]bool // gültige Refresh-Tokens
	issued     int
	refreshes  int
}

func newFakeAS(t *testing.T) *fakeAS {
	as := &fakeAS{t: t, refresh: map[string]bool{}}
	as.srv = httptest.NewServer(http.HandlerFunc(as.serve))
	t.Cleanup(as.srv.Close)
	return as
}

func (as *fakeAS) serve(w http.ResponseWriter, r *http.Request) {
	as.mu.Lock()
	defer as.mu.Unlock()
	base := as.srv.URL
	switch r.URL.Path {
	case "/.well-known/oauth-authorization-server":
		_ = json.NewEncoder(w).Encode(map[string]string{
			"issuer": base, "authorization_endpoint": base + "/api/v1/oauth/authorize",
			"token_endpoint": base + "/api/v1/oauth/token", "registration_endpoint": base + "/api/v1/oauth/register",
		})
	case "/api/v1/oauth/register":
		_ = json.NewDecoder(r.Body).Decode(&as.registered)
		as.clientID = "client-1"
		_ = json.NewEncoder(w).Encode(map[string]any{"client_id": as.clientID})
	case "/api/v1/oauth/token":
		as.token(w, r)
	default:
		w.WriteHeader(404)
	}
}

func (as *fakeAS) token(w http.ResponseWriter, r *http.Request) {
	if r.Header.Get("Content-Type") != "application/x-www-form-urlencoded" {
		w.WriteHeader(415)
		return
	}
	_ = r.ParseForm()
	if r.Form.Get("client_id") != as.clientID {
		w.WriteHeader(401)
		return
	}
	switch r.Form.Get("grant_type") {
	case "authorization_code":
		sum := sha256.Sum256([]byte(r.Form.Get("code_verifier")))
		if r.Form.Get("code") != as.code || base64.RawURLEncoding.EncodeToString(sum[:]) != as.challenge {
			w.WriteHeader(400)
			return
		}
		as.code = "" // einmalig
	case "refresh_token":
		if !as.refresh[r.Form.Get("refresh_token")] {
			w.WriteHeader(400)
			_, _ = io.WriteString(w, `{"error":"invalid_grant"}`)
			return
		}
		delete(as.refresh, r.Form.Get("refresh_token"))
		as.refreshes++
	default:
		w.WriteHeader(400)
		return
	}
	as.issued++
	rt := fmt.Sprintf("r%d", as.issued)
	as.refresh[rt] = true
	_ = json.NewEncoder(w).Encode(map[string]any{
		"access_token": fmt.Sprintf("a%d", as.issued), "refresh_token": rt,
		"token_type": "Bearer", "expires_in": 3600, "scope": "Forge:read",
	})
}

// browser spielt den Menschen: liest den Login-Link aus der Ausgabe, „meldet sich an“ und gibt
// die Adresse zurück, auf die der Browser springt.
type browser struct {
	as   *fakeAS
	out  *bytes.Buffer
	done bool
}

var linkRe = regexp.MustCompile(`https?://\S+/authorize\?\S+`)

func (b *browser) Read(p []byte) (int, error) {
	if b.done {
		return 0, io.EOF
	}
	b.done = true
	link, err := url.Parse(linkRe.FindString(b.out.String()))
	if err != nil {
		return 0, err
	}
	q := link.Query()
	if q.Get("code_challenge_method") != "S256" || q.Get("scope") != "Forge:read" || q.Get("client_id") != "client-1" {
		b.as.t.Errorf("Login-Link falsch: %s", link)
	}
	b.as.mu.Lock()
	b.as.challenge, b.as.code = q.Get("code_challenge"), "code-xyz"
	b.as.mu.Unlock()
	redirect := q.Get("redirect_uri") + "?code=code-xyz&state=" + url.QueryEscape(q.Get("state"))
	return copy(p, redirect+"\n"), nil
}

func login(t *testing.T, as *fakeAS, path string) {
	t.Helper()
	var out bytes.Buffer
	err := Login(context.Background(), as.srv.Client(), LoginOptions{
		Issuer: as.srv.URL, Scope: "Forge:read", RedirectURI: "http://127.0.0.1:8976/callback",
		ClientName: "Test", StatePath: path,
	}, &browser{as: as, out: &out}, &out)
	if err != nil {
		t.Fatalf("Login: %v\n%s", err, out.String())
	}
}

func TestLoginRegistersPublicClientAndSaves(t *testing.T) {
	as := newFakeAS(t)
	path := filepath.Join(t.TempDir(), "forge-oauth.json")
	login(t, as, path)

	if as.registered["token_endpoint_auth_method"] != "none" {
		t.Fatalf("kein öffentlicher Client: %v", as.registered)
	}
	s, err := Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if s.ClientID != "client-1" || s.RefreshToken != "r1" || s.AccessToken != "a1" || s.Scope != "Forge:read" {
		t.Fatalf("Stand falsch: %+v", s)
	}
	if fi, _ := os.Stat(path); fi.Mode().Perm() != 0o600 {
		t.Fatalf("Datei-Rechte %v", fi.Mode().Perm())
	}
}

func TestSourceRefreshesAndRotates(t *testing.T) {
	as := newFakeAS(t)
	path := filepath.Join(t.TempDir(), "forge-oauth.json")
	login(t, as, path)
	src, err := NewSource(path, as.srv.Client())
	if err != nil {
		t.Fatal(err)
	}
	ctx := context.Background()

	// Noch gültig: kein Refresh.
	if tok, err := src.Token(ctx, false); err != nil || tok != "a1" || as.refreshes != 0 {
		t.Fatalf("tok=%s err=%v refreshes=%d", tok, err, as.refreshes)
	}
	// Kurz vor Ablauf: Refresh, neues Refresh-Token sofort gespeichert.
	src.now = func() time.Time { return time.Now().Add(59 * time.Minute) }
	if tok, err := src.Token(ctx, false); err != nil || tok != "a2" {
		t.Fatalf("tok=%s err=%v", tok, err)
	}
	if s, _ := Load(path); s.RefreshToken != "r2" || s.AccessToken != "a2" {
		t.Fatalf("nicht gespeichert: %+v", s)
	}
	// Ein Neustart liest den neuen Stand.
	src2, _ := NewSource(path, as.srv.Client())
	if tok, _ := src2.Token(ctx, false); tok != "a2" {
		t.Fatalf("nach Neustart %s", tok)
	}
}

func TestSourceSerializesParallelRefreshes(t *testing.T) {
	as := newFakeAS(t)
	path := filepath.Join(t.TempDir(), "forge-oauth.json")
	login(t, as, path)
	src, _ := NewSource(path, as.srv.Client())

	// Jedes Refresh-Token gilt nur einmal; parallel dürfte sonst einer invalid_grant bekommen.
	var wg sync.WaitGroup
	errs := make(chan error, 8)
	for range 8 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if _, err := src.Token(context.Background(), true); err != nil {
				errs <- err
			}
		}()
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		t.Fatal(err)
	}
	if as.refreshes != 8 {
		t.Fatalf("refreshes=%d", as.refreshes)
	}
}

func TestSourceNeedsLoginWhenRefreshTokenIsGone(t *testing.T) {
	as := newFakeAS(t)
	path := filepath.Join(t.TempDir(), "forge-oauth.json")
	login(t, as, path)
	src, _ := NewSource(path, as.srv.Client())

	as.mu.Lock()
	as.refresh = map[string]bool{} // abgelaufen oder widerrufen
	as.mu.Unlock()
	if _, err := src.Token(context.Background(), true); !errors.Is(err, ErrLoginNeeded) {
		t.Fatalf("err=%v", err)
	}
	// Ohne Datei: ebenfalls Login nötig.
	if _, err := NewSource(filepath.Join(t.TempDir(), "fehlt.json"), nil); !errors.Is(err, ErrLoginNeeded) {
		t.Fatalf("err=%v", err)
	}
}

func TestCodeFromRedirect(t *testing.T) {
	cases := []struct {
		in, state, code string
		fail            bool
	}{
		{in: "http://127.0.0.1:8976/callback?code=abc&state=s1", state: "s1", code: "abc"},
		{in: "  abc  ", state: "s1", code: "abc"},
		{in: "http://127.0.0.1:8976/callback?code=abc&state=anders", state: "s1", fail: true},
		{in: "http://127.0.0.1:8976/callback?error=access_denied&state=s1", state: "s1", fail: true},
		{in: "http://127.0.0.1:8976/callback?state=s1", state: "s1", fail: true},
		{in: "", state: "s1", fail: true},
	}
	for _, c := range cases {
		code, err := CodeFromRedirect(c.in, c.state)
		if (err != nil) != c.fail || (!c.fail && code != c.code) {
			t.Errorf("%q: code=%q err=%v", c.in, code, err)
		}
	}
	if !strings.Contains(AuthorizeURL(&Metadata{AuthorizationEndpoint: "https://x/a"}, "c", "r", "", "s", "ch"), "code_challenge=ch") {
		t.Error("AuthorizeURL ohne Challenge")
	}
}
