FROM debian:stable-slim

# Keep each version next to its SHA-256 checksum for update_versions.ps1.
ARG RANCHER_VERSION=2.16.1
ARG RANCHER_SHA256=9f7a8004a34afce78f474014f77cb42fdb6db45543b59c062d430e8c64b6291e
ARG KUBECTL_VERSION=1.38.0
ARG KUBECTL_SHA256=1926169e7cc6b4db41157ea544fb523ef2bf610602d2685839e5628fea9c6cdd

LABEL org.opencontainers.image.title="Rancher CLI and kubectl" \
      org.opencontainers.image.description="Deploy to Rancher-managed Kubernetes clusters from CI with Rancher CLI, kubectl, curl and jq." \
      org.opencontainers.image.source="https://github.com/MardorZ/rancher-cli" \
      org.opencontainers.image.documentation="https://github.com/MardorZ/rancher-cli#how-to-use-the-image" \
      org.opencontainers.image.version="${RANCHER_VERSION}" \
      io.k8s.kubectl.version="${KUBECTL_VERSION}"

RUN set -eu; \
    test "$(dpkg --print-architecture)" = amd64; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl jq; \
    rm -rf /var/lib/apt/lists/*; \
    tmp="$(mktemp -d)"; \
    cd "$tmp"; \
    curl -fsSL --retry 3 -o rancher.tar.gz \
        "https://github.com/rancher/cli/releases/download/v${RANCHER_VERSION}/rancher-linux-amd64-v${RANCHER_VERSION}.tar.gz"; \
    echo "${RANCHER_SHA256}  rancher.tar.gz" | sha256sum -c -; \
    tar -xzf rancher.tar.gz; \
    install -m 0755 "rancher-v${RANCHER_VERSION}/rancher" /usr/local/bin/rancher; \
    curl -fsSL --retry 3 -o kubectl \
        "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/amd64/kubectl"; \
    echo "${KUBECTL_SHA256}  kubectl" | sha256sum -c -; \
    install -m 0755 kubectl /usr/local/bin/kubectl; \
    cd /; \
    rm -rf "$tmp"; \
    rancher --version; \
    kubectl version --client
