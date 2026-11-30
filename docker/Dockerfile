# OpenDock – Headless-Container für automatische iPhone-Backups im WLAN.
# Bauen aus dem Projektordner:  docker build -f docker/Dockerfile -t opendock .

# ── Stufe 1: OpenDock ohne Oberfläche und netmuxd bauen ──
FROM rust:1-bookworm AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
        pkg-config libssl-dev libavahi-compat-libdnssd-dev libavahi-client-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY build.rs ./
COPY src ./src
COPY docker ./docker
COPY packaging ./packaging
RUN OPENDOCK_SKIP_UI=1 cargo build --release
# netmuxd findet iPhones im WLAN und stellt sie den libimobiledevice-Werkzeugen bereit.
ARG NETMUXD_GIT=https://github.com/jkcoxson/netmuxd
RUN cargo install --git "$NETMUXD_GIT" --root /out

# ── Stufe 2: schlankes Laufzeit-Abbild ──
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
        libimobiledevice-utils ideviceinstaller usbmuxd libavahi-compat-libdnssd1 \
        ca-certificates tini tzdata \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/target/release/opendock /usr/local/bin/opendock
COPY --from=build /out/bin/netmuxd /usr/local/bin/netmuxd
COPY docker/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh && mkdir -p /config /backups /export /var/lib/lockdown
ENV OPENDOCK_CONFIG=/config \
    OPENDOCK_BACKUPS=/backups \
    USBMUXD_SOCKET_ADDRESS=127.0.0.1:27015
VOLUME ["/config", "/backups", "/var/lib/lockdown"]
ENTRYPOINT ["tini", "--", "/entrypoint.sh"]
CMD ["daemon"]
