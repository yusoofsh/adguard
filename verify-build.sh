#!/bin/sh

# Static release-gate checks for the delegated AdGuard build context.  The
# actual multi-architecture build runs in the repository's GitHub workflow;
# this script deliberately does not require Docker or mutate a host runtime.
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
dockerfile="$root/Dockerfile"

grep -F 'FROM golang:1.28rc1-alpine@sha256:f62017a298229283c5a023ccb5eb77c8d22bfd33641d24e8fcd40f969cdaf981 AS builder' "$dockerfile" >/dev/null
grep -F 'FROM adguard/adguardhome:edge@sha256:823b91e3a3fb88a5fba395df6b1ce9f51dfd32a155ea48e61978b4f4440e2005 AS runtime' "$dockerfile" >/dev/null
grep -F 'e0ed031340ba2f35ea5ec0c0cad7c6706282a603' "$dockerfile" >/dev/null
grep -F 'VERSION=v0.0.0-dev.0+e0ed031' "$dockerfile" >/dev/null
grep -F 'SOURCE_DATE_EPOCH=1797869359' "$dockerfile" >/dev/null
grep -F 'ARG X_CRYPTO_VERSION=v0.62.0' "$dockerfile" >/dev/null
grep -F 'ARG X_TEXT_VERSION=v0.45.0' "$dockerfile" >/dev/null
grep -F 'golang.org/x/crypto ${X_CRYPTO_VERSION}' "$dockerfile" >/dev/null
grep -F 'fnfBGeDTM7ALeYoo88VbAksoKfWscObCOiUvImAbwZo=' "$dockerfile" >/dev/null
grep -F 'qywgRrkk8CUzHAezvsBJWGQjrBXHTAgebh8POubonFg=' "$dockerfile" >/dev/null
grep -F 'golang.org/x/text ${X_TEXT_VERSION}' "$dockerfile" >/dev/null
grep -F 'cld7bVBlRl50y3P0xk8sJHwwJGrV9w1Nl2dBJV9SHvs=' "$dockerfile" >/dev/null
grep -F 'HyjXI45nxFL2/k49Jgo8aVuS9htpab6JRFtRaNntmaU=' "$dockerfile" >/dev/null
grep -F 'd8f4e878d78809259d26df8e3beb37b58d84a96b78dee40d47009ae7cf051e6d' "$dockerfile" >/dev/null
grep -F 'sha256:7e147893b5d516a55e86dddb9e2613c9ff255533f43d88ae870f5fc86e897645' "$dockerfile" >/dev/null
grep -F "libcrypto3>=3.5.10-r0" "$dockerfile" >/dev/null
grep -F "libssl3>=3.5.10-r0" "$dockerfile" >/dev/null
grep -F 'scripts/make/go-build.sh' "$dockerfile" >/dev/null
grep -F "setcap 'cap_net_bind_service=+eip'" "$dockerfile" >/dev/null
grep -F 'COPY --from=builder --chown=nobody:nogroup --chmod=0755' "$dockerfile" >/dev/null
grep -F 'ENTRYPOINT ["/opt/adguardhome/AdGuardHome"]' "$dockerfile" >/dev/null
grep -F 'CMD ["--no-check-update", "-c", "/opt/adguardhome/conf/AdGuardHome.yaml", "-w", "/opt/adguardhome/work"]' "$dockerfile" >/dev/null

grep -F 'COPY patches/ /tmp/patches/' "$dockerfile" >/dev/null
grep -F 'RUN apk add --no-cache patch' "$dockerfile" >/dev/null
grep -F 'patch -p1 -i "$p" || exit 1' "$dockerfile" >/dev/null
test -s "$root/patches/client_v2-tls-expiry-window.patch"

grep -F 'bun install --no-save' "$dockerfile" >/dev/null
grep -F 'bun run build-prod' "$dockerfile" >/dev/null
grep -F 'COPY --from=frontend /src/build/static /opt/adguardhome/build/static' "$dockerfile" >/dev/null

echo 'AdGuard build manifest checks passed.'
