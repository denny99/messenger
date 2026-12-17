package providers

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"sync"
	"time"

	"vorschau/pkg/cards"
)

// ForgeConfig: Zugang zu Forge (Produktion, nur lesen).
//
// Zwei Wege, der erste gesetzte gewinnt:
//  1. preview_url + Anmeldung: POST /api/integrations/link-preview in Forge liefert für eine
//     URL die fertige Google-Chat-Karte (gleicher Kartenbauer wie die Google-Chat-Vorschau).
//     Angemeldet wird per OAuth am User Management (oauth.issuer, einmal -forge-login, danach
//     erneuert der Dienst selbst) oder mit einem festen deltastone-API-Token (preview_token).
//     OAuth gewinnt, wenn beides gesetzt ist. Siehe docs/forge-endpoint.md.
//  2. username + password: ein deltastone-Nutzer, der nur lesen darf. Der Dienst meldet sich
//     per Basic-Auth an (POST /api/v1/auth/login), liest GET /api/v1/tickets/:id und baut die
//     Karte selbst nach dem Muster von Forge. Nur Ticket-Links.
type ForgeConfig struct {
	BaseURL      string           `yaml:"base_url"`
	Hosts        []string         `yaml:"hosts"`
	PreviewURL   string           `yaml:"preview_url"`
	PreviewToken string           `yaml:"preview_token"`
	OAuth        ForgeOAuthConfig `yaml:"oauth"`
	Username     string           `yaml:"username"`
	Password     string           `yaml:"password"`
}

// ForgeOAuthConfig: Anmeldung für den Forge-Endpoint per OAuth am deltastone User Management.
type ForgeOAuthConfig struct {
	// Issuer, z. B. https://user.deltastone.com. Leer = kein OAuth.
	Issuer string `yaml:"issuer"`
	// Scope, Standard Forge:read (nur lesen, nur Forge).
	Scope string `yaml:"scope"`
	// Datei für Client und Tokens, Standard /data/forge-oauth.json.
	StateFile string `yaml:"state_file"`
	// Redirect nach dem Login; läuft nirgends, die Adresse wird kopiert.
	RedirectURI string `yaml:"redirect_uri"`
}

// Enabled: ist OAuth für Forge eingestellt?
func (c ForgeOAuthConfig) Enabled() bool { return c.Issuer != "" }

// Configured: ist überhaupt ein Zugang gesetzt?
func (c ForgeConfig) Configured() bool {
	return (c.PreviewURL != "" && (c.PreviewToken != "" || c.OAuth.Enabled())) || (c.Username != "" && c.Password != "")
}

// Bearer liefert ein Access-Token; renew erzwingt ein neues (nach einem 401).
type Bearer interface {
	Token(ctx context.Context, renew bool) (string, error)
}

type Forge struct {
	cfg    ForgeConfig
	http   *http.Client
	bearer Bearer // OAuth für den Endpoint; nil = preview_token

	mu       sync.Mutex
	jwt      string
	jwtUntil time.Time
}

func NewForge(cfg ForgeConfig, hc *http.Client) *Forge {
	if cfg.BaseURL == "" {
		cfg.BaseURL = "https://forge.deltastone.com"
	}
	cfg.BaseURL = strings.TrimRight(cfg.BaseURL, "/")
	if len(cfg.Hosts) == 0 {
		if u, err := url.Parse(cfg.BaseURL); err == nil {
			cfg.Hosts = []string{u.Hostname()}
		}
	}
	return &Forge{cfg: cfg, http: hc}
}

// UseOAuth meldet den Endpoint-Weg per OAuth an statt mit preview_token.
func (f *Forge) UseOAuth(b Bearer) { f.bearer = b }

func (f *Forge) Name() string { return "forge" }

func (f *Forge) hostOK(link string) (*url.URL, bool) {
	u, err := url.Parse(link)
	if err != nil {
		return nil, false
	}
	for _, h := range f.cfg.Hosts {
		if strings.EqualFold(u.Hostname(), h) {
			return u, true
		}
	}
	return nil, false
}

var forgeTicketPath = regexp.MustCompile(`^/ticket/([A-Za-z0-9_-]+)/?$`)

func (f *Forge) Matches(link string) bool {
	u, ok := f.hostOK(link)
	if !ok {
		return false
	}
	if f.usesEndpoint() {
		// Forge entscheidet selbst; {} heißt „keine Vorschau“.
		return strings.Trim(u.Path, "/") != ""
	}
	return forgeTicketPath.MatchString(u.Path)
}

func (f *Forge) usesEndpoint() bool {
	return f.cfg.PreviewURL != "" && (f.bearer != nil || f.cfg.PreviewToken != "")
}

func (f *Forge) Fetch(ctx context.Context, link string) (*Preview, error) {
	if f.usesEndpoint() {
		return f.fetchEndpoint(ctx, link)
	}
	return f.fetchTicket(ctx, link)
}

// --- Weg 1: Forge-Endpoint mit OAuth oder API-Token --------------------------

func (f *Forge) fetchEndpoint(ctx context.Context, link string) (*Preview, error) {
	var out struct {
		CardsV2 []cards.Card `json:"cardsV2"`
	}
	// Mit OAuth einmal neu versuchen, wenn Forge das Token ablehnt (z. B. Sitzung beendet).
	attempts := 1
	if f.bearer != nil {
		attempts = 2
	}
	for attempt := 0; attempt < attempts; attempt++ {
		token := f.cfg.PreviewToken
		if f.bearer != nil {
			var err error
			if token, err = f.bearer.Token(ctx, attempt > 0); err != nil {
				return nil, err
			}
		}
		body, _ := json.Marshal(map[string]string{"url": link})
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, f.cfg.PreviewURL, bytes.NewReader(body))
		if err != nil {
			return nil, err
		}
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+token)
		err = doJSON(f.http, req, &out)
		if he, ok := err.(*HTTPError); ok && he.Status == http.StatusUnauthorized && attempt+1 < attempts {
			continue
		}
		if err != nil {
			return nil, err
		}
		break
	}
	if len(out.CardsV2) == 0 {
		return nil, ErrNoPreview
	}
	return &Preview{CardsV2: out.CardsV2}, nil
}

// --- Weg 2: normale API mit Lese-Nutzer -------------------------------------

func (f *Forge) token(ctx context.Context, renew bool) (string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if !renew && f.jwt != "" && time.Now().Before(f.jwtUntil) {
		return f.jwt, nil
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, f.cfg.BaseURL+"/api/v1/auth/login",
		strings.NewReader(`{"skipCsrf":true}`))
	if err != nil {
		return "", err
	}
	basic := base64.StdEncoding.EncodeToString([]byte(f.cfg.Username + ":" + f.cfg.Password))
	req.Header.Set("Authorization", "Basic "+basic)
	req.Header.Set("Content-Type", "application/json")
	var out struct {
		JwtToken string `json:"jwtToken"`
	}
	if err := doJSON(f.http, req, &out); err != nil {
		return "", fmt.Errorf("forge-login: %w", err)
	}
	if out.JwtToken == "" {
		return "", fmt.Errorf("forge-login: kein jwtToken in der Antwort")
	}
	f.jwt = out.JwtToken
	// Laufzeit des Tokens ist unbekannt; nach einer Stunde oder bei 401 neu anmelden.
	f.jwtUntil = time.Now().Add(time.Hour)
	return f.jwt, nil
}

// ForgeTicket: die Felder, die die Karte braucht.
type ForgeTicket struct {
	TicketKey string `json:"ticketKey"`
	Title     string `json:"title"`
	Status    string `json:"status"`
	Priority  string `json:"priority"`
	Type      string `json:"type"`
}

func (f *Forge) fetchTicket(ctx context.Context, link string) (*Preview, error) {
	u, _ := f.hostOK(link)
	m := forgeTicketPath.FindStringSubmatch(u.Path)
	if m == nil {
		return nil, ErrNoPreview
	}
	var t ForgeTicket
	for attempt := 0; attempt < 2; attempt++ {
		jwt, err := f.token(ctx, attempt > 0)
		if err != nil {
			return nil, err
		}
		req, err := http.NewRequestWithContext(ctx, http.MethodGet,
			f.cfg.BaseURL+"/api/v1/tickets/"+url.PathEscape(m[1]), nil)
		if err != nil {
			return nil, err
		}
		req.Header.Set("Authorization", "Bearer "+jwt)
		err = doJSON(f.http, req, &t)
		if he, ok := err.(*HTTPError); ok && he.Status == http.StatusUnauthorized && attempt == 0 {
			continue
		}
		if err != nil {
			return nil, err
		}
		break
	}
	return &Preview{CardsV2: ForgeTicketCard(t, link)}, nil
}

// Deutsche Bezeichnungen wie in Forge (apps/frontend/src/assets/i18n/de.json).
var (
	forgeStatus = map[string]string{
		"toDo": "Zu erledigen", "onHold": "Wartend", "inProgress": "In Arbeit", "completed": "Implementiert",
		"automatedTesting": "Automatisierte Tests", "inReview": "In Review", "pullRequestOpen": "PR offen",
		"testEnvironment": "Test-Umgebung", "done": "Fertig", "cancelled": "Abgebrochen",
		"waitingForFeedback": "Wartet auf Rückmeldung",
	}
	forgePriority = map[string]string{
		"schwerwiegend": "Schwerwiegend", "hoch": "Hoch", "mittel": "Mittel", "niedrig": "Niedrig", "trivial": "Trivial",
	}
	forgeType = map[string]string{
		"story": "Story", "bug": "Bug", "task": "Aufgabe", "improvement": "Verbesserung",
		"documentation": "Dokumentation", "epic": "Epic", "subTask": "Unter-Aufgabe",
	}
)

func label(m map[string]string, k string) string {
	if v, ok := m[k]; ok {
		return v
	}
	return k
}

// ForgeTicketCard baut die Ticket-Karte wie Forges GoogleChatCardBuilderService.buildTicketCard.
func ForgeTicketCard(t ForgeTicket, link string) []cards.Card {
	title := t.TicketKey
	if title == "" {
		title = "Forge-Ticket"
	}
	return cards.Build(cards.Spec{
		ID:       "forge-ticket",
		Title:    title,
		Subtitle: t.Title,
		Fields: []cards.Field{
			{Label: "Ticket", Value: t.TicketKey, Icon: "confirmation_number"},
			{Label: "Status", Value: label(forgeStatus, t.Status), Icon: "bookmark"},
			{Label: "Priorität", Value: label(forgePriority, t.Priority), Icon: "star"},
			{Label: "Typ", Value: label(forgeType, t.Type), Icon: "description"},
		},
		Buttons: []cards.Button{{Text: "In Forge öffnen", URL: link}},
	})
}

// --- HTTP --------------------------------------------------------------------

// HTTPError: Antwort außerhalb von 2xx. Der Body wird nie geloggt (kann Daten enthalten).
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
	return json.NewDecoder(io.LimitReader(resp.Body, 4<<20)).Decode(out)
}
