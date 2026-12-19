FROM debian:stable-slim

# Keep each version next to its SHA-256 checksum for update_versions.ps1.
ARG RANCHER_VERSION=2.16.1
ARG RANCHER_SHA256=9f7a8004a34afce78f474014f77cb42fdb6db45543b59c062d430e8c64b6291e
ARG KUBECTL_VERSION=1.38.0
ARG KUBECTL_SHA256=1926169e7cc6b4db41157ea544fb523ef2bf610602d2685839e5628fea9c6cdd

LABEL org.opencontainers.image.source="https://github.com/MardorZ/rancher-cli" \
      org.opencontainers.image.version="${RANCHER_VERSION}" \
      io.k8s.kubectl.version="${KUBECTL_VERSION}"

RUN set -eu; \
    test "$(dpkg --print-architecture)" = amd64; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl jq; \
    rm -rf /var/lib/apt/lists/*; \
    cd "$(mktemp -d)"; \
    curl -fsSL --retry 3 -o rancher.tar.gz \
        "https://github.com/rancher/cli/releases/download/v${RANCHER_VERSION}/rancher-linux-amd64-v${RANCHER_VERSION}.tar.gz"; \
    echo "${RANCHER_SHA256}  rancher.tar.gz" | sha256sum -c -; \
    tar -xzf rancher.tar.gz; \
    install -m 0755 "rancher-v${RANCHER_VERSION}/rancher" /usr/local/bin/rancher; \
    curl -fsSL --retry 3 -o kubectl \
        "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/amd64/kubectl"; \
    echo "${KUBECTL_SHA256}  kubectl" | sha256sum -c -; \
    install -m 0755 kubectl /usr/local/bin/kubectl; \
    rm -rf "rancher-v${RANCHER_VERSION}" rancher.tar.gz kubectl; \
    rancher --version; \
    kubectl version --client
