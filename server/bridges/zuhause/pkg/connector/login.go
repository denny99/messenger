package connector

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"strings"
	"time"

	"maunium.net/go/mautrix/bridgev2"
	"maunium.net/go/mautrix/bridgev2/database"
	"maunium.net/go/mautrix/bridgev2/networkid"
)

// HALogin ist der Login-Ablauf: ein Schritt mit HA-Adresse und Token.
//
// Interaktiv ("login") fragt bridgev2 die Felder nacheinander ab und löscht die Nachricht mit dem
// Token selbst, weil das Feld vom Typ password ist. In einer Zeile geht es auch:
// "login ha - <token>" (Flow-ID zuerst, "-" = Vorgabe-Adresse); auch dann löscht bridgev2 die Nachricht.
type HALogin struct {
	User *bridgev2.User
	Main *ZuhauseConnector
	// HTTP ist für Tests austauschbar.
	HTTP *http.Client
}

var _ bridgev2.LoginProcessUserInput = (*HALogin)(nil)

const (
	loginStepInput    = "de.family-price.zuhause.input"
	loginStepComplete = "de.family-price.zuhause.complete"
)

func (hl *HALogin) defaultURL() string {
	if hl.Main != nil && hl.Main.Config.DefaultHAURL != "" {
		return hl.Main.Config.DefaultHAURL
	}
	return defaultHAURL
}

// validateURL: "-", "ok" oder leer übernimmt die Vorgabe.
func (hl *HALogin) validateURL(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	switch strings.ToLower(raw) {
	case "", "-", "ok", "standard":
		raw = hl.defaultURL()
	}
	return NormalizeHAURL(raw)
}

func (hl *HALogin) Start(ctx context.Context) (*bridgev2.LoginStep, error) {
	return &bridgev2.LoginStep{
		Type:         bridgev2.LoginStepTypeUserInput,
		StepID:       loginStepInput,
		Instructions: "Anmeldung bei Home Assistant: Adresse und ein langlebiges Zugriffstoken.",
		UserInputParams: &bridgev2.LoginUserInputParams{
			Fields: []bridgev2.LoginInputDataField{{
				Type:        bridgev2.LoginInputFieldTypeURL,
				ID:          "url",
				Name:        "Home-Assistant-Adresse",
				Description: fmt.Sprintf("„-“ schicken für %s", hl.defaultURL()),
				Validate:    hl.validateURL,
			}, {
				Type: bridgev2.LoginInputFieldTypePassword,
				ID:   "token",
				Name: "langlebiges Zugriffstoken",
				Description: "In HA: Profil → Sicherheit → Langlebige Zugriffstoken → Token erstellen. " +
					"Die Nachricht mit dem Token lösche ich gleich wieder.",
			}},
		},
	}, nil
}

func (hl *HALogin) Cancel() {}

// SubmitUserInput prüft Adresse und Token mit GET /api/ und legt den Login an.
func (hl *HALogin) SubmitUserInput(ctx context.Context, input map[string]string) (*bridgev2.LoginStep, error) {
	haURL, err := hl.validateURL(input["url"])
	if err != nil {
		return nil, err
	}
	token := strings.TrimSpace(input["token"])
	if token == "" {
		return nil, fmt.Errorf("kein Token angegeben")
	}
	httpClient := hl.HTTP
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 20 * time.Second}
	}
	ha := &HAClient{BaseURL: haURL, Token: token, HTTP: httpClient}
	if err := ha.CheckAPI(ctx); err != nil {
		if errors.Is(err, ErrUnauthorized) {
			return nil, fmt.Errorf("Home Assistant lehnt das Token ab (401). Bitte ein neues Token erstellen und nochmal „login“")
		}
		return nil, err
	}
	name, _ := ha.LocationName(ctx)
	if name == "" {
		name = haURL
	}

	ul, err := hl.User.NewLogin(ctx, &database.UserLogin{
		ID:         makeLoginID(hl.User),
		RemoteName: name,
		Metadata:   &UserLoginMetadata{HAURL: haURL, HAToken: token},
	}, &bridgev2.NewLoginParams{DeleteOnConflict: true})
	if err != nil {
		return nil, fmt.Errorf("Login speichern fehlgeschlagen: %w", err)
	}
	go ul.Client.Connect(ul.Log.WithContext(hl.User.Bridge.BackgroundCtx))
	return &bridgev2.LoginStep{
		Type:   bridgev2.LoginStepTypeComplete,
		StepID: loginStepComplete,
		Instructions: fmt.Sprintf("Angemeldet bei „%s“. Gleich kommen drei Chats: Hermes, Zuhause und Server.",
			name),
		CompleteParams: &bridgev2.LoginCompleteParams{UserLoginID: ul.ID, UserLogin: ul},
	}, nil
}

// makeLoginID: ein Login pro Matrix-Nutzer, die ID ist sein Localpart (z. B. "denny").
func makeLoginID(user *bridgev2.User) networkid.UserLoginID {
	return networkid.UserLoginID(user.MXID.Localpart())
}
