package connector

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"
	"github.com/rs/zerolog"
	"maunium.net/go/mautrix/bridgev2/networkid"
)

// NoticeEventType ist das eigene HA-Event, das die Bridge abonniert. Auslösen z. B. in einer
// Automation: event: zuhause_notice, event_data: {title: "…", message: "…", room: "server"}.
const NoticeEventType = "zuhause_notice"

// Notice sind die Daten eines zuhause_notice-Events.
type Notice struct {
	Room    string `json:"room"`
	Title   string `json:"title"`
	Message string `json:"message"`
}

// NoticeTarget wählt den Chat: "hermes", "zuhause"/"haus" oder (Vorgabe) "server".
func NoticeTarget(room string) networkid.PortalID {
	switch strings.ToLower(strings.TrimSpace(room)) {
	case "hermes":
		return PortalHermes
	case "zuhause", "haus", "home":
		return PortalHaus
	}
	return PortalServer
}

// FormatNotice macht aus Titel und Text eine Meldung: Titel fett (Markdown), darunter der Text.
func FormatNotice(n Notice) string {
	title, msg := strings.TrimSpace(n.Title), strings.TrimSpace(n.Message)
	switch {
	case title != "" && msg != "":
		return "**" + title + "**\n" + msg
	case title != "":
		return "**" + title + "**"
	case msg != "":
		return msg
	}
	return "(leere Meldung)"
}

// NoticeListener hält einen Websocket zu HA offen, abonniert zuhause_notice und verbindet sich mit
// Backoff neu (2 s, verdoppelt bis 5 min, nach erfolgreicher Anmeldung wieder 2 s).
// Lehnt HA das Token ab, ruft er OnAuthFailed und hört auf.
type NoticeListener struct {
	BaseURL string
	Token   string
	Log     zerolog.Logger

	OnNotice     func(Notice)
	OnAuthFailed func()
	OnConnected  func()
	OnDisconnect func(error)

	MinBackoff time.Duration
	MaxBackoff time.Duration
}

// websocketURL macht aus http(s)://host:port die Adresse ws(s)://host:port/api/websocket.
func websocketURL(base string) string {
	base = strings.TrimRight(base, "/")
	switch {
	case strings.HasPrefix(base, "https://"):
		base = "wss://" + strings.TrimPrefix(base, "https://")
	case strings.HasPrefix(base, "http://"):
		base = "ws://" + strings.TrimPrefix(base, "http://")
	}
	return base + "/api/websocket"
}

// Run läuft, bis ctx endet oder das Token abgelehnt wird.
func (l *NoticeListener) Run(ctx context.Context) {
	minB, maxB := l.MinBackoff, l.MaxBackoff
	if minB <= 0 {
		minB = 2 * time.Second
	}
	if maxB <= 0 {
		maxB = 5 * time.Minute
	}
	backoff := minB
	for ctx.Err() == nil {
		authed, err := l.runOnce(ctx)
		if ctx.Err() != nil {
			return
		}
		if errors.Is(err, ErrUnauthorized) {
			l.Log.Warn().Msg("HA-Websocket: Token abgelehnt, keine neuen Versuche")
			if l.OnAuthFailed != nil {
				l.OnAuthFailed()
			}
			return
		}
		if authed {
			backoff = minB
		}
		l.Log.Warn().Err(err).Dur("retry_in", backoff).Msg("HA-Websocket getrennt")
		if l.OnDisconnect != nil {
			l.OnDisconnect(err)
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(backoff):
		}
		backoff *= 2
		if backoff > maxB {
			backoff = maxB
		}
	}
}

type wsMessage struct {
	ID      int             `json:"id"`
	Type    string          `json:"type"`
	Success *bool           `json:"success"`
	Message string          `json:"message"`
	Event   json.RawMessage `json:"event"`
}

// runOnce: verbinden, anmelden, abonnieren, Events lesen. authed sagt, ob die Anmeldung geklappt hat.
func (l *NoticeListener) runOnce(ctx context.Context) (authed bool, err error) {
	dialCtx, cancelDial := context.WithTimeout(ctx, 15*time.Second)
	conn, _, err := websocket.Dial(dialCtx, websocketURL(l.BaseURL), nil)
	cancelDial()
	if err != nil {
		return false, fmt.Errorf("verbinden: %w", err)
	}
	defer conn.CloseNow()
	conn.SetReadLimit(1 << 20)

	read := func() (wsMessage, error) {
		var msg wsMessage
		err := wsjson.Read(ctx, conn, &msg)
		return msg, err
	}

	// 1. auth_required → auth → auth_ok / auth_invalid
	msg, err := read()
	if err != nil {
		return false, fmt.Errorf("lesen: %w", err)
	}
	if msg.Type != "auth_required" {
		return false, fmt.Errorf("unerwartete erste Nachricht %q", msg.Type)
	}
	if err = wsjson.Write(ctx, conn, map[string]any{"type": "auth", "access_token": l.Token}); err != nil {
		return false, fmt.Errorf("auth senden: %w", err)
	}
	if msg, err = read(); err != nil {
		return false, fmt.Errorf("lesen: %w", err)
	}
	switch msg.Type {
	case "auth_ok":
	case "auth_invalid":
		return false, ErrUnauthorized
	default:
		return false, fmt.Errorf("unerwartete Antwort auf auth: %q", msg.Type)
	}

	// 2. Event abonnieren
	const subID = 1
	if err = wsjson.Write(ctx, conn, map[string]any{"id": subID, "type": "subscribe_events", "event_type": NoticeEventType}); err != nil {
		return true, fmt.Errorf("abonnieren: %w", err)
	}
	if msg, err = read(); err != nil {
		return true, fmt.Errorf("lesen: %w", err)
	}
	if msg.Type != "result" || msg.ID != subID || msg.Success == nil || !*msg.Success {
		return true, fmt.Errorf("Abo abgelehnt: %s %s", msg.Type, msg.Message)
	}
	l.Log.Info().Msg("HA-Websocket verbunden, zuhause_notice abonniert")
	if l.OnConnected != nil {
		l.OnConnected()
	}

	// 3. Ping alle 30 s, damit eine stille Verbindung auffällt.
	pingCtx, cancelPing := context.WithCancel(ctx)
	defer cancelPing()
	go func() {
		ticker := time.NewTicker(30 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-pingCtx.Done():
				return
			case <-ticker.C:
				pctx, cancel := context.WithTimeout(pingCtx, 10*time.Second)
				err := conn.Ping(pctx)
				cancel()
				if err != nil && pingCtx.Err() == nil {
					l.Log.Warn().Err(err).Msg("HA-Websocket: Ping ohne Antwort")
					conn.CloseNow()
					return
				}
			}
		}
	}()

	// 4. Events lesen
	for {
		if msg, err = read(); err != nil {
			return true, fmt.Errorf("lesen: %w", err)
		}
		if msg.Type != "event" || msg.ID != subID {
			continue
		}
		var evt struct {
			EventType string `json:"event_type"`
			Data      Notice `json:"data"`
		}
		if err := json.Unmarshal(msg.Event, &evt); err != nil {
			l.Log.Warn().Err(err).Msg("HA-Websocket: Event nicht lesbar")
			continue
		}
		if evt.EventType == NoticeEventType && l.OnNotice != nil {
			l.OnNotice(evt.Data)
		}
	}
}
