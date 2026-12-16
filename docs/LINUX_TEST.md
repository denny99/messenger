# Omnigram unter Linux testen

Omnigram ist bisher nur auf iPhone, Mac und Android gelaufen. Der Linux-Teil kommt von FluffyChat, mit unseren
Erweiterungen hat ihn noch niemand gebaut oder gestartet. Diese Datei sagt, wie du baust, was du prüfst und was
wir danach wissen müssen. Du kannst sie auch Claude Code geben: Die Schritte sind so geschrieben, dass es sie
abarbeiten kann; Regeln für den Code stehen in [`CLAUDE.md`](../CLAUDE.md).

> [!IMPORTANT]
> Dieses Repo ist öffentlich. In Berichte, Logs und Screenshots gehören keine Namen, Nummern, Chat-Inhalte,
> Serveradressen, Passwörter oder Token. Nimm zum Testen am besten ein eigenes Testkonto.

## 1. Bauen

Pakete (Ubuntu oder Debian; bei anderen Distributionen dieselben unter deren Namen):

```bash
sudo apt-get update && sudo apt-get install -y git wget curl unzip xz-utils clang cmake ninja-build pkg-config libgtk-3-dev libblkid-dev liblzma-dev libjsoncpp-dev cmake-data libsecret-1-dev libsecret-1-0 librhash1 libssl-dev libwebkit2gtk-4.1-dev libpulse-dev libmpv-dev gnome-keyring
```

Arch, CachyOS und Manjaro (Rust kommt hier über das Paket `rustup`, danach einmal `rustup default stable`):

```bash
sudo pacman -S --needed git clang cmake ninja pkgconf gtk3 libsecret jsoncpp webkit2gtk-4.1 libpulse mpv ffmpeg libayatana-appindicator rustup
```

Unter KDE reicht statt `gnome-keyring` die KDE-Brieftasche (KWallet); wichtig ist nur, dass ein Schlüsselbund läuft.

Rust über **rustup** (nicht das Paket `rust`/`rustc` aus den Paketquellen, der Build der Verschlüsselung ruft `rustup`
auf; unter Arch ist das Paket `rustup` oben schon dabei):

```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y && . "$HOME/.cargo/env"
```

Flutter in genau der Version aus `.fvmrc` (zurzeit 3.50.3):

```bash
git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git ~/flutter-omnigram
```

```bash
export PATH="$HOME/flutter-omnigram/bin:$PATH" && flutter doctor
```

Bei „Linux toolchain“ muss ein Haken stehen; Android und Chrome sind egal. Dann:

```bash
git clone https://github.com/denny99/omnigram.git && cd omnigram
```

```bash
flutter pub get && flutter build linux --release
```

Starten (auf ARM `arm64` statt `x64`), mit Log in eine Datei:

```bash
./build/linux/x64/release/bundle/messenger 2>&1 | tee ~/omnigram-linux.log
```

Für kurze Runden beim Ändern: `flutter run -d linux`.

Als AppImage mit Eintrag im Startmenü (und als Ziel für `matrix:`-Links):

```bash
scripts/build-appimage.sh --install
```

Das Skript braucht `appimagetool`: vom System oder als `build/tools/appimagetool-x86_64.AppImage` (von
[github.com/AppImage/appimagetool](https://github.com/AppImage/appimagetool/releases/tag/continuous)); unter Arch kann
das AUR-Paket `appimagetool-bin` über `squashfuse` mit anderen Paketen in Konflikt geraten. Das AppImage nimmt GTK,
WebKitGTK, libmpv und libsecret vom System, also gehören die Pakete oben auch auf den Rechner, auf dem es läuft.

Bricht der Build ab: ab der ersten Zeile mit `error:` mitschicken, dazu `flutter doctor -v`.

## 2. Was unter Linux anders ist als am Mac

Seit Branch `feat/linux` gibt es unter Linux fast alles, was der Mac kann, manches auf eigene Art. Bitte schreib auf, ob
es so geht wie hier beschrieben; ein Absturz oder eine rote Fehlerseite ist immer ein Fund.

| Bereich | Unter Linux |
|---|---|
| Fenster schließen | Die App läuft weiter (Symbol im Systemabschnitt der Kontrollleiste), Mitteilungen kommen weiter. Beenden über das Menü am Symbol. Ohne Systemabschnitt beendet Schließen die App wie bisher |
| Menü am Symbol | Rechtsklick aufs Tray-Symbol: Fenster öffnen, alles als gelesen markieren, die ungelesenen Chats, Beenden (wie das Dock-Menü am Mac) |
| Zahl am Symbol | Zahl der ungelesenen Chats am Eintrag in der Kontrollleiste (KDE; braucht die Desktop-Datei aus `--install`) |
| Zweiter Start | Öffnet das laufende Fenster, startet keine zweite App |
| `matrix:`-Links | Öffnen den Chat in Omnigram (nach `--install`) |
| Teilen aus anderen Programmen | In Dolphin: Rechtsklick → Teilen → „Mit Omnigram teilen“ (nach `--install`) |
| „E-Mail ansehen“, Discord, Google Chat, Gmail | In einem eigenen Fenster (WebKitGTK), die App zeigt dazu einen Hinweis. Google könnte das Fenster ablehnen („Browser nicht sicher“); dann bei Gmail „Im Browser öffnen“ |
| Videos | Spielen in der App (über libmpv) |
| Sprachnachricht aufnehmen | Geht, wenn `parecord` und `ffmpeg` da sind, sonst fehlt der Knopf |
| App-Sperre mit PIN | Geht, ohne Fingerabdruck |
| „Im Ordner zeigen“ | Nach dem Speichern einer Datei, öffnet den Dateimanager |
| Saison-Symbol | Am Tray-Symbol; am Fenster nur unter X11 (unter Wayland nimmt KDE das Symbol der Desktop-Datei) |
| Adressbuch, Geburtstage, Partyhut | Gibt es unter Linux nicht, die Kontakte-Seite zeigt nur Leute aus den Chats |
| Anrufen und SMS | Knöpfe fehlen |

## 3. Was du prüfen sollst

Trag je Zeile ein: **ok**, **kaputt** (mit einem Satz, was passiert) oder **nicht geprüft**. Die ersten beiden Blöcke
sind die wichtigsten.

**Start und Konto**

| # | Schritt | Ergebnis |
|---|---|---|
| 1 | App startet, Fenster heißt „Omnigram“, Schrift und Emojis sind da | |
| 2 | Mit Passwort anmelden (Adresse des Matrix-Servers, Name, Passwort) | |
| 3 | Falls der Server es anbietet: Anmelden über den Browser, die App übernimmt danach von selbst | |
| 4 | App beenden und neu starten: noch angemeldet, kein Hinweis auf einen fehlenden Schlüssel | |
| 5 | Rechner neu starten, App öffnen: dasselbe | |
| 6 | Dieses Gerät von einem anderen aus bestätigen (Emojis vergleichen), alte verschlüsselte Nachrichten sind lesbar | |

**Chats**

| # | Schritt | Ergebnis |
|---|---|---|
| 7 | Nachricht senden und empfangen, auch in einem verschlüsselten Chat | |
| 8 | Antworten, bearbeiten, löschen, reagieren, weiterleiten (rechte Maustaste auf die Nachricht) | |
| 9 | Bild und Datei senden: über ⊕, per Ziehen ins Fenster, Bild aus der Zwischenablage mit Strg+V | |
| 10 | Empfangenes Bild groß öffnen, mit Esc schließen, speichern | |
| 11 | Sticker senden: Er ist sofort zu sehen, ohne den Chat neu zu öffnen | |
| 12 | Emoji-, Sticker- und GIF-Fenster öffnen, suchen, mit Pfeiltasten wählen (GIFs brauchen einen Giphy-Schlüssel) | |
| 13 | Sprachnachricht abspielen | |
| 14 | Video antippen: Es spielt in der App | |
| 15 | Personen-Chat: Netz über die Kanalwahl wechseln, Nachricht kommt im richtigen Netz an | |
| 16 | Später senden und „Nach dem Lesen löschen“ über den Pfeil am Senden-Knopf | |

**Mitteilungen und Fenster**

| # | Schritt | Ergebnis |
|---|---|---|
| 17 | Mitteilung kommt, wenn das Fenster im Hintergrund ist, mit Absender und Text | |
| 18 | Klick auf die Mitteilung öffnet den richtigen Chat | |
| 19 | Fenster schließen: Die App läuft weiter, eine neue Nachricht bringt eine Mitteilung, der Klick darauf holt das Fenster zurück; Menü am Tray-Symbol wie in Abschnitt 2 | |
| 20 | Fenster verkleinern und vergrößern, nichts überlappt; ganz schmal wechselt es zur Handy-Ansicht | |
| 21 | Hell und dunkel, Skalierung 100 % und 200 % | |
| 22 | Tastenkürzel mit Strg statt Cmd; die Übersicht und die Menüs zeigen die richtigen Tasten | |

**Netze und Extras**

| # | Schritt | Ergebnis |
|---|---|---|
| 23 | *Einstellungen → Netze verbinden* öffnet, der Stand der Bridges stimmt | |
| 24 | Ein Netz per QR-Code verbinden (WhatsApp oder Signal), der Code ist lesbar | |
| 25 | Mail-Chat: Karte lesen, antworten, „E-Mail ansehen“ (siehe Abschnitt 2) | |
| 26 | Saison-Hintergrund einschalten (*Einstellungen → Ändere Deinen Style*): läuft flüssig? | |
| 27 | MCP-Server für Claude einschalten: startet, `list_chats` antwortet | |
| 28 | Alles aus Abschnitt 2 einmal anklicken | |

Nach einer halben Stunde Benutzung bitte noch: Speicher und CPU im Leerlauf (`top`, Prozess `messenger`).

Die automatischen Tests kannst du auch laufen lassen. Manche vergleichen Bilder oder laden Bibliotheken und können
unter Linux aus harmlosen Gründen scheitern; uns reicht die Liste der Fehlschläge:

```bash
flutter test 2>&1 | tail -60
```

## 4. Bericht

Als [Issue](https://github.com/denny99/omnigram/issues/new) mit dem Titel „Linux-Test“, darin:

- Distribution und Version, Desktop (GNOME, KDE …), Wayland oder X11 (`echo $XDG_SESSION_TYPE`), Grafikkarte, x64 oder
  ARM;
- der getestete Stand: `git rev-parse --short HEAD`;
- die ausgefüllten Tabellen aus Abschnitt 3 und die Beobachtungen zu Abschnitt 2;
- je Fund: was du getan hast, was passiert ist, die passenden Zeilen aus dem Log (**vorher auf private Daten
  durchsehen**), ein Screenshot ohne echte Chats.

Behebst du etwas gleich selbst: eigener Branch `fix/linux-<thema>`, ein Fund je Commit, dann ein Pull Request. Vorher
`flutter analyze lib test` und die Tests zum geänderten Bereich.
