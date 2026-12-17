// Package config: config.yaml des Vorschau-Dienstes und die Appservice-Registrierung.
package config

import (
	"crypto/rand"
	_ "embed"
	"encoding/base64"
	"fmt"
	"os"
	"strings"

	"gopkg.in/yaml.v3"

	"vorschau/pkg/providers"
)

//go:embed example-config.yaml
var Example string

type Config struct {
	Homeserver struct {
		Address string `yaml:"address"`
		Domain  string `yaml:"domain"`
	} `yaml:"homeserver"`
	Appservice struct {
		ID          string `yaml:"id"`
		ASToken     string `yaml:"as_token"`
		HSToken     string `yaml:"hs_token"`
		Username    string `yaml:"username"`
		Displayname string `yaml:"displayname"`
		Avatar      string `yaml:"avatar"`
	} `yaml:"appservice"`
	// Wer den Bot in Räume einladen und Karten direkt abrufen darf: ganze Server
	// ("family-price.de") oder Matrix-IDs.
	AllowedInviters []string `yaml:"allowed_inviters"`
	// HTTP-Endpoint für die App (POST /_matrix/provision/v3/preview), erreichbar über den Proxy
	// bridge-provision. Standard :29342; "-" schaltet ihn ab.
	API struct {
		Listen string `yaml:"listen"`
	} `yaml:"api"`
	// SQLite-Datei für Sync-Stand, Raumzustand und Schlüssel.
	Database  string `yaml:"database"`
	PickleKey string `yaml:"pickle_key"`
	// Höchstens so viele Karten je Nachricht (der Messenger zeigt 2).
	MaxCards int                    `yaml:"max_cards"`
	Forge    providers.ForgeConfig  `yaml:"forge"`
	GitHub   providers.GitHubConfig `yaml:"github"`
	LogLevel string                 `yaml:"log_level"`
}

func Load(path string) (*Config, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var c Config
	if err := yaml.Unmarshal(raw, &c); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	// Geheimnisse dürfen auch aus der Umgebung kommen (z. B. env_file in Compose).
	envOr := func(dst *string, key string) {
		if v := os.Getenv(key); v != "" {
			*dst = v
		}
	}
	envOr(&c.GitHub.Token, "VORSCHAU_GITHUB_TOKEN")
	envOr(&c.Forge.PreviewToken, "VORSCHAU_FORGE_PREVIEW_TOKEN")
	envOr(&c.Forge.Username, "VORSCHAU_FORGE_USERNAME")
	envOr(&c.Forge.Password, "VORSCHAU_FORGE_PASSWORD")
	if o := &c.Forge.OAuth; o.Enabled() {
		if o.Scope == "" {
			o.Scope = "Forge:read"
		}
		if o.StateFile == "" {
			o.StateFile = "/data/forge-oauth.json"
		}
		if o.RedirectURI == "" {
			o.RedirectURI = "http://127.0.0.1:8976/callback"
		}
	}
	if c.API.Listen == "" {
		c.API.Listen = ":29342"
	}
	if c.MaxCards <= 0 {
		c.MaxCards = 2
	}
	if c.Appservice.Username == "" {
		c.Appservice.Username = "vorschau"
	}
	if c.Appservice.ID == "" {
		c.Appservice.ID = "vorschau"
	}
	if c.Database == "" {
		c.Database = "/data/vorschau.db"
	}
	return &c, c.validate()
}

func (c *Config) validate() error {
	var missing []string
	if c.Homeserver.Address == "" {
		missing = append(missing, "homeserver.address")
	}
	if c.Homeserver.Domain == "" {
		missing = append(missing, "homeserver.domain")
	}
	if c.Appservice.ASToken == "" || c.Appservice.HSToken == "" {
		missing = append(missing, "appservice.as_token/hs_token (mit -g erzeugen)")
	}
	if c.PickleKey == "" {
		missing = append(missing, "pickle_key (mit -g erzeugen)")
	}
	if len(missing) > 0 {
		return fmt.Errorf("fehlt in der Config: %s", strings.Join(missing, ", "))
	}
	return nil
}

// UserAllowed: steht die Matrix-ID (oder ihr Server) in allowed_inviters?
func (c *Config) UserAllowed(userID string) bool {
	server := userID
	if i := strings.Index(userID, ":"); i >= 0 {
		server = userID[i+1:]
	}
	for _, a := range c.AllowedInviters {
		if strings.HasPrefix(a, "@") {
			if a == userID {
				return true
			}
		} else if strings.HasPrefix(userID, "@") && server == a {
			return true
		}
	}
	return false
}

func randomToken() string {
	b := make([]byte, 48)
	_, _ = rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b)
}

// GenerateRegistration setzt fehlende Tokens in der Config (Datei wird umgeschrieben, nur die
// drei Schlüssel) und schreibt die Registrierung für Synapse. Der Dienst holt Ereignisse selbst
// per /sync, Synapse muss ihm nichts schicken: url ist null.
func GenerateRegistration(configPath, registrationPath string) error {
	raw, err := os.ReadFile(configPath)
	if err != nil {
		return err
	}
	var doc yaml.Node
	if err := yaml.Unmarshal(raw, &doc); err != nil {
		return err
	}
	var c Config
	if err := doc.Decode(&c); err != nil {
		return err
	}
	set := func(path []string, value string) {
		node := doc.Content[0]
		for i, key := range path {
			var next *yaml.Node
			for j := 0; j+1 < len(node.Content); j += 2 {
				if node.Content[j].Value == key {
					next = node.Content[j+1]
				}
			}
			if next == nil {
				kind := yaml.MappingNode
				if i == len(path)-1 {
					kind = yaml.ScalarNode
				}
				next = &yaml.Node{Kind: kind}
				node.Content = append(node.Content, &yaml.Node{Kind: yaml.ScalarNode, Value: key}, next)
			}
			node = next
		}
		node.Kind, node.Tag, node.Value = yaml.ScalarNode, "!!str", value
	}
	if c.Appservice.ASToken == "" {
		c.Appservice.ASToken = randomToken()
		set([]string{"appservice", "as_token"}, c.Appservice.ASToken)
	}
	if c.Appservice.HSToken == "" {
		c.Appservice.HSToken = randomToken()
		set([]string{"appservice", "hs_token"}, c.Appservice.HSToken)
	}
	if c.PickleKey == "" {
		set([]string{"pickle_key"}, randomToken())
	}
	out, err := yaml.Marshal(&doc)
	if err != nil {
		return err
	}
	if err := os.WriteFile(configPath, out, 0o600); err != nil {
		return err
	}

	id := c.Appservice.ID
	if id == "" {
		id = "vorschau"
	}
	user := c.Appservice.Username
	if user == "" {
		user = "vorschau"
	}
	domain := strings.ReplaceAll(c.Homeserver.Domain, ".", `\.`)
	reg := map[string]any{
		"id":       id,
		"url":      nil,
		"as_token": c.Appservice.ASToken,
		"hs_token": c.Appservice.HSToken,
		// Synapse lässt den Absender eines Appservice kein /sync machen (NotImplementedError).
		// Der Bot ist deshalb ein eigener Nutzer im Namensraum, der Absender bleibt ungenutzt.
		"sender_localpart": user + "-appservice",
		"rate_limited":     false,
		"namespaces": map[string]any{
			"users": []any{map[string]any{"regex": "@" + user + ":" + domain, "exclusive": true}},
		},
	}
	regOut, err := yaml.Marshal(reg)
	if err != nil {
		return err
	}
	return os.WriteFile(registrationPath, regOut, 0o600)
}
