// Package providers: Anbieter, die für einen Link eine Karte bauen.
package providers

import (
	"context"
	"errors"

	"vorschau/pkg/cards"
)

// ErrNoPreview: der Anbieter kennt den Link, hat aber keine Karte (z. B. Forge antwortet {}).
var ErrNoPreview = errors.New("keine Vorschau")

// Preview ist der Inhalt eines com.deltastone.link_preview-Events ohne m.relates_to.
type Preview struct {
	CardsV2 []cards.Card
}

// Provider erkennt Links und baut Karten.
type Provider interface {
	Name() string
	// Matches sagt, ob der Anbieter für den Link zuständig ist (ohne Netz).
	Matches(link string) bool
	// Fetch baut die Karte. Schreibt nie etwas beim Dienst.
	Fetch(ctx context.Context, link string) (*Preview, error)
}
