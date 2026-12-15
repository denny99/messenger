# mautrix-signal (Commit c5115117 = v0.2611.0+31) mit Messenger-Patch für mautrix-go (messenger-chat-zurueck.patch, gleich bei WhatsApp):
# einen mit „Chat löschen“ verlassenen Chat holt nur eine neue Nachricht zurück, nicht Tippen oder
# Lesebestätigungen. Quelltext: ~/IdeaProjects/privat/mautrix-go, Branch messenger (auf v0.33.0), hier
# angepasst an die mautrix-go-Version des Commits. Sonst wie das Upstream-Dockerfile; libsignal (Rust) wird
# mitgebaut, das dauert auf dem Pi beim ersten Mal eine Weile. Gepinnt auf
# den Commit statt auf v0.2611.0, weil `latest` schon darüber liegt.

# -- libsignal (Rust) --
FROM rust:1-alpine AS rust-builder
RUN apk add --no-cache git make cmake protoc musl-dev g++ clang-dev protobuf-dev
RUN git clone https://github.com/mautrix/signal /build && cd /build && git checkout c51151175364438a968bf10cc46e8505c0d7172a && \
    git submodule update --init --recursive --depth 1
WORKDIR /build
RUN ./build-rust.sh

# -- mautrix-signal (Go) --
FROM golang:1-alpine3.24 AS go-builder
RUN apk add --no-cache git ca-certificates build-base olm-dev zlib-dev
RUN git clone https://github.com/mautrix/signal /build && git -C /build checkout c51151175364438a968bf10cc46e8505c0d7172a
WORKDIR /build
COPY messenger-chat-zurueck.patch /tmp/
# mautrix-go aus dem Modul-Cache kopieren, patchen und per replace einbinden (Version bleibt die aus go.mod).
RUN go mod download maunium.net/go/mautrix && \
    cp -r "$(go list -m -f '{{.Dir}}' maunium.net/go/mautrix)" /mautrix && chmod -R u+w /mautrix && \
    (cd /mautrix && git apply /tmp/messenger-chat-zurueck.patch) && \
    go mod edit -replace maunium.net/go/mautrix=/mautrix
ENV LIBRARY_PATH=.
COPY --from=rust-builder /build/pkg/libsignalgo/libsignal/target/*/libsignal_ffi.a ./
RUN ./build-go.sh

# -- Laufzeit --
FROM alpine:3.24

ENV UID=1337 \
    GID=1337

RUN apk add --no-cache ffmpeg su-exec ca-certificates bash jq curl yq-go olm

COPY --from=go-builder /build/mautrix-signal /usr/bin/mautrix-signal
COPY --from=go-builder /build/docker-run.sh /docker-run.sh
VOLUME /data

CMD ["/docker-run.sh"]
