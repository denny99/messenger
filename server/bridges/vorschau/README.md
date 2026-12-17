# Vorschau – Karten für Links, die nur mit Anmeldung etwas zeigen

Go, mautrix-go v0.24.2 (wie `zuhause` und `teamspeak`), Verschlüsselung über goolm (kein libolm).

Manche Links zeigen ohne Anmeldung nichts: Forge (Login-Seite) und private GitHub-Repos. Google Chat, Slack und Teams
lösen das am Server, mit einer App, die die Daten lesen darf. Der Vorschau-Dienst macht dasselbe für Matrix: Er holt
die Daten mit den Zugängen aus **seiner** Config und baut eine Karte. Die App braucht dafür keine Tokens.

Zwei Wege zur Karte:

- **Direkt für die App** (Standard): Für Forge- und GitHub-Links fragt die App
  `POST /_matrix/provision/vorschau/v3/preview` mit `{"url": "…"}` und ihrem Matrix-Token, so wie sie die
  Provisioning-API der Bridges fragt. Der Proxy `bridge-provision` reicht das an Port 29342 des Dienstes weiter
  (`api.listen`). Der Dienst prüft das Token per `whoami` beim Homeserver (5 min gemerkt), lässt nur Nutzer aus
  `allowed_inviters` zu und antwortet `{"url", "cardsV2"}` oder `{}`. Kein Bot im Raum, auch in verschlüsselten
  Räumen und schon bei der ersten Nachricht. Die App merkt sich die Karte 24 h (`lib/link_preview/link_preview_service.dart`).
- **Bot im Raum**: Wer `@vorschau` in einen Raum einlädt, bekommt die Karte als Event an der Nachricht (unten). Das
  ist nur nötig für Clients ohne den direkten Abruf.

| Anbieter | Links | Zugang |
|---|---|---|
| Forge | `https://forge.deltastone.com/ticket/<id>` (mit Forge-Endpoint auch Wiki, Releases, Projekte) | deltastone-API-Token für den Forge-Endpoint **oder** Lese-Nutzer, siehe unten |
| GitHub | `github.com/<owner>/<repo>/pull/<n>`, `/issues/<n>`, `/commit/<sha>` (auch mit `/files`, `#…`) | Token, nur lesen |

Öffentliche Links lässt der Dienst in Ruhe; die zeigt die App selbst (Open Graph, oEmbed).

## Wie die Karte in die App kommt

Der Bot schickt je Link ein Event vom Typ `com.deltastone.link_preview`, bezogen auf die Nachricht:

```json
{
  "url": "https://forge.deltastone.com/ticket/6650abc",
  "cardsV2": [{"cardId": "forge-ticket", "card": {"header": {"title": "OMNI-7", "subtitle": "…"}, "sections": […]}}],
  "m.relates_to": {"rel_type": "m.reference", "event_id": "$nachricht"}
}
```

`cardsV2` ist das Kartenformat von Google Chat (Cards v2). Die App liest es in `lib/link_preview/card_formats.dart`
und zeigt die Karte unter der Nachricht (`message_link_previews.dart`). `url` ist genau der Link, den auch die App
in der Nachricht findet: `pkg/links` ist eine Kopie von `extractLinks` (Satzzeichen am Ende weg, nichts aus Code
und Antwort-Zitaten, höchstens zwei Links je Nachricht).

## Verschlüsselte Räume

Der Bot hat ein eigenes Gerät und kann verschlüsselte Räume lesen und verschlüsselt antworten (cryptohelper von
mautrix-go). Dafür ist er ein normaler Nutzer im Namensraum des Appservice und holt Ereignisse selbst per `/sync`.
Synapse muss ihm nichts schicken (`url: null` in der Registrierung) und braucht keine experimentellen Schalter.

- Der Bot sieht nur Räume, in die ihn jemand von `allowed_inviters` einlädt. Einladungen anderer lehnt er ab.
- In einem verschlüsselten Raum liest er erst Nachrichten nach seinem Beitritt. Omnigram gibt die Schlüssel an sein
  Gerät weiter, wie an jedes Gerät eines Mitglieds.
- Der Absender des Appservice (`sender_localpart`, `vorschau-appservice`) ist ein anderer Nutzer als der Bot:
  Synapse verbietet dem Absender `/sync`.
- Die Schlüssel liegen in `/data/vorschau.db`, geschützt mit `pickle_key`. Datei und Schlüssel gehören zusammen;
  geht eins verloren, `session.json` und `vorschau.db` löschen, dann legt der Bot ein neues Gerät an.

## Zugänge

Geheimnisse stehen nur in der Config auf dem Server (oder in Umgebungsvariablen, siehe `example-config.yaml`), nie
im Repo.

**GitHub:** ein *fine-grained personal access token* (GitHub → Settings → Developer settings) mit Zugriff auf die
gewünschten Repos und nur Lese-Rechten: *Metadata*, *Contents*, *Issues*, *Pull requests*. In die Config unter
`github.token`; mit `github.owners` lassen sich Karten auf eigene Konten begrenzen.

**Forge** ist Produktion; der Dienst liest nur. Forge hat (Stand Dezember 2026) keinen API-Schlüssel und kein
Dienstkonto. Zwei Wege:

1. **Forge-Endpoint** (`forge.preview_url` = `https://forge.deltastone.com/api/integrations/link-preview`): Forge
   liefert für eine URL die fertige Karte, dieselbe wie in Google Chat, für Tickets, Wiki, Releases und Projekte. In
   Forge ist nichts einzustellen (seit dem Forge-Release vom 17.12.2026, [deltastone/ds-forge#81](https://github.com/deltastone/ds-forge/pull/81)).
   Anmeldung, bevorzugt **OAuth**: `forge.oauth.issuer` = `https://user.deltastone.com` und einmal `-forge-login`
   (siehe Einrichten). Danach erneuert der Dienst das Token selbst (Scope `Forge:read`, Stand in
   `/data/forge-oauth.json`). Ist er länger als 30 Tage aus, einmal neu anmelden. **Oder** ein festes
   deltastone-API-Token in `forge.preview_token`. Hintergrund in [docs/forge-endpoint.md](docs/forge-endpoint.md).
2. **Lese-Nutzer** (`forge.username`, `forge.password`): ein deltastone-Nutzer, der in Forge nur lesen darf. Der
   Dienst meldet sich per Basic-Auth an (`POST /api/v1/auth/login`), liest `GET /api/v1/tickets/<id>` und baut die
   Karte wie Forge (Schlüssel, Titel, Status, Priorität, Typ, „In Forge öffnen“). Nur Ticket-Links.

Ohne Zugang für einen Anbieter läuft der Dienst trotzdem und meldet das beim Start.

## Einrichten

Wie die anderen eigenen Bridges (siehe [server/README.md](../../README.md#3-bridges-einrichten)):

```bash
mkdir -p data/vorschau && sudo chown 1337:1337 data/vorschau
docker compose build vorschau
docker compose run --rm vorschau -e -c /data/config.yaml      # schreibt data/vorschau/config.yaml
# config.yaml ausfüllen: homeserver, allowed_inviters, Zugänge (oben). Dann:
docker compose run --rm vorschau -g -c /data/config.yaml -r /data/registration.yaml
cp data/vorschau/registration.yaml data/synapse/appservices/vorschau.yaml
# in homeserver.yaml unter app_service_config_files: - /data/appservices/vorschau.yaml
# nur mit forge.oauth: einmal bei Forge anmelden (Link öffnen, Adresse danach zurück einfügen)
docker compose run --rm vorschau -forge-login -c /data/config.yaml
docker compose restart synapse && docker compose up -d vorschau
docker compose logs -f vorschau
```

Damit die App die Karten direkt holen kann, braucht der Proxy `bridge-provision` den Eintrag
`vorschau vorschau:29342;` in `bridges/provision/nginx.conf` (steht im Beispiel schon drin), danach
`docker compose restart bridge-provision`. Port 29342 nicht nach außen freigeben. Prüfen:

```bash
curl -s -X POST -d '{"url":"x"}' https://<domain>/_matrix/provision/vorschau/v3/preview   # → M_MISSING_TOKEN, 401
```

**Forge-Login (`-forge-login`):** registriert den Dienst beim User Management (einmal, wird wiederverwendet) und gibt
einen Link aus. Im Browser anmelden und zustimmen; danach springt der Browser auf
`http://127.0.0.1:8976/callback?code=…` und zeigt einen Fehler, weil dort nichts läuft. Das ist richtig: die ganze
Adresse aus der Adresszeile kopieren und ins Terminal einfügen (der Code gilt 60 s). Neu anmelden geht jederzeit mit
demselben Befehl, danach `docker compose restart vorschau`. Im Log heißt `OAuth-Anmeldung fehlt oder ist abgelaufen`:
neu anmelden.

`-g` setzt `as_token`, `hs_token` und `pickle_key` in der Config (nur wenn leer) und schreibt die Registrierung.
Ein zweites `-g` ändert die Tokens nicht.

**Benutzen:** nichts zu tun. Einen Forge- oder GitHub-Link schicken, die App holt die Karte selbst (im Log
`Karte geliefert (App)`). Nur für Clients ohne diesen Abruf: den Bot `@vorschau:<domain>` in den Raum einladen, dann
hängt er die Karte nach ein bis zwei Sekunden an die Nachricht (im Log `Karte gesendet`). Wenn keine Karte kommt,
steht der Grund im Log (z. B. `HTTP 401` = Zugang falsch, `Keine Vorschau` = Forge kennt den Link nicht;
`M_FORBIDDEN` an die App = Nutzer nicht in `allowed_inviters`).

## Entwickeln

```bash
go test -tags goolm ./...
go build -tags goolm ./cmd/vorschau
```

Ende-zu-Ende gegen ein Wegwerf-Synapse geht mit Docker: Synapse mit `enable_registration` und der Registrierung
starten, den Dienst mit `forge.base_url` auf einen Stub zeigen lassen, einen Test-Client (mautrix-go mit
cryptohelper) einen verschlüsselten Raum anlegen, `@vorschau` einladen und einen Link schicken lassen. So am
17.12.2026 geprüft: Einladung angenommen, Nachricht entschlüsselt, Karte verschlüsselt und mit passendem
`m.reference` zurück.

## Grenzen

- Bearbeitete Nachrichten bekommen keine neue Karte; gelöschte Nachrichten behalten ihre Karte im Verlauf
  (die App zeigt sie nicht mehr, weil die Nachricht fehlt).
- Die App fragt nur bei Forge-Links und GitHub-PRs, -Issues und -Commits (`isPreviewServiceUrl`); neue Anbieter
  brauchen auch dort einen Eintrag.
- Nach einer Pause holt der Bot höchstens Nachrichten der letzten fünf Minuten vor dem Start nach.
- Die App zeigt jede `com.deltastone.link_preview`-Karte im Raum, egal wer sie schickt. Wer Mitglied ist, könnte also
  eine falsche Karte an fremde Nachrichten hängen.
