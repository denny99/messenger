# matrimail (Mail-Bridge, mautrix bridgev2) mit Strato-Erkennung.
# Upstream rät bei eigenen Domains imap.<domain> / smtp.<domain>. Bei Strato (MX smtpin.rzone.de)
# heißen die Server imap.strato.de / smtp.strato.de. strato.patch erkennt das über die MX-Einträge,
# wie upstream schon Google Workspace erkennt. Gebaut wird nur das Binary; Laufzeit-Image bleibt das
# von upstream.
# login.patch: Beim Login in einer Zeile ("!matrimail login email:… password:…") löschte upstream die
# Nachricht mit dem Passwort nicht und wartete nach der Ordnerliste nicht auf die Antwort.
# sentfolder.patch: upstream nimmt als Gesendet-Ordner fest "Sent". Bei Strato heißt er anders, dann
# fehlen die anderswo gesendeten Mails und das Ablegen gesendeter Mails scheitert. Der Patch sucht den
# Ordner über das Attribut \Sent (RFC 6154) und übliche Namen. Er setzt auf den beiden anderen auf.
# body.patch: Upstream parst zuerst den TEXT-Teil ohne Kopfzeilen. Eine einteilige HTML-Mail in
# quoted-printable kam so undekodiert als body an (=3D …). Gibt es die ganze Nachricht, wird TEXT übersprungen.
# kontakte.patch (Arbeitskopie ~/IdeaProjects/privat/matrimail, Branch kontakte): ein Chat je Kontakt bzw.
# Personengruppe statt je Mail-Verlauf (Portal contact:<addr> / group:<hash>), Betreff in jeder Nachricht
# (com.deltastone.email.subject), Matrix-Antwort = Mail-Antwort, sonst neue Mail. Gelesen in Matrix setzt
# \Seen per IMAP, Löschen verschiebt die Mail in den Papierkorb.
# Verlassene Räume: beim Start nicht wieder einladen, eine neue Mail (nicht die eigene) holt einen zurück.
# Chat verlassen (in der App „Chat löschen“) legt alle Mails des Chats in den Papierkorb (auch gesendete);
# dafür setzt der Patch bridge_matrix_leave fest auf an. Gmail-API-Konten: Anhänge, gelesen und
# Papierkorb über die Gmail-API. Eingebettete Fotos (JPEG/HEIC ab 100 KB) kommen zusätzlich als Bild.
# Entwürfe: das Event com.deltastone.mail.draft {body, reply_to?} der App legt je Chat einen Entwurf im
# Postfach ab (IMAP \Draft im Entwurfsordner, Gmail drafts.*); leerer Text oder Senden löscht ihn.
# Sammeladressen (noreply, notifications …): Ghost und Raum je echtem Absender (adresse#name), Antworten
# gehen an Reply-To. Mail-Gruppen über die Provisioning-API (create_group). mautrix v0.26.1.
FROM golang:1.25-bookworm AS builder
RUN apt-get update -y && apt-get install -y --no-install-recommends libolm-dev && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch v1.9.3 https://github.com/Leicas/matrimail /build \
    && test "$(git -C /build rev-parse --short=12 HEAD)" = "6f22bb711506"
WORKDIR /build
# Sparsam bauen: der Pi läuft nebenher voll weiter (Home Assistant, Ollama, …).
ENV GOMAXPROCS=2 GOFLAGS=-p=2
COPY strato.patch login.patch sentfolder.patch body.patch kontakte.patch /tmp/
RUN git apply /tmp/strato.patch /tmp/login.patch \
    && git apply /tmp/sentfolder.patch /tmp/body.patch \
    && git apply /tmp/kontakte.patch \
    && CGO_ENABLED=1 go build -ldflags "-X main.Tag=v1.9.3-kontakte -X main.Commit=6f22bb711506" -o matrimail ./cmd/matrimail

FROM ghcr.io/leicas/matrimail:1.9.3
COPY --from=builder /build/matrimail /usr/bin/matrimail
