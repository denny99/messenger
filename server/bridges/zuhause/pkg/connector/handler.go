package connector

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"strings"
	"sync"
	"time"
	"unicode"

	"maunium.net/go/mautrix/bridgev2/networkid"
)

// Die drei Chats eines Logins. Portal-ID und Ghost-ID sind gleich; der Ghost heißt in Matrix
// @zuhause_<id>:family-price.de.
const (
	PortalHermes networkid.PortalID = "hermes"
	PortalHaus   networkid.PortalID = "haus"
	PortalServer networkid.PortalID = "server"
)

// Die Pangolin-Integration gibt jedem Freigabe-Schalter dieses Attribut mit
// (switch.<name>_freigabe_aktiv). Ältere Freigaben hießen switch.pangolin_<name>.
const (
	freigabeAttr   = "pangolin_resource_id"
	freigabePrefix = "switch.pangolin_"
	freigabeSuffix = " Freigabe aktiv"
)

// Wie lange eine Rückfrage "Wirklich? ja/nein" gilt.
const confirmTimeout = 2 * time.Minute

// Reply ist eine Antwort der Bridge in einen der drei Chats.
type Reply struct {
	Text     string
	Notice   bool // als m.notice schicken (Meldungen, Fehler)
	Markdown bool // Text als Markdown rendern (Hermes)
}

// Handler enthält die Logik der drei Chats, ohne Matrix-Teil, damit sie sich mit httptest prüfen lässt.
// Ein Handler gehört zu genau einem Login.
type Handler struct {
	HA     *HAClient
	Hermes *HermesClient
	Status StatusConfig
	// HermesConversation ist der Gesprächsname bei Hermes, einer pro Matrix-Nutzer.
	HermesConversation string
	// OnUnauthorized wird aufgerufen, wenn HA das Token ablehnt (Bridge-Zustand BAD_CREDENTIALS).
	OnUnauthorized func()
	// Now ist für Tests austauschbar.
	Now func() time.Time

	mu       sync.Mutex
	haConvID string
	pending  *pendingFreigabe
}

type pendingFreigabe struct {
	EntityID string
	Name     string
	On       bool
	Expires  time.Time
}

func (h *Handler) now() time.Time {
	if h.Now != nil {
		return h.Now()
	}
	return time.Now()
}

// Handle verteilt eine Textnachricht des Nutzers nach Chat.
func (h *Handler) Handle(ctx context.Context, portal networkid.PortalID, text string) Reply {
	text = strings.TrimSpace(text)
	switch portal {
	case PortalHermes:
		return h.handleHermes(ctx, text)
	case PortalHaus:
		return h.handleHaus(ctx, text)
	case PortalServer:
		return h.handleServer(ctx, text)
	}
	return Reply{Text: "Diesen Chat kenne ich nicht.", Notice: true}
}

func (h *Handler) handleHermes(ctx context.Context, text string) Reply {
	if !h.Hermes.Configured() {
		return Reply{Text: "⚠️ Hermes ist in der Bridge nicht eingerichtet (network.hermes.url).", Notice: true}
	}
	answer, err := h.Hermes.Ask(ctx, h.HermesConversation, text)
	if err != nil {
		return Reply{Text: "⚠️ Hermes antwortet gerade nicht: " + err.Error(), Notice: true}
	}
	return Reply{Text: answer, Markdown: true}
}

func (h *Handler) handleHaus(ctx context.Context, text string) Reply {
	switch normalizeCommand(text) {
	case "status":
		states, err := h.HA.States(ctx)
		if err != nil {
			return h.haError(err)
		}
		return Reply{Text: FormatStatus(states, h.Status)}
	case "hilfe", "help", "?":
		return Reply{Text: "Schreib einfach, was Home Assistant tun soll, z. B. „Licht im Wohnzimmer aus“ " +
			"oder „Wie warm ist es im Bad?“.\n„status“ zeigt Licht, offene Rollos, Heizung, PV und Batterie.", Notice: true}
	}
	h.mu.Lock()
	convID := h.haConvID
	h.mu.Unlock()
	speech, newConvID, err := h.HA.Conversation(ctx, text, convID)
	if err != nil {
		return h.haError(err)
	}
	h.mu.Lock()
	if newConvID != "" {
		h.haConvID = newConvID
	}
	h.mu.Unlock()
	if strings.TrimSpace(speech) == "" {
		speech = "Erledigt."
	}
	return Reply{Text: speech}
}

func (h *Handler) handleServer(ctx context.Context, text string) Reply {
	cmd := normalizeCommand(text)

	// Offene Rückfrage zuerst: nur "ja" schaltet, alles andere bricht ab.
	h.mu.Lock()
	pending := h.pending
	h.pending = nil
	h.mu.Unlock()
	if pending != nil {
		switch {
		case cmd != "ja" && cmd != "nein":
			// Andere Nachricht: Rückfrage verwerfen und die Nachricht normal behandeln.
		case h.now().After(pending.Expires):
			return Reply{Text: "⏱️ Zu spät, die Rückfrage ist abgelaufen. Bitte neu anfragen.", Notice: true}
		case cmd == "nein":
			return Reply{Text: "Abgebrochen, nichts geändert.", Notice: true}
		default:
			service := "turn_off"
			if pending.On {
				service = "turn_on"
			}
			if err := h.HA.CallService(ctx, "switch", service, map[string]any{"entity_id": pending.EntityID}); err != nil {
				return h.haError(err)
			}
			return Reply{Text: fmt.Sprintf("✅ Freigabe „%s“ ist jetzt %s.", pending.Name, onOff(pending.On))}
		}
	}

	switch {
	case cmd == "freigaben":
		states, err := h.HA.States(ctx)
		if err != nil {
			return h.haError(err)
		}
		return Reply{Text: FormatFreigaben(states)}
	case cmd == "freigabe" || strings.HasPrefix(cmd, "freigabe "):
		return h.askFreigabe(ctx, strings.TrimSpace(strings.TrimPrefix(cmd, "freigabe")))
	case cmd == "ja" || cmd == "nein":
		return Reply{Text: "Es ist nichts offen, das ich bestätigen könnte.", Notice: true}
	}
	return Reply{Text: "Befehle hier:\n• freigaben – Pangolin-Freigaben mit Zustand\n" +
		"• freigabe <name> an|aus – schaltet nach Rückfrage\nMeldungen vom Server (Event zuhause_notice) erscheinen hier von selbst.", Notice: true}
}

// askFreigabe sucht die Freigabe und stellt die Rückfrage; geschaltet wird erst auf "ja".
func (h *Handler) askFreigabe(ctx context.Context, args string) Reply {
	fields := strings.Fields(args)
	if len(fields) < 2 {
		return Reply{Text: "So geht's: freigabe <name> an|aus", Notice: true}
	}
	var on bool
	switch fields[len(fields)-1] {
	case "an", "ein", "on":
		on = true
	case "aus", "off":
		on = false
	default:
		return Reply{Text: "Am Ende bitte „an“ oder „aus“: freigabe <name> an|aus", Notice: true}
	}
	name := strings.Join(fields[:len(fields)-1], " ")
	states, err := h.HA.States(ctx)
	if err != nil {
		return h.haError(err)
	}
	target, err := FindFreigabe(states, name)
	if err != nil {
		return Reply{Text: err.Error(), Notice: true}
	}
	if target.State == onOffState(on) {
		return Reply{Text: fmt.Sprintf("Freigabe „%s“ ist schon %s.", freigabeName(target), onOff(on)), Notice: true}
	}
	h.mu.Lock()
	h.pending = &pendingFreigabe{EntityID: target.EntityID, Name: freigabeName(target), On: on, Expires: h.now().Add(confirmTimeout)}
	h.mu.Unlock()
	verb := "ausschalten"
	if on {
		verb = "einschalten"
	}
	return Reply{Text: fmt.Sprintf("Freigabe „%s“ wirklich %s? ja/nein", freigabeName(target), verb)}
}

// haError macht aus einem HA-Fehler eine kurze deutsche Meldung und meldet abgelehnte Tokens.
func (h *Handler) haError(err error) Reply {
	if errors.Is(err, ErrUnauthorized) {
		if h.OnUnauthorized != nil {
			h.OnUnauthorized()
		}
		return Reply{Text: "⚠️ Home Assistant lehnt das Token ab. Bitte im Chat mit dem Zuhause-Bot neu anmelden (login).", Notice: true}
	}
	return Reply{Text: "⚠️ " + err.Error(), Notice: true}
}

const keineFreigaben = "Keine Freigaben gefunden. Ist die Integration Pangolin in Home Assistant eingerichtet?"

// FormatFreigaben listet alle Freigaben mit Zustand und öffentlicher Adresse.
func FormatFreigaben(states []HAState) string {
	list := freigaben(states)
	if len(list) == 0 {
		return keineFreigaben
	}
	var b strings.Builder
	b.WriteString("🔐 Freigaben:")
	for _, s := range list {
		fmt.Fprintf(&b, "\n• %s: %s", freigabeName(s), stateWord(s.State))
		if addr := s.AttrString("public_address"); addr != "" {
			fmt.Fprintf(&b, " (%s)", addr)
		}
	}
	return b.String()
}

// FindFreigabe sucht eine Freigabe über den Namen nach switch.pangolin_ oder den Anzeigenamen:
// erst genau, dann als Teilstück. Mehrdeutig oder nicht gefunden gibt einen deutschen Fehler.
func FindFreigabe(states []HAState, name string) (HAState, error) {
	list := freigaben(states)
	want := strings.ToLower(strings.TrimSpace(name))
	wantKey := slug(want)
	for _, s := range list {
		name := strings.ToLower(freigabeName(s))
		if freigabeKey(s) == wantKey || name == want || s.EntityID == want {
			return s, nil
		}
	}
	var hits []HAState
	for _, s := range list {
		if strings.Contains(freigabeKey(s), wantKey) || strings.Contains(strings.ToLower(freigabeName(s)), want) {
			hits = append(hits, s)
		}
	}
	switch len(hits) {
	case 1:
		return hits[0], nil
	case 0:
		keys := make([]string, 0, len(list))
		for _, s := range list {
			keys = append(keys, freigabeKey(s))
		}
		if len(keys) == 0 {
			return HAState{}, errors.New(keineFreigaben)
		}
		return HAState{}, fmt.Errorf("Keine Freigabe „%s“. Vorhanden: %s", name, strings.Join(keys, ", "))
	default:
		keys := make([]string, 0, len(hits))
		for _, s := range hits {
			keys = append(keys, freigabeKey(s))
		}
		return HAState{}, fmt.Errorf("„%s“ ist nicht eindeutig: %s", name, strings.Join(keys, ", "))
	}
}

func freigaben(states []HAState) []HAState {
	var list []HAState
	for _, s := range states {
		_, tagged := s.Attributes[freigabeAttr]
		if s.Domain() == "switch" && (tagged || strings.HasPrefix(s.EntityID, freigabePrefix)) {
			list = append(list, s)
		}
	}
	sort.Slice(list, func(i, j int) bool {
		return strings.ToLower(freigabeName(list[i])) < strings.ToLower(freigabeName(list[j]))
	})
	return list
}

// freigabeName ist der Name der Freigabe ohne „Freigabe aktiv“ (Name des Schalters in HA).
func freigabeName(s HAState) string {
	return strings.TrimSpace(strings.TrimSuffix(s.Name(), freigabeSuffix))
}

// freigabeKey ist der Name zum Tippen, siehe slug.
func freigabeKey(s HAState) string {
	return slug(freigabeName(s))
}

// slug: klein, jede Folge von Zeichen außer Buchstaben und Ziffern wird zu einem „_“.
func slug(text string) string {
	var b strings.Builder
	gap := false
	for _, r := range strings.ToLower(text) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			if gap && b.Len() > 0 {
				b.WriteByte('_')
			}
			b.WriteRune(r)
			gap = false
		} else {
			gap = true
		}
	}
	return b.String()
}

func stateWord(state string) string {
	switch state {
	case "on":
		return "an"
	case "off":
		return "aus"
	case "unavailable", "unknown":
		return "nicht erreichbar"
	}
	return state
}

func onOff(on bool) string {
	if on {
		return "an"
	}
	return "aus"
}

func onOffState(on bool) string {
	if on {
		return "on"
	}
	return "off"
}

// normalizeCommand: klein, ohne Satzzeichen am Ende, Leerraum zusammengefasst.
func normalizeCommand(text string) string {
	text = strings.ToLower(strings.TrimSpace(text))
	text = strings.TrimRight(text, ".!?")
	return strings.Join(strings.Fields(text), " ")
}
