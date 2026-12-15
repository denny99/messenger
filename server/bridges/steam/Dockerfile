# matrix-steam-bridge 1.5.0 mit Messenger-Patch (messenger-left-portals.patch): Chats, die man verlassen
# hat, lädt die Bridge beim Start nicht wieder ein; eine neue Nachricht holt einen zurück. Dazu der Befehl
# `friends` (ganze Freundesliste in einer Antwort, für die Kontakte der Messenger-App) und der
# Online-Status der Freunde als Matrix-Status ihrer Ghosts (online / abwesend / zuletzt online). Quelltext mit
# dem Patch als Commit: ~/IdeaProjects/privat/matrix-steam-bridge, Branch messenger. Gebaut wird nur das
# Go-Programm, der C#-Dienst (steamkit-service) kommt unverändert aus dem Original-Image.
FROM ubuntu:24.04 AS go-builder

COPY --from=golang:1.25 /usr/local/go /usr/local/go
ENV PATH="/usr/local/go/bin:${PATH}" GOTOOLCHAIN=local

RUN apt-get update && \
    apt-get install -y --no-install-recommends gcc g++ libc6-dev libsqlite3-dev libolm-dev git ca-certificates && \
    rm -rf /var/lib/apt/lists/*

RUN git clone --branch v1.5.0 --depth 1 https://github.com/jasonlaguidice/matrix-steam-bridge /src
WORKDIR /src
COPY messenger-left-portals.patch /tmp/
RUN git apply /tmp/messenger-left-portals.patch && \
    MAUTRIX_VERSION=$(grep 'maunium.net/go/mautrix ' go.mod | awk '{print $2}' | head -n1) && \
    go build -ldflags="-s -w -X main.Tag=v1.5.0 -X main.Commit=$(git rev-parse HEAD) -X 'main.BuildTime=$(date -Iseconds)' -X 'maunium.net/go/mautrix.GoModVersion=$MAUTRIX_VERSION'" -o steam ./cmd/steam

FROM ghcr.io/jasonlaguidice/matrix-steam-bridge:1.5.0
COPY --from=go-builder --chown=bridge:bridge --chmod=755 /src/steam /app/steam
