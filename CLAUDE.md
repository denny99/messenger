# Omnigram (Messenger) – Regeln für dieses Repo

Privater Matrix-Messenger, ein FluffyChat-Fork in Flutter. Orientierung (Ordner, Muster, Fallstricke): die Notiz
„messenger Codemap“ im Vault Zuhause (`wissen_lesen`, vault „Zuhause“).

## Texte in der Oberfläche: immer über die Übersetzungen

Die App hat i18n (von FluffyChat): ARB-Dateien in `lib/l10n/`, Klasse `L10n`, Aufruf `L10n.of(context).<key>`.
Jeder Text, den man in der App sieht, kommt darüber, auch in eigenem Code: Titel, Knöpfe, Tooltips, Hinweise,
SnackBars, Dialoge, Menüpunkte, Platzhalter in Eingabefeldern.

- Neuer Text = neuer Key in camelCase, in **beiden** Dateien:
  - `lib/l10n/intl_en.arb` (Vorlage) auf Englisch, dazu ein `@key` mit Beschreibung;
  - `lib/l10n/intl_de.arb` auf Deutsch.
  - Andere Sprachen fallen auf Englisch zurück.
- Variablen als Platzhalter (`"countFiles": "{count} files"` mit `@countFiles.placeholders`), Mengen mit Plural.
  Keine zusammengestückelten Sätze im Code.
- Erst prüfen, ob es den Key schon gibt (`grep -n '"<wort>' lib/l10n/intl_en.arb`), z. B. `send`, `cancel`, `emojis`.
- Kein `BuildContext` zur Hand: den Text beim Aufrufer holen oder den Context durchreichen.
- Nach dem Ändern der ARB-Dateien: `fvm flutter gen-l10n`.
- Fest im Code bleiben nur Texte, die man nicht sieht oder die nicht übersetzt werden dürfen:
  - Log-Meldungen und Kommentare;
  - Bot-Befehle und alles, was an Bridges geht;
  - Muster, die Ausgaben von Bridges erkennen;
  - Ereignis-Inhalte.
- Deutsche Texte fest im Code sind ein Fehler, kein Muster zum Nachmachen. Wer eine Datei mit solchen Texten
  anfasst, zieht sie in die ARB-Dateien um.
- Widget-Tests, die nach deutschen Texten suchen, setzen im Test-`MaterialApp` `locale: const Locale('de')`.

## Farben und Formen: aus dem Theme

Das Farbschema entsteht an einer Stelle: `lib/config/themes.dart` (`buildTheme`, `ColorScheme.fromSeed` mit der
Farbe aus den Einstellungen). Widgets nehmen Farben aus `Theme.of(context).colorScheme` und Radien aus `AppConfig`.

- Keine Hex-Werte (`Color(0xFF…)`) und keine `Colors.red` & Co. in Widgets. Braucht etwas eine eigene Farbe, etwa
  eine Netzfarbe oder die Farbe einer Kachel, kommt sie als Feld in `AppColors` (`lib/config/app_colors.dart`,
  eine `ThemeExtension`, die `buildTheme` registriert), mit Werten für hell und dunkel. Dort gibt es schon
  `success`/`warning` (mit `on…`), die Kacheln im Fenster „Anhängen“, `mediaBackground`/`onMedia` für Bild- und
  Videoansichten und `mapMarker`. Aufruf: `AppColors.of(context)` oder `theme.appColors`.
- Bedeutung vor Farbton: Fehler → `colorScheme.error`, OK/verifiziert → `success`, Warnung → `warning`, grau →
  `onSurfaceVariant`/`outline`, Links → `primary`, Weiß/Schwarz auf farbiger Fläche → das passende `on…`.
- Ausnahmen: Grafiken und ihre Quellen (Sticker, Saison-Szenen), QR-Codes (schwarz auf weiß), Schatten aus
  `Colors.black.withAlpha(…)` und das Syntax-Thema in `lib/utils/code_highlight_theme.dart`. Eine solche Zeile
  bekommt am Ende `// theme-ok: <Grund>` (Schwarz mit Transparenz braucht keinen).
- Der Wächter-Test `test/config/no_hardcoded_colors_test.dart` schlägt bei jeder festen Farbe in `lib/` fehl.
- Dialoge, Popups und Toasts laufen über die gemeinsamen Helfer (`lib/widgets/adaptive_dialogs/`, Toast-Helfer),
  nie über Cupertino-Dialoge.

## Befehle

Immer zuerst `export LANG=en_US.UTF-8`. Flutter läuft über `fvm`:

- Analyse: `fvm flutter analyze --no-pub lib test`. Die `package:fluffychat/`-Imports bleiben sortiert.
- Tests: `fvm flutter test --no-pub test/<ordner>`
- Formatieren: `fvm dart format <dateien>`

## Commits

- Nachrichten auf Deutsch.
- Die zwei `Package.resolved` unter `ios/` nicht mitcommitten.
- Nicht pushen, ohne dass Denny es sagt.
