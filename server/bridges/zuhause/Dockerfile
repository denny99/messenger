# Zuhause (eigene Bridge, mautrix bridgev2): Home Assistant und Hermes im Matrix-Messenger.
# Der Quelltext liegt hier im Repo (go.mod, cmd/, pkg/), siehe README.md.
# Verschlüsselung über goolm (reines Go), daher kein libolm. CGO bleibt trotzdem an, weil mxmain
# go-sqlite3 einbindet (die Bridge selbst nutzt Postgres).
FROM golang:1.25-bookworm AS builder
WORKDIR /build
# Sparsam bauen: der Pi läuft nebenher voll weiter (Home Assistant, Hermes, …).
ENV GOMAXPROCS=2 GOFLAGS=-p=2
COPY go.mod go.sum ./
RUN go mod download
COPY cmd ./cmd
COPY pkg ./pkg
RUN CGO_ENABLED=1 go build -tags goolm -trimpath -ldflags "-s -w -X main.Tag=v0.1.0" -o /zuhause ./cmd/zuhause

FROM debian:bookworm-slim
RUN apt-get update -y && apt-get install -y --no-install-recommends ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*
COPY --from=builder /zuhause /usr/bin/zuhause
# Gleiche UID wie die mautrix-Images; /opt/data/matrix/zuhause muss ihr gehören.
USER 1337:1337
WORKDIR /data
ENTRYPOINT ["/usr/bin/zuhause"]
CMD ["-c", "/data/config.yaml", "-r", "/data/registration.yaml"]
