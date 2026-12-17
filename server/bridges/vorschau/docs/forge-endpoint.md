# Forge-Endpoint für Link-Karten

**Stand 17.12.2026: gemergt** mit [deltastone/ds-forge#81](https://github.com/deltastone/ds-forge/pull/81),
released am 17.12.2026 (develop → main). Anders als unten vorgeschlagen: ohne eigenes Token und eigenen Guard. Der Endpoint ist eine
normale angemeldete Route; der globale Auth-Guard nimmt jede deltastone-Anmeldung an:

- `POST https://forge.deltastone.com/api/integrations/link-preview`, `Authorization: Bearer <Token>`,
  Body `{"url": "..."}` → `{"cardsV2": [{cardId, card}]}` oder `{}`; ohne gültige Anmeldung 401.
- In Forge ist nichts einzustellen.
- **Anmeldung des Dienstes, bevorzugt OAuth:** `forge.oauth.issuer` = `https://user.deltastone.com`, einmal
  `-forge-login`. Das User Management (OAuth 2.1, DCR, PKCE S256) gibt einen normalen Session-JWT (1 h, `AUTH_DURATION`)
  und ein Refresh-Token aus, das nur einmal gilt und gleitend 30 Tage läuft; der Client 180 Tage. Der Dienst erneuert
  selbst, speichert jedes neue Refresh-Token sofort (`/data/forge-oauth.json`) und erneuert täglich, damit nichts
  ausläuft. Scope `Forge:read`: nur lesen, nur Forge. Ist der Dienst länger als 30 Tage aus, einmal neu anmelden.
- **Oder** ein festes deltastone-API-Token in `forge.preview_token`.
- Offen: ob der Service die Rechte des angemeldeten Nutzers anwendet. Wenn nicht, sieht jede gültige Anmeldung die
  Karte jedes Tickets, dessen ID sie kennt.

Der ursprüngliche Vorschlag folgt zur Einordnung.


## Warum

Der Vorschau-Dienst soll für Forge-Links dieselbe Karte zeigen wie Google Chat. Heute geht das nicht sauber:

- Forge hat keinen eigenen API-Schlüssel, kein persönliches Zugriffstoken und kein Dienstkonto. Die REST-API
  (`/api/v1/...`) nimmt nur ein JWT der zentralen deltastone-Anmeldung (`JwtAuthGuard`, `AclAuthGuard`,
  `RoleAuthGuard` aus `@deltastone/nest-common`).
- Der einzige Weg ohne Browser ist ein eigener deltastone-Nutzer mit Basic-Login (`POST /api/v1/auth/login`,
  `{"skipCsrf": true}` → `jwtToken`). Das kann der Vorschau-Dienst (Weg 2 in der Config), aber er braucht dafür
  ein Passwort auf dem Server und kann nur Tickets: Wiki-Links (`/wiki-pages/:project/:slug`) brauchen eine Suche,
  Release-Dateien eigene Regeln (geteilt/nicht geteilt), und die Karte muss der Dienst nachbauen.
- `POST /api/integrations/google-chat/preview` liefert die fertige Karte, lässt aber nur Googles signiertes Token zu.

## Was zu bauen wäre

Ein zweiter Controller neben `GoogleChatPreviewController`, gleiche Logik, anderer Guard:

1. **Config:** `linkPreview.apiToken`, Umgebung `FORGE_LINK_PREVIEW_TOKEN`, `sensitive: true` (Muster:
   `googleChat.audience` in `config.definition.ts`), Getter in `config.service.ts`.
2. **Guard** `LinkPreviewTokenGuard implements CanActivate`: `Authorization: Bearer <token>` lesen (wie
   `bearerToken()` in `google-chat-auth.guard.ts`), leeren Config-Wert immer ablehnen, Vergleich mit
   `crypto.timingSafeEqual`.
3. **Service:** aus `GoogleChatPreviewService.buildLinkPreview(event)` eine öffentliche Methode
   `previewForUrl(url): Promise<Record<string, unknown> | undefined>` herauslösen, die die nackte Karte liefert;
   `buildLinkPreview` packt sie wie bisher in die Add-on-Hülle.
4. **Controller** im `GoogleChatModule` (oder `GoogleChatPreviewService` exportieren):

   ```ts
   @Controller('integrations/link-preview')
   @ApiTags('integrations')
   export class LinkPreviewController {
     @Post()
     @Public()
     @UseGuards(LinkPreviewTokenGuard)
     async preview(@Body() body: { url: string }) {
       const card = await this.previewService.previewForUrl(body.url);
       return card ? { cardsV2: [card] } : {};
     }
   }
   ```

Antwort: `{"cardsV2": [{cardId, card}]}` oder `{}` für „keine Vorschau“. Genau das liest der Vorschau-Dienst
(Weg 1: `forge.preview_url` = `https://forge.deltastone.com/api/integrations/link-preview`, `forge.preview_token`).

## Sicherheit

- Nur lesen: der Endpoint fragt über `ServiceFactory` ab und schreibt nichts.
- Das Token gibt jedem, der es hat, Titel, Status und Zuständige aller Tickets, Wiki-Seiten und Release-Dateien, deren
  ID er kennt. Darum lang und zufällig, nur in der Server-Config des Dienstes, rotierbar über die Umgebung.
- Optional: Antwort auf erlaubte Projekte begrenzen (zweite Config-Liste) oder ein Token je Aufrufer.
