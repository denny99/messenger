# mautrix-whatsapp (Commit d99c7933 = v0.2611.0+66) mit Messenger-Patch (Online-Status der Kontakte nach Matrix, auch beim bloßen Öffnen eines Chats in der App), siehe
# messenger-presence.patch. Quelltext mit dem Patch als Commit: ~/IdeaProjects/privat/mautrix-whatsapp,
# Branch messenger-presence. Dazu der Messenger-Patch für mautrix-go (messenger-chat-zurueck.patch, gleich bei
# Signal): einen mit „Chat löschen“ verlassenen Chat holt nur eine neue Nachricht zurück, nicht Tippen oder
# Lesebestätigungen. Quelltext: ~/IdeaProjects/privat/mautrix-go, Branch messenger (auf v0.33.0), hier
# angepasst an die mautrix-go-Version des Commits. Sonst wie das Upstream-Dockerfile. Gepinnt auf
# den Commit statt auf v0.2611.0, weil `latest` schon darüber liegt.
FROM golang:1-alpine3.24 AS builder

RUN apk add --no-cache git ca-certificates build-base olm-dev
RUN git clone https://github.com/mautrix/whatsapp /build && git -C /build checkout d99c7933011ffa7e804b41d0f0fae8a97e2df1bc
WORKDIR /build
COPY messenger-presence.patch /tmp/
COPY messenger-chat-zurueck.patch /tmp/
# mautrix-go aus dem Modul-Cache kopieren, patchen und per replace einbinden (Version bleibt die aus go.mod).
RUN git apply /tmp/messenger-presence.patch && \
    go mod download maunium.net/go/mautrix && \
    cp -r "$(go list -m -f '{{.Dir}}' maunium.net/go/mautrix)" /mautrix && chmod -R u+w /mautrix && \
    (cd /mautrix && git apply /tmp/messenger-chat-zurueck.patch) && \
    go mod edit -replace maunium.net/go/mautrix=/mautrix && \
    ./build.sh

FROM alpine:3.24

ENV UID=1337 \
    GID=1337

RUN apk add --no-cache ffmpeg su-exec ca-certificates olm bash jq curl yq-go lottieconverter

COPY --from=builder /build/mautrix-whatsapp /usr/bin/mautrix-whatsapp
COPY --from=builder /build/docker-run.sh /docker-run.sh
VOLUME /data

CMD ["/docker-run.sh"]
