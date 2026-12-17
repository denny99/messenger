// Package oauth: Anmeldung am deltastone User Management per OAuth 2.1 (Authorization Code mit
// PKCE, öffentlicher Client per Dynamic Client Registration) und ein Token-Lieferant, der das
// Access-Token selbst erneuert.
//
// Das Access-Token ist ein normaler Session-JWT, den jede deltastone-App annimmt (Laufzeit
// AUTH_DURATION des User Managements, Standard 1 h). Das Refresh-Token gilt nur einmal: jeder
// Refresh liefert ein neues, das sofort gespeichert wird. Es läuft gleitend 30 Tage, der Client
// 180 Tage; KeepAlive erneuert regelmäßig, damit beides nicht ausläuft, auch ohne Forge-Links.
package oauth

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// ErrLoginNeeded: kein gültiges Refresh-Token mehr; einmal neu anmelden (vorschau -forge-login).
var ErrLoginNeeded = errors.New("OAuth-Anmeldung fehlt oder ist abgelaufen: neu anmelden mit -forge-login")

// Metadata: die Teile der Authorization-Server-Metadaten (RFC 8414), die der Dienst braucht.
type Metadata struct {
	Issuer                string `json:"issuer"`
	AuthorizationEndpoint string `json:"authorization_endpoint"`
	TokenEndpoint         string `json:"token_endpoint"`
	RegistrationEndpoint  string `json:"registration_endpoint"`
}

// State: was zwischen Starts erhalten bleibt (JSON-Datei, nur für UID 1337 lesbar).
type State struct {
	Issuer        string    `json:"issuer"`
	TokenEndpoint string    `json:"token_endpoint"`
	ClientID      string    `json:"client_id"`
	RedirectURI   string    `json:"redirect_uri"`
	Scope         string    `json:"scope,omitempty"`
	RefreshToken  string    `json:"refresh_token"`
	AccessToken   string    `json:"access_token,omitempty"`
	Expiry        time.Time `json:"expiry,omitempty"`
}

// Load liest den gespeicherten Stand. Fehlt die Datei, kommt ErrLoginNeeded.
func Load(path string) (*State, error) {
	raw, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, ErrLoginNeeded
	}
	if err != nil {
		return nil, err
	}
	var s State
	if err := json.Unmarshal(raw, &s); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if s.RefreshToken == "" || s.TokenEndpoint == "" || s.ClientID == "" {
		return nil, ErrLoginNeeded
	}
	return &s, nil
}

// Save schreibt den Stand atomar (temporäre Datei + rename), damit ein Absturz mitten im
// Schreiben das Refresh-Token nicht zerstört.
func (s *State) Save(path string) error {
	raw, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), ".oauth-*.json")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return err
	}
	if _, err := tmp.Write(raw); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Sync(); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}

// Discover liest /.well-known/oauth-authorization-server des Issuers.
func Discover(ctx context.Context, hc *http.Client, issuer string) (*Metadata, error) {
	issuer = strings.TrimRight(issuer, "/")
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, issuer+"/.well-known/oauth-authorization-server", nil)
	if err != nil {
		return nil, err
	}
	var m Metadata
	if err := doJSON(hc, req, &m); err != nil {
		return nil, fmt.Errorf("OAuth-Metadaten: %w", err)
	}
	if m.AuthorizationEndpoint == "" || m.TokenEndpoint == "" || m.RegistrationEndpoint == "" {
		return nil, errors.New("OAuth-Metadaten unvollständig")
	}
	return &m, nil
}

// Register legt einen öffentlichen Client an (ohne Secret, PKCE schützt den Code).
func Register(ctx context.Context, hc *http.Client, m *Metadata, clientName, redirectURI string) (string, error) {
	body, _ := json.Marshal(map[string]any{
		"client_name":                clientName,
		"redirect_uris":              []string{redirectURI},
		"token_endpoint_auth_method": "none",
		"grant_types":                []string{"authorization_code", "refresh_token"},
		"response_types":             []string{"code"},
	})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, m.RegistrationEndpoint, bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")
	var out struct {
		ClientID string `json:"client_id"`
	}
	if err := doJSON(hc, req, &out); err != nil {
		return "", fmt.Errorf("Client-Registrierung: %w", err)
	}
	if out.ClientID == "" {
		return "", errors.New("Client-Registrierung: keine client_id")
	}
	return out.ClientID, nil
}

// PKCE liefert Verifier und S256-Challenge.
func PKCE() (verifier, challenge string) {
	verifier = randomString(48)
	sum := sha256.Sum256([]byte(verifier))
	return verifier, base64.RawURLEncoding.EncodeToString(sum[:])
}

// RandomState: Zufallswert für den state-Parameter.
func RandomState() string { return randomString(24) }

func randomString(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}

// AuthorizeURL: der Link, den der Mensch im Browser öffnet.
func AuthorizeURL(m *Metadata, clientID, redirectURI, scope, state, challenge string) string {
	q := url.Values{
		"response_type":         {"code"},
		"client_id":             {clientID},
		"redirect_uri":          {redirectURI},
		"state":                 {state},
		"code_challenge":        {challenge},
		"code_challenge_method": {"S256"},
	}
	if scope != "" {
		q.Set("scope", scope)
	}
	sep := "?"
	if strings.Contains(m.AuthorizationEndpoint, "?") {
		sep = "&"
	}
	return m.AuthorizationEndpoint + sep + q.Encode()
}

// CodeFromRedirect liest code aus der Adresse, auf die der Browser nach dem Login springt, und
// prüft state. Akzeptiert auch nur den Code selbst.
func CodeFromRedirect(pasted, wantState string) (string, error) {
	pasted = strings.TrimSpace(pasted)
	if pasted == "" {
		return "", errors.New("nichts eingefügt")
	}
	if !strings.Contains(pasted, "://") && !strings.Contains(pasted, "?") {
		return pasted, nil
	}
	u, err := url.Parse(pasted)
	if err != nil {
		return "", fmt.Errorf("Adresse nicht lesbar: %w", err)
	}
	q := u.Query()
	if e := q.Get("error"); e != "" {
		return "", fmt.Errorf("Anmeldung abgelehnt: %s %s", e, q.Get("error_description"))
	}
	if q.Get("state") != wantState {
		return "", errors.New("state passt nicht: bitte die Adresse aus genau diesem Login einfügen")
	}
	if q.Get("code") == "" {
		return "", errors.New("kein code in der Adresse")
	}
	return q.Get("code"), nil
}

// tokenResponse: Antwort des Token-Endpoints.
type tokenResponse struct {
	AccessToken  string `json:"access_token"`
	RefreshToken string `json:"refresh_token"`
	ExpiresIn    int    `json:"expires_in"`
	Scope        string `json:"scope"`
}

// Exchange tauscht den Code gegen Tokens und schreibt sie in s.
func Exchange(ctx context.Context, hc *http.Client, s *State, code, verifier string) error {
	return requestTokens(ctx, hc, s, url.Values{
		"grant_type":    {"authorization_code"},
		"code":          {code},
		"redirect_uri":  {s.RedirectURI},
		"client_id":     {s.ClientID},
		"code_verifier": {verifier},
	})
}

func requestTokens(ctx context.Context, hc *http.Client, s *State, form url.Values) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.TokenEndpoint, strings.NewReader(form.Encode()))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	var out tokenResponse
	if err := doJSON(hc, req, &out); err != nil {
		var he *HTTPError
		// RFC 6749 §5.2: invalid_grant kommt als 400; Refresh-Token verbraucht, abgelaufen oder widerrufen.
		if errors.As(err, &he) && (he.Status == http.StatusBadRequest || he.Status == http.StatusUnauthorized) {
			return fmt.Errorf("%w (%v)", ErrLoginNeeded, err)
		}
		return err
	}
	if out.AccessToken == "" || out.RefreshToken == "" {
		return errors.New("Token-Antwort ohne access_token oder refresh_token")
	}
	s.AccessToken, s.RefreshToken = out.AccessToken, out.RefreshToken
	if out.Scope != "" {
		s.Scope = out.Scope
	}
	lifetime := time.Duration(out.ExpiresIn) * time.Second
	if lifetime <= 0 {
		lifetime = time.Hour
	}
	s.Expiry = time.Now().Add(lifetime)
	return nil
}

// Source liefert ein gültiges Access-Token und erneuert es bei Bedarf. Sicher für mehrere
// Goroutinen: es läuft immer nur ein Refresh, weil ein Refresh-Token nur einmal gilt.
type Source struct {
	path string
	http *http.Client

	mu    sync.Mutex
	state *State
	now   func() time.Time
}

// Erneuern, wenn das Token in weniger als dieser Zeit abläuft.
const refreshMargin = 2 * time.Minute

// NewSource lädt den gespeicherten Stand aus path.
func NewSource(path string, hc *http.Client) (*Source, error) {
	s, err := Load(path)
	if err != nil {
		return nil, err
	}
	return &Source{path: path, http: hc, state: s, now: time.Now}, nil
}

// Token liefert ein Access-Token; renew erzwingt einen Refresh (z. B. nach einem 401).
func (src *Source) Token(ctx context.Context, renew bool) (string, error) {
	src.mu.Lock()
	defer src.mu.Unlock()
	if !renew && src.state.AccessToken != "" && src.now().Add(refreshMargin).Before(src.state.Expiry) {
		return src.state.AccessToken, nil
	}
	if err := src.refreshLocked(ctx); err != nil {
		return "", err
	}
	return src.state.AccessToken, nil
}

// refreshLocked tauscht das Refresh-Token. Der neue Stand wird gespeichert, bevor das Token
// benutzt wird: das alte Refresh-Token ist ab jetzt verbraucht.
func (src *Source) refreshLocked(ctx context.Context) error {
	next := *src.state
	err := requestTokens(ctx, src.http, &next, url.Values{
		"grant_type":    {"refresh_token"},
		"refresh_token": {src.state.RefreshToken},
		"client_id":     {src.state.ClientID},
	})
	if err != nil {
		return err
	}
	src.state = &next
	if err := next.Save(src.path); err != nil {
		return fmt.Errorf("neues Refresh-Token nicht gespeichert (nach Neustart neu anmelden): %w", err)
	}
	return nil
}

// KeepAlive erneuert in festen Abständen, damit Refresh-Token (30 Tage) und Client (180 Tage)
// auch ohne Forge-Links nicht auslaufen. Fehler gehen an report; endet mit ctx.
func (src *Source) KeepAlive(ctx context.Context, every time.Duration, report func(error)) {
	t := time.NewTicker(every)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
			if _, err := src.Token(ctx, true); err != nil && ctx.Err() == nil {
				report(err)
			}
		}
	}
}

// HTTPError: Antwort außerhalb von 2xx. Der Body wird nie geloggt (kann Tokens enthalten).
type HTTPError struct {
	Status int
	URL    string
}

func (e *HTTPError) Error() string { return fmt.Sprintf("HTTP %d von %s", e.Status, e.URL) }

func doJSON(hc *http.Client, req *http.Request, out any) error {
	req.Header.Set("Accept", "application/json")
	req.Header.Set("User-Agent", "vorschau-dienst/0.1")
	resp, err := hc.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 1<<16))
		return &HTTPError{Status: resp.StatusCode, URL: req.URL.Scheme + "://" + req.URL.Host + req.URL.Path}
	}
	return json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(out)
}
