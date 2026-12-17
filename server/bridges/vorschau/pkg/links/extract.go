// Package links holt Links aus Matrix-Nachrichten, genau wie der Messenger es tut
// (lib/link_preview/url_patterns.dart, extractLinks). Der Client ordnet eine Karte
// über die URL zu: sie muss Zeichen für Zeichen dem Link entsprechen, den er selbst findet.
package links

import (
	"net/url"
	"regexp"
	"strings"

	"golang.org/x/net/html"
	"golang.org/x/net/html/atom"
)

var urlInText = regexp.MustCompile("(?i)https?://[^\\s<>\"'`]+")

// Satzzeichen am Ende gehören fast nie zur URL.
func trimTrailing(u string) string {
	for len(u) > 0 {
		r := []rune(u)
		last := r[len(r)-1]
		if !strings.ContainsRune(".,;:!?»”’'", last) {
			break
		}
		u = string(r[:len(r)-1])
	}
	// Schließende Klammer nur abschneiden, wenn keine öffnende in der URL ist.
	if strings.HasSuffix(u, ")") && !strings.Contains(u, "(") {
		u = u[:len(u)-1]
	}
	return u
}

// Previewable: http(s) mit Host, nicht matrix.to.
func Previewable(raw string) bool {
	u, err := url.Parse(raw)
	if err != nil || u.Host == "" {
		return false
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return false
	}
	return u.Hostname() != "matrix.to"
}

var (
	codeFence  = regexp.MustCompile("```[\\s\\S]*?```")
	inlineCode = regexp.MustCompile("`[^`\\n]*`")
)

// Extract gibt höchstens max Links in Reihenfolge zurück, ohne Doppelte. Bei HTML nur echte
// Links und Text außerhalb von Code und Antwort-Zitat, sonst der Klartext ohne Code und
// ohne Zitatzeilen („> “).
func Extract(body, formattedBody string, max int) []string {
	var found []string
	add := func(raw string) {
		u := trimTrailing(strings.TrimSpace(raw))
		if len(found) >= max || !Previewable(u) {
			return
		}
		for _, f := range found {
			if f == u {
				return
			}
		}
		found = append(found, u)
	}

	if formattedBody != "" {
		nodes, err := html.ParseFragment(strings.NewReader(formattedBody), &html.Node{
			Type: html.ElementNode, Data: "body", DataAtom: atom.Body,
		})
		if err == nil {
			var visit func(n *html.Node)
			visit = func(n *html.Node) {
				switch n.Type {
				case html.ElementNode:
					switch n.Data {
					case "mx-reply", "code", "pre":
						return
					case "a":
						for _, a := range n.Attr {
							if a.Key == "href" {
								add(a.Val)
							}
						}
						return
					}
				case html.TextNode:
					for _, m := range urlInText.FindAllString(n.Data, -1) {
						add(m)
					}
				}
				for c := n.FirstChild; c != nil; c = c.NextSibling {
					visit(c)
				}
			}
			for _, n := range nodes {
				visit(n)
			}
			return found
		}
	}

	text := codeFence.ReplaceAllString(body, " ")
	text = inlineCode.ReplaceAllString(text, " ")
	var kept []string
	for _, l := range strings.Split(text, "\n") {
		if !strings.HasPrefix(l, "> ") {
			kept = append(kept, l)
		}
	}
	for _, m := range urlInText.FindAllString(strings.Join(kept, "\n"), -1) {
		add(m)
	}
	return found
}
