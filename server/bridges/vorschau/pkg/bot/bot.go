// Package bot: der Matrix-Teil des Vorschau-Dienstes.
//
// Der Bot ist ein Appservice-Nutzer (@vorschau), holt Ereignisse aber selbst per /sync mit
// eigenem Gerät. So kann er mit dem cryptohelper von mautrix-go verschlüsselte Räume lesen und
// Karten verschlüsselt senden, ohne die experimentellen Appservice-Schalter (MSC2409/MSC3202)
// in Synapse. Er ist nur in Räumen, in die ihn jemand von allowed_inviters einlädt.
package bot

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/rs/zerolog"
	"maunium.net/go/mautrix"
	"maunium.net/go/mautrix/crypto/cryptohelper"
	"maunium.net/go/mautrix/event"
	"maunium.net/go/mautrix/id"

	"vorschau/pkg/config"
	"vorschau/pkg/links"
	"vorschau/pkg/providers"
)

// EventType ist der Vertrag mit dem Messenger (lib/link_preview/card_formats.dart).
var EventType = event.Type{Type: "com.deltastone.link_preview", Class: event.MessageEventType}

type Bot struct {
	cfg       *config.Config
	log       zerolog.Logger
	client    *mautrix.Client
	crypto    *cryptohelper.CryptoHelper
	providers []providers.Provider
	started   time.Time

	mu   sync.Mutex
	seen map[id.EventID]time.Time
}

func New(cfg *config.Config, log zerolog.Logger, provs []providers.Provider) *Bot {
	return &Bot{cfg: cfg, log: log, providers: provs, seen: map[id.EventID]time.Time{}}
}

type session struct {
	DeviceID    id.DeviceID `json:"device_id"`
	AccessToken string      `json:"access_token"`
}

func (b *Bot) sessionPath() string {
	return filepath.Join(filepath.Dir(b.cfg.Database), "session.json")
}

// login holt das Gerät des Bots: beim ersten Start per Appservice-Login, danach aus session.json.
func (b *Bot) login(ctx context.Context) error {
	userID := id.NewUserID(b.cfg.Appservice.Username, b.cfg.Homeserver.Domain)
	cli, err := mautrix.NewClient(b.cfg.Homeserver.Address, userID, b.cfg.Appservice.ASToken)
	if err != nil {
		return err
	}
	cli.Log = b.log.With().Str("component", "matrix").Logger()
	b.client = cli

	if raw, err := os.ReadFile(b.sessionPath()); err == nil {
		var s session
		if json.Unmarshal(raw, &s) == nil && s.DeviceID != "" && s.AccessToken != "" {
			cli.DeviceID, cli.AccessToken = s.DeviceID, s.AccessToken
			if _, err := cli.Whoami(ctx); err == nil {
				return nil
			}
			b.log.Warn().Msg("Gespeicherte Sitzung ungültig, melde neu an")
			cli.AccessToken = b.cfg.Appservice.ASToken
		}
	}

	// Nutzer anlegen (gibt es ihn schon, ist das kein Fehler).
	_, _, err = cli.Register(ctx, &mautrix.ReqRegister{
		Username:     b.cfg.Appservice.Username,
		Type:         mautrix.AuthTypeAppservice,
		InhibitLogin: true,
	})
	if err != nil && !errors.Is(err, mautrix.MUserInUse) {
		return fmt.Errorf("registrieren: %w", err)
	}
	resp, err := cli.Login(ctx, &mautrix.ReqLogin{
		Type:                     mautrix.AuthTypeAppservice,
		Identifier:               mautrix.UserIdentifier{Type: mautrix.IdentifierTypeUser, User: b.cfg.Appservice.Username},
		InitialDeviceDisplayName: "Vorschau-Dienst",
		StoreCredentials:         true,
	})
	if err != nil {
		return fmt.Errorf("anmelden: %w", err)
	}
	raw, _ := json.Marshal(session{DeviceID: resp.DeviceID, AccessToken: resp.AccessToken})
	if err := os.WriteFile(b.sessionPath(), raw, 0o600); err != nil {
		return fmt.Errorf("session.json: %w", err)
	}
	b.log.Info().Str("device_id", resp.DeviceID.String()).Msg("Neues Gerät angelegt")
	return nil
}

func (b *Bot) setProfile(ctx context.Context) {
	if name := b.cfg.Appservice.Displayname; name != "" {
		if err := b.client.SetDisplayName(ctx, name); err != nil {
			b.log.Warn().Err(err).Msg("Anzeigename nicht gesetzt")
		}
	}
	if av := b.cfg.Appservice.Avatar; av != "" {
		if uri, err := id.ParseContentURI(av); err == nil {
			if err := b.client.SetAvatarURL(ctx, uri); err != nil {
				b.log.Warn().Err(err).Msg("Avatar nicht gesetzt")
			}
		}
	}
}

// Run meldet an, richtet die Verschlüsselung ein und synct, bis ctx endet.
func (b *Bot) Run(ctx context.Context) error {
	if err := b.login(ctx); err != nil {
		return err
	}
	b.setProfile(ctx)

	helper, err := cryptohelper.NewCryptoHelper(b.client, []byte(b.cfg.PickleKey), b.cfg.Database)
	if err != nil {
		return fmt.Errorf("cryptohelper: %w", err)
	}
	helper.DecryptErrorCallback = func(evt *event.Event, err error) {
		b.log.Warn().Err(err).Stringer("room_id", evt.RoomID).Stringer("event_id", evt.ID).
			Msg("Nachricht nicht entschlüsselt (Schlüssel fehlen noch?)")
	}
	if err := helper.Init(ctx); err != nil {
		return fmt.Errorf("verschlüsselung: %w", err)
	}
	defer helper.Close()
	b.crypto = helper
	b.client.Crypto = helper

	b.started = time.Now()
	syncer := b.client.Syncer.(*mautrix.DefaultSyncer)
	syncer.OnEventType(event.StateMember, b.onMember)
	syncer.OnEventType(event.EventMessage, b.onMessage)

	b.log.Info().Str("user_id", b.client.UserID.String()).Int("providers", len(b.providers)).Msg("Vorschau-Dienst läuft")
	for {
		err := b.client.SyncWithContext(ctx)
		if ctx.Err() != nil {
			return nil
		}
		b.log.Error().Err(err).Msg("Sync abgebrochen, neuer Versuch in 10 s")
		select {
		case <-ctx.Done():
			return nil
		case <-time.After(10 * time.Second):
		}
	}
}

func (b *Bot) inviterAllowed(sender id.UserID) bool {
	return b.cfg.UserAllowed(string(sender))
}

func (b *Bot) onMember(ctx context.Context, evt *event.Event) {
	if evt.GetStateKey() != b.client.UserID.String() {
		return
	}
	mem := evt.Content.AsMember()
	if mem.Membership != event.MembershipInvite || !b.firstTime(evt.ID) {
		return
	}
	log := b.log.With().Stringer("room_id", evt.RoomID).Stringer("inviter", evt.Sender).Logger()
	if !b.inviterAllowed(evt.Sender) {
		log.Info().Msg("Einladung abgelehnt (nicht in allowed_inviters)")
		_, _ = b.client.LeaveRoom(ctx, evt.RoomID)
		return
	}
	if _, err := b.client.JoinRoomByID(ctx, evt.RoomID); err != nil {
		log.Error().Err(err).Msg("Beitritt fehlgeschlagen")
		return
	}
	log.Info().Msg("Raum beigetreten")
}

// firstTime: jede Nachricht nur einmal (Sync-Wiederholungen, entschlüsselt nachgereicht).
func (b *Bot) firstTime(evtID id.EventID) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	if _, ok := b.seen[evtID]; ok {
		return false
	}
	now := time.Now()
	b.seen[evtID] = now
	if len(b.seen) > 2000 {
		for k, t := range b.seen {
			if now.Sub(t) > time.Hour {
				delete(b.seen, k)
			}
		}
	}
	return true
}

func (b *Bot) onMessage(ctx context.Context, evt *event.Event) {
	if evt.Sender == b.client.UserID {
		return
	}
	// Nichts Altes nachholen (erster Start, lange Pause): nur Nachrichten der letzten 5 Minuten
	// vor dem Start und danach.
	if time.UnixMilli(evt.Timestamp).Before(b.started.Add(-5 * time.Minute)) {
		return
	}
	msg := evt.Content.AsMessage()
	if msg == nil || (msg.MsgType != event.MsgText && msg.MsgType != event.MsgEmote) {
		return // Notices (Bots, Bridges) und Medien nicht
	}
	if msg.RelatesTo != nil && msg.RelatesTo.GetReplaceID() != "" {
		return // Bearbeitungen: die Karte hängt am Original
	}
	formatted := ""
	if msg.Format == event.FormatHTML {
		formatted = msg.FormattedBody
	}
	found := links.Extract(msg.Body, formatted, b.cfg.MaxCards)
	if len(found) == 0 || !b.firstTime(evt.ID) {
		return
	}
	go b.handleLinks(ctx, evt, found)
}

func (b *Bot) handleLinks(ctx context.Context, evt *event.Event, found []string) {
	for _, link := range found {
		for _, p := range b.providers {
			if !p.Matches(link) {
				continue
			}
			log := b.log.With().Str("provider", p.Name()).Stringer("room_id", evt.RoomID).
				Stringer("event_id", evt.ID).Logger()
			fctx, cancel := context.WithTimeout(ctx, 20*time.Second)
			prev, err := p.Fetch(fctx, link)
			cancel()
			if errors.Is(err, providers.ErrNoPreview) {
				log.Debug().Msg("Keine Vorschau")
				break
			}
			if err != nil {
				log.Warn().Err(err).Msg("Karte nicht gebaut")
				break
			}
			content := map[string]any{
				"url":     link,
				"cardsV2": prev.CardsV2,
				"m.relates_to": map[string]any{
					"rel_type": "m.reference",
					"event_id": evt.ID,
				},
			}
			if _, err := b.client.SendMessageEvent(ctx, evt.RoomID, EventType, content); err != nil {
				log.Error().Err(err).Msg("Karte nicht gesendet")
			} else {
				log.Info().Msg("Karte gesendet")
			}
			break
		}
	}
}
