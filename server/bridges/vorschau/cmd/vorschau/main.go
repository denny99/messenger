// Vorschau-Dienst: hängt Karten für Forge- und GitHub-Links an Matrix-Nachrichten.
//
//	vorschau -e -c /data/config.yaml                       Beispiel-Config schreiben
//	vorschau -g -c /data/config.yaml -r /data/registration.yaml  Tokens + Registrierung
//	vorschau -forge-login -c /data/config.yaml             einmal bei Forge (OAuth) anmelden
//	vorschau -c /data/config.yaml                          Dienst starten
package main

import (
	"context"
	"flag"
	"fmt"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/rs/zerolog"

	"vorschau/pkg/api"
	"vorschau/pkg/bot"
	"vorschau/pkg/config"
	"vorschau/pkg/oauth"
	"vorschau/pkg/providers"
)

var Tag = "dev"

func main() {
	cfgPath := flag.String("c", "config.yaml", "Config-Datei")
	regPath := flag.String("r", "registration.yaml", "Registrierungs-Datei (für -g)")
	example := flag.Bool("e", false, "Beispiel-Config nach -c schreiben und beenden")
	generate := flag.Bool("g", false, "Tokens setzen, Registrierung nach -r schreiben und beenden")
	forgeLogin := flag.Bool("forge-login", false, "einmal per OAuth bei Forge anmelden (forge.oauth) und beenden")
	flag.Parse()

	switch {
	case *example:
		if _, err := os.Stat(*cfgPath); err == nil {
			fail(fmt.Errorf("%s gibt es schon", *cfgPath))
		}
		fail(os.WriteFile(*cfgPath, []byte(config.Example), 0o600))
		return
	case *generate:
		fail(config.GenerateRegistration(*cfgPath, *regPath))
		return
	}

	cfg, err := config.Load(*cfgPath)
	fail(err)
	hc := &http.Client{Timeout: 20 * time.Second}
	if *forgeLogin {
		fail(loginForge(cfg, hc))
		return
	}
	level, err := zerolog.ParseLevel(cfg.LogLevel)
	if err != nil || cfg.LogLevel == "" {
		level = zerolog.InfoLevel
	}
	log := zerolog.New(zerolog.ConsoleWriter{Out: os.Stdout, TimeFormat: time.DateTime, NoColor: true}).
		Level(level).With().Timestamp().Logger()
	log.Info().Str("version", Tag).Msg("Start")

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	var provs []providers.Provider
	if cfg.Forge.Configured() {
		forge := providers.NewForge(cfg.Forge, hc)
		if cfg.Forge.OAuth.Enabled() {
			src, err := oauth.NewSource(cfg.Forge.OAuth.StateFile, hc)
			if err != nil {
				log.Error().Err(err).Msg("Forge-OAuth nicht bereit")
				forge = withoutOAuth(cfg.Forge, forge, log)
			} else {
				forge.UseOAuth(src)
				// Täglich erneuern, damit Refresh-Token (30 Tage) und Client (180 Tage) nicht auslaufen.
				go src.KeepAlive(ctx, 24*time.Hour, func(err error) {
					log.Error().Err(err).Msg("Forge-OAuth: Erneuern fehlgeschlagen")
				})
			}
		}
		if forge != nil {
			provs = append(provs, forge)
		}
	} else {
		log.Warn().Msg("Forge ohne Zugang: keine Forge-Karten")
	}
	if cfg.GitHub.Token != "" {
		provs = append(provs, providers.NewGitHub(cfg.GitHub, hc))
	} else {
		log.Warn().Msg("GitHub ohne Token: keine GitHub-Karten")
	}

	if cfg.API.Listen != "-" {
		srv := api.New(cfg.Homeserver.Address, cfg.UserAllowed, provs, hc, log.With().Str("component", "api").Logger())
		go func() {
			log.Info().Str("listen", cfg.API.Listen).Msg("Endpoint für die App")
			if err := srv.ListenAndServe(ctx, cfg.API.Listen); err != nil {
				log.Error().Err(err).Msg("Endpoint für die App beendet")
			}
		}()
	}
	fail(bot.New(cfg, log, provs).Run(ctx))
}

// withoutOAuth: OAuth ist eingestellt, aber nicht angemeldet. Mit preview_token oder Lese-Nutzer
// geht es trotzdem; sonst gibt es keine Forge-Karten (nil).
func withoutOAuth(c providers.ForgeConfig, forge *providers.Forge, log zerolog.Logger) *providers.Forge {
	if (c.PreviewURL != "" && c.PreviewToken != "") || (c.Username != "" && c.Password != "") {
		return forge
	}
	log.Warn().Msg("Forge ohne Zugang: keine Forge-Karten")
	return nil
}

// loginForge: einmaliger OAuth-Login für den Forge-Endpoint, interaktiv im Terminal.
func loginForge(cfg *config.Config, hc *http.Client) error {
	o := cfg.Forge.OAuth
	if !o.Enabled() {
		return fmt.Errorf("forge.oauth.issuer fehlt in der Config (z. B. https://user.deltastone.com)")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Minute)
	defer cancel()
	return oauth.Login(ctx, hc, oauth.LoginOptions{
		Issuer:      o.Issuer,
		Scope:       o.Scope,
		RedirectURI: o.RedirectURI,
		ClientName:  "Omnigram Vorschau-Dienst",
		StatePath:   o.StateFile,
	}, os.Stdin, os.Stdout)
}

func fail(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, "Fehler:", err)
		os.Exit(1)
	}
}
