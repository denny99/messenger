# Vorschau-Dienst (eigener Matrix-Appservice): Karten für Forge- und GitHub-Links, siehe README.md.
# Verschlüsselung über goolm (reines Go), daher kein libolm. CGO bleibt an für SQLite (Sync-Stand,
# Raumzustand und Schlüssel liegen in /data/vorschau.db).
FROM golang:1.25-bookworm AS builder
WORKDIR /build
# Sparsam bauen: der Pi läuft nebenher voll weiter.
ENV GOMAXPROCS=2 GOFLAGS=-p=2
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY pkg ./pkg
RUN CGO_ENABLED=1 go build -tags goolm -trimpath -ldflags "-s -w -X main.Tag=v0.1.0" -o /vorschau ./cmd/vorschau

FROM debian:bookworm-slim
RUN apt-get update -y && apt-get install -y --no-install-recommends ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /vorschau /usr/bin/vorschau
# Gleiche UID wie die anderen eigenen Bridges; das Daten-Verzeichnis muss ihr gehören.
USER 1337:1337
WORKDIR /data
ENTRYPOINT ["/usr/bin/vorschau"]
CMD ["-c", "/data/config.yaml"]
