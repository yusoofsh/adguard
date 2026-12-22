# syntax=docker/dockerfile:1
# Build the current upstream master source, including its frontend, with the
# patched Go toolchain, then retain the official runtime hardening.

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS source

ADD https://github.com/AdguardTeam/AdGuardHome/archive/e0ed031340ba2f35ea5ec0c0cad7c6706282a603.tar.gz /tmp/adguardhome-source.tar.gz
# Local source patches; a hunk that no longer applies fails the build.  Alpine's
# busybox has no patch applet, so this throwaway stage installs GNU patch.
COPY patches/ /tmp/patches/
RUN apk add --no-cache patch \
	&& echo 'd8f4e878d78809259d26df8e3beb37b58d84a96b78dee40d47009ae7cf051e6d  /tmp/adguardhome-source.tar.gz' | sha256sum -c - \
	&& mkdir -p /src \
	&& tar -xzf /tmp/adguardhome-source.tar.gz --strip-components=1 -C /src \
	&& cd /src \
	&& for p in /tmp/patches/*.patch; do patch -p1 -i "$p" || exit 1; done

FROM oven/bun:1-alpine@sha256:7e147893b5d516a55e86dddb9e2613c9ff255533f43d88ae870f5fc86e897645 AS frontend

COPY --from=source /src/client_v2 /src/client_v2
COPY --from=source /src/.twosky.json /src/.twosky.json
WORKDIR /src/client_v2
RUN test "$(sha256sum package-lock.json | awk '{print $1}')" = \
	275327b1410fa2aa30d05ed2633121006d49ac42e3c39638384576dbd7d30b76 \
	&& bun install --no-save \
	&& bun run build-prod

FROM golang:1.28rc1-alpine@sha256:f62017a298229283c5a023ccb5eb77c8d22bfd33641d24e8fcd40f969cdaf981 AS builder

ARG TARGETOS
ARG TARGETARCH
ARG TARGETVARIANT
ARG X_CRYPTO_VERSION=v0.62.0
ARG X_TEXT_VERSION=v0.45.0

WORKDIR /src
COPY --from=source /src /src
COPY --from=frontend /src/build/static /src/build/static

ENV GOMAXPROCS=2 GOMEMLIMIT=2400MiB GOFLAGS=-p=2

RUN set -eux; \
	cd /src; \
	go mod edit -require="golang.org/x/crypto@${X_CRYPTO_VERSION}"; \
	go mod edit -require="golang.org/x/text@${X_TEXT_VERSION}"; \
	go mod download all; \
	grep -F "golang.org/x/crypto ${X_CRYPTO_VERSION} h1:fnfBGeDTM7ALeYoo88VbAksoKfWscObCOiUvImAbwZo=" go.sum; \
	grep -F "golang.org/x/crypto ${X_CRYPTO_VERSION}/go.mod h1:qywgRrkk8CUzHAezvsBJWGQjrBXHTAgebh8POubonFg=" go.sum; \
	grep -F "golang.org/x/text ${X_TEXT_VERSION} h1:cld7bVBlRl50y3P0xk8sJHwwJGrV9w1Nl2dBJV9SHvs=" go.sum; \
	grep -F "golang.org/x/text ${X_TEXT_VERSION}/go.mod h1:HyjXI45nxFL2/k49Jgo8aVuS9htpab6JRFtRaNntmaU=" go.sum; \
	targetos="${TARGETOS:-linux}"; \
	targetarch="${TARGETARCH:-amd64}"; \
	targetvariant="${TARGETVARIANT:-}"; \
	goarm=''; \
	if [ "$targetarch" = arm ]; then \
		case "$targetvariant" in \
		v6) goarm=6 ;; \
		v7) goarm=7 ;; \
		*) echo "unsupported ARM variant: $targetvariant" >&2; exit 1 ;; \
		esac; \
	fi; \
	GOOS="$targetos" \
	GOARCH="$targetarch" \
	GOARM="$goarm" \
	CGO_ENABLED=0 \
	CHANNEL=beta \
	VERSION=v0.0.0-dev.0+e0ed031 \
	REVISION=e0ed031340ba2f35ea5ec0c0cad7c6706282a603 \
	SOURCE_DATE_EPOCH=1797869359 \
	OUT=/out/AdGuardHome \
		sh ./scripts/make/go-build.sh; \
	go version -m /out/AdGuardHome | grep -F 'go1.28rc1'; \
	go version -m /out/AdGuardHome | awk -v expected="${X_CRYPTO_VERSION}" '$1 == "dep" && $2 == "golang.org/x/crypto" && $3 == expected { found = 1 } END { exit !found }'

# Keep all official runtime metadata, ports, entrypoint, and administrative
# capabilities.  Replace the executable and frontend with the matching master
# source build, plus fixed OpenSSL packages.
FROM adguard/adguardhome:edge@sha256:823b91e3a3fb88a5fba395df6b1ce9f51dfd32a155ea48e61978b4f4440e2005 AS runtime

ARG SOURCE_COMMIT=e0ed031340ba2f35ea5ec0c0cad7c6706282a603
ARG SOURCE_DATE_EPOCH=1797869359
ARG VERSION=v0.0.0-dev.0+e0ed031

LABEL org.opencontainers.image.created="2026-12-21T00:00:00Z" \
	org.opencontainers.image.revision="${SOURCE_COMMIT}" \
	io.yusoofsh.upstream.revision="${SOURCE_COMMIT}" \
	org.opencontainers.image.version="${VERSION}" \
	org.opencontainers.image.source="https://github.com/yusoofsh/adguard"

# Retain the patched OpenSSL minimum while accepting newer compatible packages
# supplied by the pinned upstream runtime's package repositories.
RUN apk add --no-cache \
	'libcrypto3>=3.5.10-r0' \
	'libssl3>=3.5.10-r0'

COPY --from=builder --chown=nobody:nogroup --chmod=0755 /out/AdGuardHome /opt/adguardhome/AdGuardHome
COPY --from=frontend /src/build/static /opt/adguardhome/build/static

# The official image grants this capability so DNS can bind to privileged
# ports without changing the container's administrative/root behavior.
RUN setcap 'cap_net_bind_service=+eip' /opt/adguardhome/AdGuardHome

WORKDIR /opt/adguardhome/work
ENTRYPOINT ["/opt/adguardhome/AdGuardHome"]
CMD ["--no-check-update", "-c", "/opt/adguardhome/conf/AdGuardHome.yaml", "-w", "/opt/adguardhome/work"]
