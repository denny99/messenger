# Server für den Messenger aufsetzen

Der Messenger ist ein Matrix-Client. Alles, was er aus WhatsApp, Signal, Discord, Google Chat, Steam und Mail
zeigt, kommt über **Bridges** auf einem eigenen Matrix-Server. Diese Anleitung baut den Server dafür auf:
Synapse, Postgres, die Bridges, Push fürs iPhone. Am Ende meldest du dich in der App an und verbindest die
Netze unter *Einstellungen → Netze verbinden*.

Was du brauchst:

- einen Rechner, der dauernd läuft, mit Docker und Docker Compose (ein Raspberry Pi 4/5 mit 4 GB reicht für
  eine Familie);
- eine eigene Domain, unter der der Server von außen per HTTPS erreichbar ist (Reverse Proxy mit Zertifikat,
  z. B. Caddy, nginx, Traefik oder ein Tunnel wie Pangolin/Cloudflare, wenn du zu Hause keine öffentliche IP hast);
- für Push auf iPhone/Mac: einen Apple-Developer-Account (eigene App-Kennung, eigene Push-Zertifikate).

In diesem Ordner:

| Datei | Wofür |
|---|---|
| `docker-compose.example.yml` | Alle Dienste. Nimm nur die Bridges, die du brauchst |
| `doublepuppet.example.yaml` | Registrierung für Double Puppeting (eine für alle Bridges) |
| `sygnal.example.yaml` | Push-Gateway für Apple Push |
| `bridges/<bridge>/` | Eigene Images: Dockerfile plus Patch auf eine gepinnte Upstream-Version, siehe [Patches](#patches) |

> Die Dockerfiles bauen aus den Upstream-Repos (GitHub) und wenden die Patches an. Kommentare darin nennen
> Pfade des ursprünglichen Setups (`~/IdeaProjects/privat/…`), die du nicht brauchst.

## 1. Synapse und Postgres

```bash
mkdir -p data/synapse/appservices data/postgres
cp docker-compose.example.yml docker-compose.yml
echo "POSTGRES_PASSWORD=$(openssl rand -hex 24)" > data/.env && chmod 600 data/.env
```

`homeserver.yaml` erzeugen (Domain einsetzen, `example.org` steht hier und unten für deine Domain):

```bash
docker run --rm -v "$PWD/data/synapse:/data" -e SYNAPSE_SERVER_NAME=example.org -e SYNAPSE_REPORT_STATS=no \
  matrixdotorg/synapse:v1.167.0 generate
```

In `data/synapse/homeserver.yaml` anpassen:

```yaml
public_baseurl: https://example.org/
database:
  name: psycopg2
  args:
    user: synapse
    password: <POSTGRES_PASSWORD aus data/.env>
    dbname: synapse
    host: matrix-postgres
    cp_min: 5
    cp_max: 10
enable_registration: false          # Konten legst du selbst an (siehe unten)
presence:
  enabled: true                     # Standard; die App zeigt damit „online“/„zuletzt online“
federation_domain_whitelist: []      # Federation aus, wenn nur ihr den Server nutzt (optional)
max_upload_size: 100M
app_service_config_files:            # eine Zeile je Bridge, kommt in Schritt 3 dazu
  - /data/appservices/doublepuppet.yaml
ip_range_whitelist:                  # Synapse darf Sygnal im internen Netz erreichen (IP des Containers)
  - 172.16.0.0/12
```

Starten und das erste Konto anlegen:

```bash
docker compose up -d matrix-postgres synapse
docker compose exec synapse register_new_matrix_user -c /data/homeserver.yaml -a http://localhost:8008
```

**Von außen erreichbar machen:** Der Reverse Proxy leitet `https://example.org` mit den Pfaden `/_matrix`,
`/_synapse/client` und `/.well-known/matrix` an `127.0.0.1:8008` weiter. Mehr nicht; die Admin-API
(`/_synapse/admin`) bleibt intern. Prüfen: `https://example.org/_matrix/client/versions` liefert JSON.

## 2. Double Puppeting

Damit das, was du auf dem Handy in WhatsApp & Co. schreibst, in Matrix als von dir erscheint, und die Bridges in
deinem Namen Räumen beitreten:

```bash
cp doublepuppet.example.yaml data/synapse/appservices/doublepuppet.yaml
# Tokens und sender_localpart durch Zufallswerte ersetzen (openssl rand -hex 32), Domain einsetzen
```

Den `as_token` daraus trägst du in jeder Bridge-Config unter `double_puppet.secrets` ein (Schritt 3).

## 3. Bridges einrichten

Für jede Bridge dasselbe Muster. Beispiel WhatsApp:

```bash
# Datenbank und Rolle anlegen (Passwort fragt psql nicht ab; nimm einen Zufallswert)
docker compose exec matrix-postgres psql -U synapse -d postgres \
  -c "CREATE ROLE mautrix_whatsapp LOGIN PASSWORD '<zufall>';" -c "CREATE DATABASE mautrix_whatsapp OWNER mautrix_whatsapp;"

# Image bauen und Beispiel-Config erzeugen (der erste Start schreibt config.yaml und beendet sich)
docker compose build mautrix-whatsapp
docker compose run --rm mautrix-whatsapp
```

Dann `data/whatsapp/config.yaml` bearbeiten. Was der Messenger erwartet:

| Einstellung | Wert | Warum |
|---|---|---|
| `homeserver.address` / `.domain` | `http://synapse:8008` / `example.org` | |
| `appservice.address` | `http://mautrix-whatsapp:29318` (Port wie in der Config) | Synapse erreicht die Bridge im Netz `matrix` |
| `appservice.bot.username` | **`whatsappbot`** | Die App erkennt Bots am Namen `@<netz>bot` |
| `appservice.username_template` | **`whatsapp_{{.}}`** | Die App erkennt das Netz einer Person am Präfix `@<netz>_` |
| `network.displayname_template` | ohne Endung wie „(WA)“ | Die App zeigt das Netz als Logo am Avatar |
| `database.uri` | `postgres://mautrix_whatsapp:<zufall>@matrix-postgres/mautrix_whatsapp?sslmode=disable` | |
| `bridge.permissions` | `example.org: user`, dein Konto `admin` | |
| `double_puppet.secrets` | `example.org: "as_token:<as_token aus Schritt 2>"` | |
| `encryption` | `allow: true`, `default: true` (optional) | Ende-zu-Ende in den Bridge-Räumen |
| `backfill.enabled` | `true` | Verlauf beim Verbinden holen |
| `network.enable_status_broadcast` (nur WhatsApp) | `false` | sonst gibt es einen Raum „WhatsApp Status Broadcast“ |

Namen von Bot und Ghosts je Netz:

| Netz | Bot | Ghosts | Bridge |
|---|---|---|---|
| WhatsApp | `@whatsappbot` | `@whatsapp_…` | `mautrix-whatsapp` (mit Patch) |
| Signal | `@signalbot` | `@signal_…` | `mautrix-signal` |
| Telegram | `@telegrambot` | `@telegram_…` | `mautrix-telegram` (mit Patch, nicht im Beispiel) |
| Discord | `@discordbot` | `@discord_…` | `mautrix-discord` |
| Google Chat | `@googlechatbot` | `@googlechat_…` | `mautrix-googlechat` (mit Fix) |
| Steam | `@steambot` | `@steam_…` | `matrix-steam-bridge` (mit Patch) |
| E-Mail | `@emailbot` | `@email_…` | `matrimail` (mit Patches) |
| TeamSpeak | `@teamspeakbot` | `@teamspeak_<uid hex>` | eigene Bridge `bridges/teamspeak/` (nur Text, SSH-Query) |

Registrierung erzeugen und bei Synapse eintragen:

```bash
docker compose run --rm mautrix-whatsapp      # schreibt nach der Config-Änderung registration.yaml
cp data/whatsapp/registration.yaml data/synapse/appservices/whatsapp.yaml
# in homeserver.yaml unter app_service_config_files: - /data/appservices/whatsapp.yaml
docker compose restart synapse && docker compose up -d mautrix-whatsapp
docker compose logs -f mautrix-whatsapp       # „Bridge started“, keine Fehler
```

Besonderheiten:

- **Telegram** (`mautrix-telegram`): Image aus `bridges/telegram` bauen. `network.contact_avatars: true`,
  sonst fehlen die Profilbilder vieler Kontakte (upstream nimmt nur Bilder, die Telegram für alle freigibt).
- **Steam** (`matrix-steam-bridge`): Beispiel-Config mit `docker run --rm --entrypoint /app/steam -v "$PWD/data/steam/config:/w" ghcr.io/jasonlaguidice/matrix-steam-bridge:1.5.0 -e -c /w/config.yaml`,
  Registrierung mit `-g -c … -r …`. `network.steam_bridge_path` muss der **Ordner** `/app` sein (nicht das
  Programm), `network.presence_topic.enabled: true` (das laufende Spiel wird zum Thema des Chats, die App zeigt
  es als Status). Die Dateien gehören UID 1000.
- **Mail** (`matrimail`): eine Bridge für IMAP/SMTP-Postfächer und Gmail (Gmail braucht einen eigenen
  OAuth-Client „Desktop-App“ in der Google Cloud, Client-ID und Secret unter `network: gmail_oauth:` in der
  Config). Die Dateien gehören UID 65532.
- **Google Chat**: Das gepinnte Upstream-Image gibt es nur für arm64. Auf x86 den Tag im Dockerfile tauschen.
  Login per Cookies; die App holt sie über eine Anmeldung im eingebauten Browser.
- **TeamSpeak** (eigene Bridge, Quelltext in `bridges/teamspeak/`, siehe dessen README): nur Text, über die
  SSH-Query (TS3 ab 3.3, TS6 mit `TSSERVER_QUERY_SSH_ENABLED=1`, Port 10022). Ein Raum je Kanal, je Kanal eine
  Query-Verbindung. Der Query-Login steht unter `network.user`, das Passwort nur in der Datei
  `network.password_file`; `network.matrix_user` bekommt die Verbindung beim Start. Die Dateien gehören UID 1337.
- **Discord** (v0.7.x) nutzt noch das alte Config-Format: Bot, Ghosts und Namen stehen unter `appservice` und `bridge` statt unter `network`.

## 4. Push fürs iPhone und den Mac

Die App schickt Push über ein eigenes Gateway, das Synapse intern aufruft (nie das Gerät):

1. Im Apple-Developer-Account eine App-Kennung mit Push anlegen und je ein APNs-Zertifikat für Produktion und
   Sandbox erzeugen; jeweils Zertifikat und Schlüssel zusammen als `.pem` nach `data/sygnal/`.
2. `cp sygnal.example.yaml sygnal.yaml`, die App-Kennung eintragen, `docker compose up -d sygnal`.
3. Die IP des Sygnal-Containers muss in `ip_range_whitelist` der `homeserver.yaml` liegen (oben: das ganze
   Docker-Netz `172.16.0.0/12`; enger geht mit einer festen IP).

## 5. Die App für deinen Server bauen

In diesem Repo anpassen:

| Wo | Was |
|---|---|
| `lib/config/setting_keys.dart` → `defaultHomeserver` | deine Domain |
| `lib/config/setting_keys.dart` → `pushNotificationsGatewayUrl` | `http://<sygnal-container>:5000/_matrix/push/v1/notify` (so, wie Synapse Sygnal erreicht) |
| `lib/config/app_config.dart` → `pushNotificationsAppId` | deine App-Kennung (wie in `sygnal.yaml`) |
| `ios/` und `macos/` in Xcode | Bundle-ID und Team auf deine ändern |

Bauen mit Flutter (die Versionen stehen in `pubspec.yaml`):

```bash
flutter pub get
flutter run --release            # oder in Xcode/Android Studio bauen und aufs Gerät installieren
```

Danach in der App anmelden und unter **Einstellungen → Netze verbinden** jedes Netz verbinden: Die App schreibt
den Bot an und zeigt QR-Code bzw. Anmeldung. WhatsApp und Signal hängen am Handy: Öffne beide regelmäßig auf
dem Telefon, sonst trennen sie irgendwann das verknüpfte Gerät (die App erinnert alle 9 Tage daran).

## Patches

Wo Bridges etwas nicht können, das die App braucht, bauen die Dockerfiles in `bridges/` ein eigenes Image:
gepinnte Upstream-Version, Patch drauf. Beim Aktualisieren einer Bridge die Version im Dockerfile anheben und
prüfen, ob der Patch noch passt (`git apply --check`).

| Bridge | Patch | Was er tut |
|---|---|---|
| WhatsApp | `messenger-presence.patch` | **Online-Status:** Liest oder tippt man in einem Einzelchat, gilt man 90 s als online und abonniert den Status des Kontakts (WhatsApp meldet ihn nur dann). Die Bridge setzt ihn als Matrix-Presence auf den Ghost: online oder offline mit `last_seen:<Unix-Sekunden>` als Statusnachricht |
| Telegram | `messenger-presence.patch` | **Online-Status:** Die Bridge setzt den Telegram-Status der Kontakte als Matrix-Presence auf den Ghost: online oder offline mit `last_seen:<Unix-Sekunden>` als Statusnachricht (ohne, wenn der Kontakt ihn verbirgt). Liest oder tippt man in einem Einzelchat, gilt man 90 s als online und die Bridge holt den Status des Kontakts. Verbirgt man selbst „zuletzt online“, meldet Telegram ohne Premium von niemandem eine Zeit |
| Steam | `messenger-left-portals.patch` | **Verlassene Chats bleiben verlassen:** upstream tritt man ihnen bei jedem Neustart wieder bei; eine neue Nachricht holt einen weiterhin zurück |
| Mail | `strato.patch`, `login.patch`, `sentfolder.patch`, `body.patch`, `kontakte.patch` | Strato-Server erkennen, Login in einer Zeile, Gesendet-Ordner suchen, HTML-Mails richtig dekodieren, **ein Chat je Kontakt** statt je Mail-Verlauf (Betreff in jeder Nachricht, Antworten werden Mail-Antworten, gelesen/gelöscht wird per IMAP oder bei Gmail-OAuth-Konten per Gmail-API abgeglichen, Anhänge auch bei Gmail-API-Konten), verlassene Räume wie bei Steam; **Chat verlassen legt alle Mails des Chats in den Papierkorb** (setzt `bridge_matrix_leave` fest an) |
| Google Chat | `fix_world_sections.py`, `retry_initial_backfill.py` | Fix für [mautrix/googlechat#119](https://github.com/mautrix/googlechat/issues/119) (keine Räume nach Neustart) und erneuter Versuch, wenn der erste Abruf des Verlaufs scheitert |

## Was die App ohne Server-Patch kann

- Personen-Chats, Kontakte, Zusammenführen, Filter: alles in der App (Kontodaten `com.deltastone.contacts`).
- Telegram: in der App vorbereitet, Bridge `mautrix-telegram` mit Bot `telegrambot` genügt.
- Status: Matrix-Nutzer liefern ihn von selbst, WhatsApp und Telegram mit Patch; Signal, Discord, Google Chat und Mail gar nicht.
