package links

import (
	"reflect"
	"testing"
)

func TestExtract(t *testing.T) {
	cases := []struct {
		name, body, html string
		want             []string
	}{
		{"Satzzeichen", "Schau mal https://forge.deltastone.com/ticket/abc123.", "", []string{"https://forge.deltastone.com/ticket/abc123"}},
		{"Klammer", "(siehe https://github.com/a/b/pull/1)", "", []string{"https://github.com/a/b/pull/1"}},
		{"Klammer in URL", "https://de.wikipedia.org/wiki/Foo_(Bar)", "", []string{"https://de.wikipedia.org/wiki/Foo_(Bar)"}},
		{"Code und Zitat", "> https://alt.example\n`https://code.example` ```\nhttps://block.example\n``` https://ok.example", "", []string{"https://ok.example"}},
		{"Höchstens zwei, ohne Doppelte", "https://a.example https://a.example https://b.example https://c.example", "", []string{"https://a.example", "https://b.example"}},
		{"matrix.to nicht", "https://matrix.to/#/@x:y https://ok.example", "", []string{"https://ok.example"}},
		{"HTML", "egal", `<mx-reply><a href="https://alt.example">x</a></mx-reply>Hier <a href="https://forge.deltastone.com/ticket/1">Ticket</a> und <code>https://code.example</code> https://text.example!`,
			[]string{"https://forge.deltastone.com/ticket/1", "https://text.example"}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			got := Extract(c.body, c.html, 2)
			if !reflect.DeepEqual(got, c.want) {
				t.Fatalf("got %v, want %v", got, c.want)
			}
		})
	}
}
