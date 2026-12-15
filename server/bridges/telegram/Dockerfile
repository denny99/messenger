# mautrix-telegram (Go-Bridge, Commit a40bbcc1 = v0.2611.0+123) mit Messenger-Patch (Online-Status der
# Kontakte nach Matrix), siehe messenger-presence.patch. Sonst wie das Upstream-Dockerfile. Gepinnt auf
# den Commit statt auf v0.2611.0, weil `latest` schon darüber liegt und die Bridge-Datenbank nicht
# zurückgestuft werden kann.
FROM golang:1-alpine3.24 AS builder

RUN apk add --no-cache git ca-certificates build-base olm-dev
RUN git init -q /build && cd /build \
    && git fetch -q --depth 1 https://github.com/mautrix/telegram a40bbcc1057e46d287d291e1bb13cf217bb9d080 \
    && git checkout -q FETCH_HEAD
WORKDIR /build
COPY messenger-presence.patch /tmp/
RUN git apply /tmp/messenger-presence.patch && ./build.sh

FROM alpine:3.24

ENV UID=1337 \
    GID=1337

RUN apk add --no-cache ffmpeg su-exec ca-certificates olm bash jq curl yq-go lottieconverter

COPY --from=builder /build/mautrix-telegram /usr/bin/mautrix-telegram
COPY --from=builder /build/docker-run.sh /docker-run.sh
VOLUME /data

CMD ["/docker-run.sh"]
