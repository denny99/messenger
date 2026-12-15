package connector

import (
	"context"
	"embed"
	"time"

	"maunium.net/go/mautrix/bridgev2"
	"maunium.net/go/mautrix/bridgev2/networkid"
	"maunium.net/go/mautrix/event"
)

// Symbole der drei Chats (Material Icons home, smart_toy, dns auf Farbe, 256 px).
// Die Version im Avatar-ID lässt die Bridge ein geändertes Bild neu hochladen.
//
//go:embed icons/*.png
var iconFiles embed.FS

const iconVersion = "v1"

func iconBytes(id networkid.PortalID) []byte {
	name := "zuhause"
	switch id {
	case PortalHermes:
		name = "hermes"
	case PortalServer:
		name = "server"
	}
	data, _ := iconFiles.ReadFile("icons/" + name + ".png")
	return data
}

// portalAvatar dient als Bild des Chats und seines Ghosts.
func portalAvatar(id networkid.PortalID) *bridgev2.Avatar {
	data := iconBytes(id)
	if data == nil {
		return nil
	}
	return &bridgev2.Avatar{
		ID:  networkid.AvatarID("zuhause-" + iconVersion + "-" + string(id)),
		Get: func(context.Context) ([]byte, error) { return data, nil },
	}
}

// ensureSpaceIcon setzt das Haus als Bild des Zuhause-Spaces, einmal je Version
// (der Space entsteht vor dem ersten Avatar, NetworkIcon gilt nur für neue).
func (c *ZuhauseClient) ensureSpaceIcon(ctx context.Context) {
	if c.Meta.SpaceIcon == iconVersion {
		return
	}
	log := c.UserLogin.Log
	spaceID, err := c.UserLogin.GetSpaceRoom(ctx)
	if err != nil || spaceID == "" {
		log.Debug().Err(err).Msg("Kein Space für das Symbol")
		return
	}
	bot := c.UserLogin.Bridge.Bot
	mxc, _, err := bot.UploadMedia(ctx, "", iconBytes(PortalHaus), "zuhause.png", "image/png")
	if err != nil {
		log.Warn().Err(err).Msg("Space-Symbol nicht hochgeladen")
		return
	}
	content := &event.Content{Parsed: &event.RoomAvatarEventContent{URL: mxc}}
	if _, err = bot.SendState(ctx, spaceID, event.StateRoomAvatar, "", content, time.Time{}); err != nil {
		log.Warn().Err(err).Msg("Space-Symbol nicht gesetzt")
		return
	}
	c.Meta.SpaceIcon = iconVersion
	if err = c.UserLogin.Save(ctx); err != nil {
		log.Warn().Err(err).Msg("Login nicht gespeichert")
	}
}
