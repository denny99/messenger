// Package api: Karten direkt für die App, ohne Bot im Raum.
//
// Die App fragt POST /_matrix/provision/v3/preview mit {"url": "..."} und ihrem eigenen
// Matrix-Zugangstoken (wie bei der Provisioning-API der Bridges). Der Dienst prüft das Token per
// whoami beim Homeserver, lässt nur Nutzer aus allowed_inviters zu und baut die Karte mit
// denselben Anbietern wie der Bot. Die Zugänge zu Forge und GitHub bleiben auf dem Server.
//
// Antwort: {"url": "...", "cardsV2": [...]} oder {} (keine Vorschau). Fehler im Matrix-Format
// {"errcode": "...", "error": "..."}. Weder Token noch URL werden geloggt.
package api

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/rs/zerolog"

	"vorschau/pkg/providers"
)

// Path, unter dem der Proxy bridge-provision den Dienst erreicht
// (/_matrix/provision/vorschau/v3/preview von außen).
const Path = "/_matrix/provision/v3/preview"

// Wie lange ein geprüftes Token gilt, bevor es erneut bei Synapse geprüft wird.
const tokenTTL = 5 * time.Minute

type Server struct {
	homeserver string
	allowed    func(userID string) bool
	providers  []providers.Provider
	http       *http.Client
	log        zerolog.Logger
	now        func() time.Time

	mu     sync.Mutex
	tokens map[[32]byte]tokenEntry
}

type tokenEntry struct {
	user  string
	until time.Time
}

// New: homeserver ist die interne Adresse von Synapse (homeserver.address), allowed entscheidet,
// wer Karten bekommt.
func New(homeserver string, allowed func(string) bool, provs []providers.Provider, hc *http.Client, log zerolog.Logger) *Server {
	return &Server{
		homeserver: strings.TrimRight(homeserver, "/"),
		allowed:    allowed,
		providers:  provs,
		http:       hc,
		log:        log,
		now:        time.Now,
		tokens:     map[[32]byte]tokenEntry{},
	}
}

// Handler: nur Path, alles andere 404.
func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc(Path, s.preview)
	return mux
}

// ListenAndServe läuft, bis ctx endet.
func (s *Server) ListenAndServe(ctx context.Context, addr string) error {
	srv := &http.Server{Addr: addr, Handler: s.Handler(), ReadHeaderTimeout: 10 * time.Second}
	go func() {
		<-ctx.Done()
		shutdown, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = srv.Shutdown(shutdown)
	}()
	err := srv.ListenAndServe()
	if errors.Is(err, http.ErrServerClosed) {
		return nil
	}
	return err
}

func (s *Server) preview(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeError(w, http.StatusMethodNotAllowed, "M_UNRECOGNIZED", "nur POST")
		return
	}
	token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok || strings.TrimSpace(token) == "" {
		writeError(w, http.StatusUnauthorized, "M_MISSING_TOKEN", "Matrix-Token fehlt")
		return
	}
	user, status := s.whoami(r.Context(), strings.TrimSpace(token))
	if status != http.StatusOK {
		if status == http.StatusUnauthorized {
			writeError(w, status, "M_UNKNOWN_TOKEN", "Matrix-Token ungültig")
		} else {
			writeError(w, http.StatusBadGateway, "M_UNKNOWN", "Homeserver nicht erreichbar")
		}
		return
	}
	if !s.allowed(user) {
		writeError(w, http.StatusForbidden, "M_FORBIDDEN", "kein Zugriff auf den Vorschau-Dienst")
		return
	}

	var body struct {
		URL string `json:"url"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 8<<10)).Decode(&body); err != nil || body.URL == "" {
		writeError(w, http.StatusBadRequest, "M_BAD_JSON", `Body {"url": "..."} erwartet`)
		return
	}

	for _, p := range s.providers {
		if !p.Matches(body.URL) {
			continue
		}
		log := s.log.With().Str("provider", p.Name()).Str("user", user).Logger()
		ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
		prev, err := p.Fetch(ctx, body.URL)
		cancel()
		switch {
		case errors.Is(err, providers.ErrNoPreview):
			log.Debug().Msg("Keine Vorschau (App)")
			writeJSON(w, http.StatusOK, map[string]any{})
		case err != nil:
			log.Warn().Err(err).Msg("Karte nicht gebaut (App)")
			writeError(w, http.StatusBadGateway, "M_UNKNOWN", "Karte nicht gebaut")
		default:
			log.Info().Msg("Karte geliefert (App)")
			writeJSON(w, http.StatusOK, map[string]any{"url": body.URL, "cardsV2": prev.CardsV2})
		}
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{})
}

// whoami fragt den Homeserver, wem das Token gehört; gültige Tokens werden kurz gemerkt.
// Liefert 200, 401 (Token ungültig) oder 502 (Homeserver nicht erreichbar).
func (s *Server) whoami(ctx context.Context, token string) (string, int) {
	key := sha256.Sum256([]byte(token))
	s.mu.Lock()
	if e, ok := s.tokens[key]; ok && s.now().Before(e.until) {
		s.mu.Unlock()
		return e.user, http.StatusOK
	}
	s.mu.Unlock()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, s.homeserver+"/_matrix/client/v3/account/whoami", nil)
	if err != nil {
		return "", http.StatusBadGateway
	}
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := s.http.Do(req)
	if err != nil {
		return "", http.StatusBadGateway
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		return "", http.StatusUnauthorized
	}
	var out struct {
		UserID string `json:"user_id"`
	}
	if resp.StatusCode != http.StatusOK || json.NewDecoder(io.LimitReader(resp.Body, 1<<16)).Decode(&out) != nil || out.UserID == "" {
		return "", http.StatusBadGateway
	}

	s.mu.Lock()
	defer s.mu.Unlock()
	now := s.now()
	for k, e := range s.tokens { // abgelaufene aufräumen, die Map bleibt klein
		if !now.Before(e.until) {
			delete(s.tokens, k)
		}
	}
	s.tokens[key] = tokenEntry{user: out.UserID, until: now.Add(tokenTTL)}
	return out.UserID, http.StatusOK
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, code, msg string) {
	writeJSON(w, status, map[string]string{"errcode": code, "error": msg})
}
