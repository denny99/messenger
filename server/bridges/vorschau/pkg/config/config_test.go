package config

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"gopkg.in/yaml.v3"
)

func TestGenerateRegistration(t *testing.T) {
	dir := t.TempDir()
	cfgPath := filepath.Join(dir, "config.yaml")
	regPath := filepath.Join(dir, "registration.yaml")
	if err := os.WriteFile(cfgPath, []byte(Example), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := GenerateRegistration(cfgPath, regPath); err != nil {
		t.Fatal(err)
	}
	c, err := Load(cfgPath)
	if err != nil {
		t.Fatal(err)
	}
	var reg map[string]any
	raw, _ := os.ReadFile(regPath)
	if err := yaml.Unmarshal(raw, &reg); err != nil {
		t.Fatal(err)
	}
	if reg["as_token"] != c.Appservice.ASToken || reg["hs_token"] != c.Appservice.HSToken || reg["url"] != nil {
		t.Fatalf("Registrierung passt nicht zur Config: %v", reg)
	}
	if !strings.Contains(string(raw), `@vorschau:family-price\.de`) || reg["sender_localpart"] != "vorschau-appservice" {
		t.Fatalf("Namespace/Sender falsch: %s", raw)
	}
	// Kommentare der Beispiel-Config bleiben, Tokens bleiben beim zweiten Lauf gleich.
	before := c.Appservice.ASToken
	if err := GenerateRegistration(cfgPath, regPath); err != nil {
		t.Fatal(err)
	}
	after, _ := Load(cfgPath)
	cfgRaw, _ := os.ReadFile(cfgPath)
	if after.Appservice.ASToken != before || !strings.Contains(string(cfgRaw), "# Wer den Bot in Räume einladen darf") {
		t.Fatal("Tokens oder Kommentare verloren")
	}
}

func TestEnvOverride(t *testing.T) {
	dir := t.TempDir()
	cfgPath := filepath.Join(dir, "config.yaml")
	_ = os.WriteFile(cfgPath, []byte(Example), 0o600)
	_ = GenerateRegistration(cfgPath, filepath.Join(dir, "r.yaml"))
	t.Setenv("VORSCHAU_GITHUB_TOKEN", "aus-env")
	c, err := Load(cfgPath)
	if err != nil || c.GitHub.Token != "aus-env" || c.MaxCards != 2 {
		t.Fatalf("c=%+v err=%v", c, err)
	}
}

func TestForgeOAuthDefaults(t *testing.T) {
	dir := t.TempDir()
	cfgPath := filepath.Join(dir, "config.yaml")
	_ = os.WriteFile(cfgPath, []byte(strings.Replace(Example, `issuer: ""`, `issuer: https://user.deltastone.com`, 1)), 0o600)
	_ = GenerateRegistration(cfgPath, filepath.Join(dir, "r.yaml"))
	c, err := Load(cfgPath)
	if err != nil {
		t.Fatal(err)
	}
	o := c.Forge.OAuth
	if !o.Enabled() || o.Scope != "Forge:read" || o.StateFile != "/data/forge-oauth.json" || o.RedirectURI != "http://127.0.0.1:8976/callback" {
		t.Fatalf("Standardwerte falsch: %+v", o)
	}
}

func TestUserAllowed(t *testing.T) {
	c := &Config{AllowedInviters: []string{"family-price.de", "@gast:example.org"}}
	for user, want := range map[string]bool{
		"@denny:family-price.de":     true,
		"@gast:example.org":          true,
		"@anders:example.org":        false,
		"@x:evil-family-price.de":    false,
		"family-price.de":            false,
		"@x:family-price.de.evil.io": false,
	} {
		if got := c.UserAllowed(user); got != want {
			t.Errorf("%s: %v", user, got)
		}
	}
}
