package oauth

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
)

// LoginOptions: was der einmalige Login braucht.
type LoginOptions struct {
	Issuer      string // z. B. https://user.deltastone.com
	Scope       string // z. B. Forge:read; leer = alle Rechte des Nutzers
	RedirectURI string // http://127.0.0.1:…/callback; muss nirgends laufen, die Adresse wird kopiert
	ClientName  string // steht auf der Zustimmungsseite
	StatePath   string // wohin Client und Tokens gespeichert werden
}

// Login führt den Menschen durch die Anmeldung: Client registrieren (oder den gespeicherten
// wiederverwenden), Link ausgeben, die Adresse nach dem Login von in lesen, Code tauschen,
// Stand speichern. Der Browser landet auf RedirectURI, die Seite lädt nicht; das ist gewollt,
// der Dienst läuft auf einem anderen Rechner.
func Login(ctx context.Context, hc *http.Client, opt LoginOptions, in io.Reader, out io.Writer) error {
	m, err := Discover(ctx, hc, opt.Issuer)
	if err != nil {
		return err
	}
	s := &State{Issuer: m.Issuer, TokenEndpoint: m.TokenEndpoint, RedirectURI: opt.RedirectURI, Scope: opt.Scope}
	// Den Client wiederverwenden, solange Issuer und Redirect gleich sind; sonst neu registrieren.
	if old, err := Load(opt.StatePath); err == nil && old.Issuer == m.Issuer && old.RedirectURI == opt.RedirectURI {
		s.ClientID = old.ClientID
	}
	if s.ClientID == "" {
		if s.ClientID, err = Register(ctx, hc, m, opt.ClientName, opt.RedirectURI); err != nil {
			return err
		}
	}

	verifier, challenge := PKCE()
	state := RandomState()
	fmt.Fprintf(out, "1. Diesen Link im Browser öffnen, anmelden und zustimmen:\n\n%s\n\n",
		AuthorizeURL(m, s.ClientID, opt.RedirectURI, opt.Scope, state, challenge))
	fmt.Fprintf(out, "2. Der Browser springt danach auf %s… und zeigt einen Fehler. Das ist richtig.\n", opt.RedirectURI)
	fmt.Fprint(out, "   Die ganze Adresse aus der Adresszeile kopieren und hier einfügen (innerhalb von 60 s):\n> ")

	line, err := bufio.NewReader(in).ReadString('\n')
	if err != nil && !(errors.Is(err, io.EOF) && strings.TrimSpace(line) != "") {
		return fmt.Errorf("keine Eingabe: %w", err)
	}
	code, err := CodeFromRedirect(line, state)
	if err != nil {
		return err
	}
	if err := Exchange(ctx, hc, s, code, verifier); err != nil {
		return err
	}
	if err := s.Save(opt.StatePath); err != nil {
		return err
	}
	fmt.Fprintf(out, "\nAngemeldet (Scope %q). Gespeichert in %s; jetzt den Dienst neu starten.\n", s.Scope, opt.StatePath)
	return nil
}
