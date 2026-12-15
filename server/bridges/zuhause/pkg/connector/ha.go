package connector

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

// ErrUnauthorized: Home Assistant hat das Token abgelehnt (HTTP 401 bzw. auth_invalid am Websocket).
// Daran hängt der Bridge-Zustand BAD_CREDENTIALS.
var ErrUnauthorized = errors.New("Home Assistant hat das Token abgelehnt (401)")

// HAClient spricht die REST-API von Home Assistant mit einem langlebigen Zugriffstoken.
type HAClient struct {
	BaseURL string
	Token   string
	HTTP    *http.Client
}

// HAState ist ein Eintrag aus GET /api/states.
type HAState struct {
	EntityID   string         `json:"entity_id"`
	State      string         `json:"state"`
	Attributes map[string]any `json:"attributes"`
}

// Name liefert den Anzeigenamen, sonst die Entity-ID.
func (s HAState) Name() string {
	if n, ok := s.Attributes["friendly_name"].(string); ok && n != "" {
		return n
	}
	return s.EntityID
}

// Domain ist der Teil der Entity-ID vor dem Punkt (light, cover, …).
func (s HAState) Domain() string {
	d, _, _ := strings.Cut(s.EntityID, ".")
	return d
}

// AttrString liefert ein Text-Attribut oder "".
func (s HAState) AttrString(key string) string {
	v, _ := s.Attributes[key].(string)
	return v
}

// AttrFloat liefert ein Zahl-Attribut; HA schickt Zahlen als JSON-Zahl, manchmal als Text.
func (s HAState) AttrFloat(key string) (float64, bool) {
	switch v := s.Attributes[key].(type) {
	case float64:
		return v, true
	case string:
		var f float64
		if _, err := fmt.Sscan(v, &f); err == nil {
			return f, true
		}
	}
	return 0, false
}

// NormalizeHAURL prüft eine eingegebene HA-Adresse und schneidet den Schrägstrich am Ende ab.
func NormalizeHAURL(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
		return "", fmt.Errorf("keine gültige Adresse (erwartet z. B. http://192.168.0.253:8123)")
	}
	return strings.TrimRight(raw, "/"), nil
}

func (c *HAClient) httpClient() *http.Client {
	if c.HTTP != nil {
		return c.HTTP
	}
	return &http.Client{Timeout: 30 * time.Second}
}

// do schickt eine Anfrage an HA und dekodiert die JSON-Antwort nach out (falls nicht nil).
func (c *HAClient) do(ctx context.Context, method, path string, body, out any) error {
	var reqBody io.Reader
	if body != nil {
		data, err := json.Marshal(body)
		if err != nil {
			return err
		}
		reqBody = bytes.NewReader(data)
	}
	req, err := http.NewRequestWithContext(ctx, method, c.BaseURL+path, reqBody)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+c.Token)
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	resp, err := c.httpClient().Do(req)
	if err != nil {
		return fmt.Errorf("Home Assistant nicht erreichbar: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		return ErrUnauthorized
	}
	if resp.StatusCode < 200 || resp.StatusCode > 299 {
		snippet, _ := io.ReadAll(io.LimitReader(resp.Body, 300))
		return fmt.Errorf("Home Assistant antwortet mit HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(snippet)))
	}
	if out == nil {
		_, _ = io.Copy(io.Discard, resp.Body)
		return nil
	}
	if err := json.NewDecoder(resp.Body).Decode(out); err != nil {
		return fmt.Errorf("Antwort von Home Assistant nicht lesbar: %w", err)
	}
	return nil
}

// CheckAPI prüft URL und Token über GET /api/ (Antwort {"message": "API running."}).
func (c *HAClient) CheckAPI(ctx context.Context) error {
	var resp struct {
		Message string `json:"message"`
	}
	if err := c.do(ctx, http.MethodGet, "/api/", nil, &resp); err != nil {
		return err
	}
	if resp.Message == "" {
		return fmt.Errorf("unter dieser Adresse antwortet kein Home Assistant")
	}
	return nil
}

// LocationName liefert den Namen der HA-Instanz (GET /api/config), für den Namen des Logins.
func (c *HAClient) LocationName(ctx context.Context) (string, error) {
	var resp struct {
		LocationName string `json:"location_name"`
	}
	if err := c.do(ctx, http.MethodGet, "/api/config", nil, &resp); err != nil {
		return "", err
	}
	return resp.LocationName, nil
}

// Conversation schickt Text an Assist (POST /api/conversation/process, Sprache de) und gibt den
// gesprochenen Antworttext und die conversation_id für die nächste Frage zurück.
func (c *HAClient) Conversation(ctx context.Context, text, conversationID string) (speech, newConversationID string, err error) {
	reqBody := map[string]any{"text": text, "language": "de"}
	if conversationID != "" {
		reqBody["conversation_id"] = conversationID
	}
	var resp struct {
		Response struct {
			ResponseType string `json:"response_type"`
			Speech       struct {
				Plain struct {
					Speech string `json:"speech"`
				} `json:"plain"`
			} `json:"speech"`
		} `json:"response"`
		ConversationID string `json:"conversation_id"`
	}
	if err = c.do(ctx, http.MethodPost, "/api/conversation/process", reqBody, &resp); err != nil {
		return "", "", err
	}
	return resp.Response.Speech.Plain.Speech, resp.ConversationID, nil
}

// States liefert alle Zustände (GET /api/states).
func (c *HAClient) States(ctx context.Context) ([]HAState, error) {
	var states []HAState
	if err := c.do(ctx, http.MethodGet, "/api/states", nil, &states); err != nil {
		return nil, err
	}
	return states, nil
}

// CallService ruft einen Dienst auf (POST /api/services/<domain>/<service>).
func (c *HAClient) CallService(ctx context.Context, domain, service string, data map[string]any) error {
	return c.do(ctx, http.MethodPost, "/api/services/"+url.PathEscape(domain)+"/"+url.PathEscape(service), data, nil)
}
