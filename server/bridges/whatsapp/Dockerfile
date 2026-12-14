# mautrix-whatsapp v0.2611.0 mit Messenger-Patch (Online-Status der Kontakte nach Matrix), siehe
# messenger-presence.patch. Quelltext mit dem Patch als Commit: ~/IdeaProjects/privat/mautrix-whatsapp,
# Branch messenger-presence. Sonst wie das Upstream-Dockerfile.
FROM golang:1-alpine3.24 AS builder

RUN apk add --no-cache git ca-certificates build-base olm-dev
RUN git clone --branch v0.2611.0 --depth 1 https://github.com/mautrix/whatsapp /build
WORKDIR /build
COPY messenger-presence.patch /tmp/
RUN git apply /tmp/messenger-presence.patch && ./build.sh

FROM alpine:3.24

ENV UID=1337 \
    GID=1337

RUN apk add --no-cache ffmpeg su-exec ca-certificates olm bash jq curl yq-go lottieconverter

COPY --from=builder /build/mautrix-whatsapp /usr/bin/mautrix-whatsapp
COPY --from=builder /build/docker-run.sh /docker-run.sh
VOLUME /data

CMD ["/docker-run.sh"]
