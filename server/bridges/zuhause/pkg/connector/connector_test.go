package connector

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"github.com/coder/websocket/wsjson"
	"github.com/rs/zerolog"
)

const testToken = "test-token"

// fakeHA ist ein Home Assistant im Kleinen: /api/, /api/config, /api/states, Assist und Dienste.
type fakeHA struct {
	mu       sync.Mutex
	states   []HAState
	convReqs []map[string]any
	calls    []string // "domain.service entity_id"
}

func (f *fakeHA) handler(t *testing.T) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer "+testToken {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte("401: Unauthorized"))
			return
		}
		f.mu.Lock()
		defer f.mu.Unlock()
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/api/":
			_ = json.NewEncoder(w).Encode(map[string]string{"message": "API running."})
		case r.Method == http.MethodGet && r.URL.Path == "/api/config":
			_ = json.NewEncoder(w).Encode(map[string]string{"location_name": "Zuhause"})
		case r.Method == http.MethodGet && r.URL.Path == "/api/states":
			_ = json.NewEncoder(w).Encode(f.states)
		case r.Method == http.MethodPost && r.URL.Path == "/api/conversation/process":
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			f.convReqs = append(f.convReqs, body)
			_ = json.NewEncoder(w).Encode(map[string]any{
				"response": map[string]any{
					"response_type": "action_done",
					"speech":        map[string]any{"plain": map[string]any{"speech": "Licht ausgeschaltet"}},
				},
				"conversation_id": "conv-1",
			})
		case r.Method == http.MethodPost && strings.HasPrefix(r.URL.Path, "/api/services/"):
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			parts := strings.Split(strings.TrimPrefix(r.URL.Path, "/api/services/"), "/")
			f.calls = append(f.calls, parts[0]+"."+parts[1]+" "+body["entity_id"].(string))
			_, _ = w.Write([]byte("[]"))
		default:
			t.Errorf("unerwartete Anfrage %s %s", r.Method, r.URL.Path)
			w.WriteHeader(http.StatusNotFound)
		}
	})
}

func newTestHA(t *testing.T, states []HAState) (*fakeHA, *httptest.Server) {
	f := &fakeHA{states: states}
	srv := httptest.NewServer(f.handler(t))
	t.Cleanup(srv.Close)
	return f, srv
}

func TestLoginValidation(t *testing.T) {
	_, srv := newTestHA(t, nil)
	ctx := context.Background()

	ok := &HAClient{BaseURL: srv.URL, Token: testToken}
	if err := ok.CheckAPI(ctx); err != nil {
		t.Fatalf("gültiges Token: %v", err)
	}
	bad := &HAClient{BaseURL: srv.URL, Token: "falsch"}
	if err := bad.CheckAPI(ctx); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("falsches Token: erwartet ErrUnauthorized, bekam %v", err)
	}

	// Login-Schritt mit falschem Token bricht ab, bevor ein Login angelegt wird.
	hl := &HALogin{Main: &ZuhauseConnector{Config: Config{DefaultHAURL: srv.URL}}}
	step, err := hl.Start(ctx)
	if err != nil || len(step.UserInputParams.Fields) != 2 || step.UserInputParams.Fields[1].Type != "password" {
		t.Fatalf("Start: %v %+v", err, step)
	}
	_, err = hl.SubmitUserInput(ctx, map[string]string{"url": "-", "token": "falsch"})
	if err == nil || !strings.Contains(err.Error(), "401") {
		t.Fatalf("SubmitUserInput mit falschem Token: %v", err)
	}

	// "-" übernimmt die Vorgabe, Müll wird abgelehnt.
	if got, err := hl.validateURL("-"); err != nil || got != srv.URL {
		t.Fatalf("validateURL(-) = %q, %v", got, err)
	}
	if _, err := hl.validateURL("192.168.0.253"); err == nil {
		t.Fatal("Adresse ohne Schema müsste abgelehnt werden")
	}
}

func TestHermesRouting(t *testing.T) {
	var got []map[string]any
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/v1/responses" || r.Method != http.MethodPost {
			t.Errorf("falscher Pfad %s %s", r.Method, r.URL.Path)
		}
		if r.Header.Get("Authorization") != "Bearer hermes-key" {
			t.Errorf("falscher Authorization-Header %q", r.Header.Get("Authorization"))
		}
		var body map[string]any
		_ = json.NewDecoder(r.Body).Decode(&body)
		got = append(got, body)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"status": "completed",
			"output": []any{
				map[string]any{"type": "function_call", "name": "x"},
				map[string]any{"type": "message", "role": "assistant",
					"content": []any{map[string]any{"type": "output_text", "text": "Hallo **Denny**"}}},
			},
		})
	}))
	defer srv.Close()

	h := &Handler{
		Hermes:             &HermesClient{BaseURL: srv.URL, Key: "hermes-key"},
		HermesConversation: "zuhause:@denny:family-price.de",
	}
	for i := 0; i < 2; i++ {
		r := h.Handle(context.Background(), PortalHermes, "Hallo")
		if r.Text != "Hallo **Denny**" || r.Notice || !r.Markdown {
			t.Fatalf("Antwort %d: %+v", i, r)
		}
	}
	if len(got) != 2 {
		t.Fatalf("erwartet 2 Anfragen, bekam %d", len(got))
	}
	for _, body := range got {
		if body["conversation"] != "zuhause:@denny:family-price.de" || body["input"] != "Hallo" || body["store"] != true {
			t.Fatalf("Anfrage an Hermes: %v", body)
		}
		if _, ok := body["model"]; ok {
			t.Fatalf("model ohne Konfiguration mitgeschickt: %v", body)
		}
	}

	// Hermes weg: kurze deutsche Meldung statt Absturz.
	srv.Close()
	r := h.Handle(context.Background(), PortalHermes, "Hallo")
	if !r.Notice || !strings.HasPrefix(r.Text, "⚠️ Hermes antwortet gerade nicht") {
		t.Fatalf("Fehlerantwort: %+v", r)
	}
}

func TestHausConversation(t *testing.T) {
	f, srv := newTestHA(t, nil)
	h := &Handler{HA: &HAClient{BaseURL: srv.URL, Token: testToken}}
	ctx := context.Background()

	r := h.Handle(ctx, PortalHaus, "Licht im Wohnzimmer aus")
	if r.Text != "Licht ausgeschaltet" || r.Notice {
		t.Fatalf("Antwort: %+v", r)
	}
	_ = h.Handle(ctx, PortalHaus, "und in der Küche")
	if len(f.convReqs) != 2 {
		t.Fatalf("erwartet 2 Assist-Anfragen, bekam %d", len(f.convReqs))
	}
	if f.convReqs[0]["language"] != "de" || f.convReqs[0]["text"] != "Licht im Wohnzimmer aus" {
		t.Fatalf("erste Anfrage: %v", f.convReqs[0])
	}
	if _, ok := f.convReqs[0]["conversation_id"]; ok {
		t.Fatalf("erste Anfrage ohne conversation_id erwartet: %v", f.convReqs[0])
	}
	if f.convReqs[1]["conversation_id"] != "conv-1" {
		t.Fatalf("zweite Anfrage muss das Gespräch fortsetzen: %v", f.convReqs[1])
	}

	// 401 → Meldung und BAD_CREDENTIALS-Rückruf.
	var unauthorized bool
	bad := &Handler{HA: &HAClient{BaseURL: srv.URL, Token: "falsch"}, OnUnauthorized: func() { unauthorized = true }}
	r = bad.Handle(ctx, PortalHaus, "Licht aus")
	if !unauthorized || !r.Notice || !strings.Contains(r.Text, "Token") {
		t.Fatalf("401-Behandlung: %+v, unauthorized=%v", r, unauthorized)
	}
}

func st(id, state string, attrs map[string]any) HAState {
	return HAState{EntityID: id, State: state, Attributes: attrs}
}

var statusStates = []HAState{
	st("light.wohnzimmer", "on", map[string]any{"friendly_name": "Wohnzimmer Decke"}),
	st("light.kueche", "on", map[string]any{"friendly_name": "Küche"}),
	st("light.alle", "on", map[string]any{"friendly_name": "Alle Lichter", "entity_id": []any{"light.kueche"}}),
	st("light.bad", "off", map[string]any{"friendly_name": "Bad"}),
	st("cover.buero", "open", map[string]any{"friendly_name": "Rollo Büro", "current_position": 40.0}),
	st("cover.wohnzimmer", "closed", map[string]any{"friendly_name": "Rollo Wohnzimmer"}),
	st("climate.bad", "heat", map[string]any{"friendly_name": "Bad", "current_temperature": 22.5, "temperature": 23.0}),
	st("climate.kaputt", "unavailable", map[string]any{"friendly_name": "Kaputt", "current_temperature": 1.0}),
	st("sensor.fronius_pv_power", "3412", map[string]any{"device_class": "power", "unit_of_measurement": "W"}),
	st("sensor.hwr_mppt_1_dc_leistung_pv", "900", map[string]any{"device_class": "power", "unit_of_measurement": "W"}),
	st("sensor.denny_iphone_battery", "80", map[string]any{"device_class": "battery", "unit_of_measurement": "%"}),
	st("sensor.fronius_battery_state_of_charge", "76.4", map[string]any{"device_class": "battery", "unit_of_measurement": "%"}),
}

func TestStatusSummary(t *testing.T) {
	want := "🏠 Status\n" +
		"💡 Licht an (2): Küche, Wohnzimmer Decke\n" +
		"🪟 Offen (1): Rollo Büro (40 %)\n" +
		"🌡️ Heizung: Bad 22,5 °C (Soll 23)\n" +
		"☀️ PV: 3,4 kW\n" +
		"🔋 Batterie: 76 %"
	if got := FormatStatus(statusStates, StatusConfig{}); got != want {
		t.Fatalf("Status:\n%s\n--- erwartet ---\n%s", got, want)
	}

	// Feste Entität aus der Config schlägt die Heuristik.
	got := FormatStatus(statusStates, StatusConfig{PVPower: "sensor.hwr_mppt_1_dc_leistung_pv"})
	if !strings.Contains(got, "☀️ PV: 900 W") {
		t.Fatalf("PV aus Config: %s", got)
	}

	// Leeres Haus.
	got = FormatStatus(nil, StatusConfig{})
	if got != "🏠 Status\n💡 Kein Licht an\n🪟 Nichts offen" {
		t.Fatalf("leer: %q", got)
	}

	// Über den Chat: "Status" (groß, mit Punkt) ist der Befehl, nicht Assist.
	f, srv := newTestHA(t, statusStates)
	h := &Handler{HA: &HAClient{BaseURL: srv.URL, Token: testToken}}
	if r := h.Handle(context.Background(), PortalHaus, "Status."); r.Text != want {
		t.Fatalf("Status über den Chat: %q", r.Text)
	}
	if len(f.convReqs) != 0 {
		t.Fatal("status darf nicht an Assist gehen")
	}
}

func TestFreigabeConfirm(t *testing.T) {
	f, srv := newTestHA(t, []HAState{
		st("switch.pangolin_vault", "off", map[string]any{"friendly_name": "Vault"}),
		st("switch.technik_d_d_studio_freigabe_aktiv", "on", map[string]any{
			"friendly_name": "D&D Studio Freigabe aktiv", "pangolin_resource_id": 3.0, "public_address": "dnd.family-price.de",
		}),
		st("switch.deko_garten", "on", map[string]any{"friendly_name": "Deko Garten"}),
	})
	now := time.Date(2026, 12, 14, 12, 0, 0, 0, time.UTC)
	h := &Handler{HA: &HAClient{BaseURL: srv.URL, Token: testToken}, Now: func() time.Time { return now }}
	ctx := context.Background()

	r := h.Handle(ctx, PortalServer, "freigaben")
	want := "🔐 Freigaben:\n• D&D Studio: an (dnd.family-price.de)\n• Vault: aus"
	if r.Text != want {
		t.Fatalf("freigaben:\n%s\n--- erwartet ---\n%s", r.Text, want)
	}

	// Rückfrage, dann "nein": nichts geschaltet.
	r = h.Handle(ctx, PortalServer, "freigabe vault an")
	if r.Text != "Freigabe „Vault“ wirklich einschalten? ja/nein" {
		t.Fatalf("Rückfrage: %q", r.Text)
	}
	if r = h.Handle(ctx, PortalServer, "nein"); !strings.Contains(r.Text, "Abgebrochen") {
		t.Fatalf("nein: %q", r.Text)
	}
	if len(f.calls) != 0 {
		t.Fatalf("nach nein darf nichts geschaltet sein: %v", f.calls)
	}

	// Rückfrage, dann "Ja": genau ein turn_on.
	_ = h.Handle(ctx, PortalServer, "freigabe vault an")
	if len(f.calls) != 0 {
		t.Fatal("vor ja darf nichts geschaltet sein")
	}
	r = h.Handle(ctx, PortalServer, "Ja")
	if len(f.calls) != 1 || f.calls[0] != "switch.turn_on switch.pangolin_vault" {
		t.Fatalf("nach ja: %v", f.calls)
	}
	if r.Text != "✅ Freigabe „Vault“ ist jetzt an." {
		t.Fatalf("Bestätigung: %q", r.Text)
	}

	// "ja" ohne offene Rückfrage tut nichts; abgelaufene Rückfrage auch nicht.
	_ = h.Handle(ctx, PortalServer, "ja")
	_ = h.Handle(ctx, PortalServer, "freigabe studio aus")
	now = now.Add(3 * time.Minute)
	if r = h.Handle(ctx, PortalServer, "ja"); !strings.Contains(r.Text, "abgelaufen") {
		t.Fatalf("abgelaufen: %q", r.Text)
	}
	if len(f.calls) != 1 {
		t.Fatalf("es darf nur der eine Aufruf geben: %v", f.calls)
	}

	// Unbekannt und schon im Zustand.
	if r = h.Handle(ctx, PortalServer, "freigabe garten an"); !strings.Contains(r.Text, "Keine Freigabe") {
		t.Fatalf("unbekannt: %q", r.Text)
	}
	if r = h.Handle(ctx, PortalServer, "freigabe D&D Studio an"); !strings.Contains(r.Text, "schon an") {
		t.Fatalf("schon an: %q", r.Text)
	}
}

// fakeHAWebsocket spielt den HA-Websocket: Anmeldung, Abo, dann ein zuhause_notice-Event.
func fakeHAWebsocket(t *testing.T, token string) *httptest.Server {
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/api/websocket" {
			t.Errorf("falscher Pfad %s", r.URL.Path)
			return
		}
		conn, err := websocket.Accept(w, r, nil)
		if err != nil {
			return
		}
		defer conn.CloseNow()
		ctx := r.Context()
		_ = wsjson.Write(ctx, conn, map[string]any{"type": "auth_required", "ha_version": "2026.12.0"})
		var auth map[string]any
		if wsjson.Read(ctx, conn, &auth) != nil {
			return
		}
		if auth["access_token"] != token {
			_ = wsjson.Write(ctx, conn, map[string]any{"type": "auth_invalid", "message": "Invalid access token"})
			return
		}
		_ = wsjson.Write(ctx, conn, map[string]any{"type": "auth_ok"})
		var sub map[string]any
		if wsjson.Read(ctx, conn, &sub) != nil {
			return
		}
		if sub["type"] != "subscribe_events" || sub["event_type"] != NoticeEventType {
			t.Errorf("falsches Abo: %v", sub)
		}
		_ = wsjson.Write(ctx, conn, map[string]any{"id": sub["id"], "type": "result", "success": true, "result": nil})
		_ = wsjson.Write(ctx, conn, map[string]any{"id": sub["id"], "type": "event", "event": map[string]any{
			"event_type": NoticeEventType,
			"data":       map[string]any{"title": "Backup", "message": "Restic fertig, 1,2 GB"},
		}})
		// Offen halten, bis der Client geht.
		var ignored map[string]any
		_ = wsjson.Read(ctx, conn, &ignored)
	}))
}

func TestNoticeEvent(t *testing.T) {
	srv := fakeHAWebsocket(t, testToken)
	defer srv.Close()

	got := make(chan Notice, 1)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	l := &NoticeListener{BaseURL: srv.URL, Token: testToken, Log: zerolog.Nop(), OnNotice: func(n Notice) { got <- n }}
	go l.Run(ctx)
	var n Notice
	select {
	case n = <-got:
	case <-ctx.Done():
		t.Fatal("kein Event angekommen")
	}
	cancel()
	if NoticeTarget(n.Room) != PortalServer {
		t.Fatalf("ohne room gehört die Meldung in den Server-Chat, nicht %q", NoticeTarget(n.Room))
	}
	if text := FormatNotice(n); text != "**Backup**\nRestic fertig, 1,2 GB" {
		t.Fatalf("Meldung: %q", text)
	}
	if NoticeTarget("Zuhause") != PortalHaus || NoticeTarget("hermes") != PortalHermes {
		t.Fatal("room-Zuordnung stimmt nicht")
	}

	// Falsches Token: OnAuthFailed und Ende ohne Wiederholung.
	failed := make(chan struct{})
	bad := &NoticeListener{BaseURL: srv.URL, Token: "falsch", Log: zerolog.Nop(), OnAuthFailed: func() { close(failed) }}
	done := make(chan struct{})
	go func() { bad.Run(context.Background()); close(done) }()
	select {
	case <-failed:
	case <-time.After(5 * time.Second):
		t.Fatal("OnAuthFailed nicht aufgerufen")
	}
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("Listener läuft nach abgelehntem Token weiter")
	}
}

func TestNoticeReconnect(t *testing.T) {
	// Erster Versuch: Server antwortet nicht wie HA → Backoff → zweiter Versuch klappt.
	var mu sync.Mutex
	attempts := 0
	good := fakeHAWebsocket(t, testToken)
	defer good.Close()
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		attempts++
		first := attempts == 1
		mu.Unlock()
		if first {
			w.WriteHeader(http.StatusBadGateway)
			return
		}
		good.Config.Handler.ServeHTTP(w, r)
	}))
	defer srv.Close()

	got := make(chan Notice, 1)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	l := &NoticeListener{BaseURL: srv.URL, Token: testToken, Log: zerolog.Nop(), MinBackoff: 50 * time.Millisecond,
		OnNotice: func(n Notice) { got <- n }}
	go l.Run(ctx)
	select {
	case <-got:
	case <-ctx.Done():
		t.Fatal("nach dem Neuverbinden kam kein Event")
	}
	mu.Lock()
	defer mu.Unlock()
	if attempts < 2 {
		t.Fatalf("erwartet mindestens 2 Versuche, waren %d", attempts)
	}
}

func TestConvertReply(t *testing.T) {
	msg, err := convertReply(context.Background(), nil, nil, Reply{Text: "**Backup**\nfertig", Notice: true, Markdown: true})
	if err != nil {
		t.Fatal(err)
	}
	c := msg.Parts[0].Content
	if c.MsgType != "m.notice" || !strings.Contains(c.FormattedBody, "<strong>Backup</strong>") {
		t.Fatalf("Inhalt: %+v", c)
	}
	msg, _ = convertReply(context.Background(), nil, nil, Reply{Text: "Licht aus"})
	if c = msg.Parts[0].Content; c.MsgType != "m.text" || c.Body != "Licht aus" || c.FormattedBody != "" {
		t.Fatalf("Klartext: %+v", c)
	}
}
