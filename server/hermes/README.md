# Hermes – KI-Agent für den Chat „Hermes“

[Hermes Agent](https://github.com/NousResearch/hermes-agent) (Image `nousresearch/hermes-agent`) mit
eingeschalteter API. Die Zuhause-Bridge (`../bridges/zuhause`) schickt jede Nachricht aus dem Chat *Hermes*
an `POST /v1/responses`; jede Person hat dort ihr eigenes Gespräch (`zuhause:<Matrix-ID>`). Ohne Hermes
gehen die Chats *Zuhause* und *Server* trotzdem, *Hermes* antwortet dann nur mit einem Hinweis.

Wer Hermes auch als Sprachassistent in Home Assistant (Assist) will: die Integration
[`denny99/ha-hermes-conversation`](https://github.com/denny99/ha-hermes-conversation), über HACS installierbar
(README dort). Für den Chat *Hermes* ist sie nicht nötig.

Hier liegt nur das Nötigste: keine Persönlichkeit (`SOUL.md`), kein Gedächtnis-Repo, keine Skills. Das
kann man später in `data/hermes/` ergänzen (siehe Doku von Hermes Agent).

## Einrichten

```bash
mkdir -p data/hermes
cp hermes/config.example.yaml data/hermes/config.yaml
cp hermes/env.example data/hermes/.env && chmod 600 data/hermes/.env
# .env ausfüllen: Schlüssel des Modell-Anbieters, API_SERVER_KEY (openssl rand -hex 32)
docker compose up -d hermes
docker compose logs -f hermes
```

Der Dienst steht in `docker-compose.example.yml` (Port 8642 nur im Netz `matrix`, nicht nach außen).
`HERMES_UID`/`HERMES_GID` sind der Besitzer von `data/hermes` (`id -u` / `id -g`).

In der Config der Zuhause-Bridge (`data/zuhause/config.yaml`):

```yaml
network:
    hermes:
        url: http://hermes:8642
        key: <API_SERVER_KEY aus data/hermes/.env>
        timeout_seconds: 180      # Hermes braucht oft 5–30 s
```

Prüfen, ob die API antwortet (fragt den Schlüssel verdeckt ab):

```bash
read -s "K?API_SERVER_KEY: " && docker run --rm --network matrix curlimages/curl -s http://hermes:8642/v1/responses \
  -H "Authorization: Bearer $K" -H 'Content-Type: application/json' \
  -d '{"input":"Sag kurz Hallo","conversation":"test","store":false}'; unset K
```

Kosten: Jede Nachricht im Chat *Hermes* ist ein bezahlter Aufruf beim Modell-Anbieter.
