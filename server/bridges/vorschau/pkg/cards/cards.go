// Package cards baut Google-Chat-Karten (Cards v2) in der Teilmenge, die der Messenger
// liest (lib/link_preview/card_formats.dart: Kopf, decoratedText, textParagraph, Knöpfe).
package cards

// Card ist eine Karte in Cards-v2-Form. Map statt Struct, damit Anbieter fertige Karten
// (z. B. die von Forge) unverändert durchreichen können.
type Card = map[string]any

// Field ist eine Zeile mit Beschriftung oben (decoratedText.topLabel).
type Field struct {
	Label string
	Value string
	Icon  string // materialIcon-Name, optional
}

// Button öffnet einen Link.
type Button struct {
	Text string
	URL  string
}

// Spec beschreibt eine einfache Karte.
type Spec struct {
	ID       string
	Title    string
	Subtitle string
	Text     string // Absatz unter dem Kopf, optional
	Fields   []Field
	Buttons  []Button
}

// Build macht aus der Spec eine cardsV2-Liste (`[{cardId, card}]`).
func Build(s Spec) []Card {
	header := map[string]any{"title": s.Title}
	if s.Subtitle != "" {
		header["subtitle"] = s.Subtitle
	}
	var widgets []any
	if s.Text != "" {
		widgets = append(widgets, map[string]any{"textParagraph": map[string]any{"text": s.Text}})
	}
	for _, f := range s.Fields {
		if f.Value == "" {
			continue
		}
		dt := map[string]any{"topLabel": f.Label, "text": f.Value}
		if f.Icon != "" {
			dt["startIcon"] = map[string]any{"materialIcon": map[string]any{"name": f.Icon}}
		}
		widgets = append(widgets, map[string]any{"decoratedText": dt})
	}
	if len(s.Buttons) > 0 {
		var buttons []any
		for _, b := range s.Buttons {
			buttons = append(buttons, map[string]any{
				"text":    b.Text,
				"onClick": map[string]any{"openLink": map[string]any{"url": b.URL}},
			})
		}
		widgets = append(widgets, map[string]any{"buttonList": map[string]any{"buttons": buttons}})
	}
	card := Card{"header": header}
	if len(widgets) > 0 {
		card["sections"] = []any{map[string]any{"widgets": widgets}}
	}
	id := s.ID
	if id == "" {
		id = "preview"
	}
	return []Card{{"cardId": id, "card": card}}
}
