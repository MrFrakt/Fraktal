# syntax=docker/dockerfile:1
#
# The Fraktal gateway and the Web HMI it serves, for a Linux server (x86-64).
# Build from the repository root:
#
#   docker build -f FraktalCore/HMI/gateway/deploy/docker/Dockerfile -t fraktal-gateway .
#
# Installing it: Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md, section 6.1.

# ---- Build: the same package command as a native Linux build ----------------
FROM debian:trixie-slim AS build

# The Flutter version ci.yml pins, with the SHA-256 Flutter publishes for it.
ARG FLUTTER_VERSION=3.47.5
ARG FLUTTER_SHA256=2132e990f236f8d22e7c6314b29a191a95b10d7cbcfec9b4e2e303d996652cbb

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bzip2 ca-certificates cmake curl g++ git make unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/flutter.tar.xz \
      "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "${FLUTTER_SHA256}  /tmp/flutter.tar.xz" | sha256sum -c - \
 && tar -xJf /tmp/flutter.tar.xz -C /opt --no-same-owner \
 && rm /tmp/flutter.tar.xz \
 && git config --global --add safe.directory /opt/flutter
ENV PATH="/opt/flutter/bin:${PATH}"

WORKDIR /src

# Compiling open62541 takes most of the build. In a layer of its own it is not
# repeated for other changes: build_gateway.dart finds this folder up to date.
COPY FraktalCore/HMI/native/opcua FraktalCore/HMI/native/opcua
RUN cmake -S FraktalCore/HMI/native/opcua \
      -B FraktalCore/HMI/build/gateway-native/linux-x64 -DCMAKE_BUILD_TYPE=Release \
 && cmake --build FraktalCore/HMI/build/gateway-native/linux-x64 --parallel

COPY . .
RUN cd FraktalCore/HMI \
 && flutter pub get --enforce-lockfile \
 && cd gateway \
 && dart pub get --enforce-lockfile \
 && dart run tool/build_gateway.dart

# ---- Runtime ----------------------------------------------------------------
# The Debian tag is not pinned to a digest: rebuilding takes its security fixes.
FROM debian:trixie-slim

LABEL org.opencontainers.image.title="Fraktal gateway and Web HMI" \
      org.opencontainers.image.licenses="AGPL-3.0-only"

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl libstdc++6 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --user-group --home-dir /nonexistent \
      --shell /usr/sbin/nologin fraktal-gateway \
 && install -d -o fraktal-gateway -g fraktal-gateway -m 0700 /var/lib/fraktal-gateway

COPY --from=build /src/FraktalCore/HMI/build/gateway/linux-x64/ /opt/fraktal-gateway/
COPY --from=build /src/LICENSE /src/NOTICE /opt/fraktal-gateway/
COPY --from=build /src/FraktalCore/HMI/native/opcua/third_party/open62541/LICENSE /opt/fraktal-gateway/LICENSE.open62541
COPY --chmod=0755 FraktalCore/HMI/gateway/deploy/docker/entrypoint.sh /opt/fraktal-gateway/

# STATE_DIRECTORY and CREDENTIALS_DIRECTORY are the two folders systemd gives
# the service; here they are the data volume and the mounted secrets.
ENV STATE_DIRECTORY=/var/lib/fraktal-gateway \
    CREDENTIALS_DIRECTORY=/run/secrets
USER fraktal-gateway
WORKDIR /opt/fraktal-gateway
VOLUME /var/lib/fraktal-gateway

# Healthy = the process answers. PLC readiness is /readyz and never a reason to
# replace the container.
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s \
  CMD curl -fsS -o /dev/null "http://127.0.0.1:${FRAKTAL_GATEWAY_PORT:-8080}/livez"

ENTRYPOINT ["/opt/fraktal-gateway/entrypoint.sh"]
