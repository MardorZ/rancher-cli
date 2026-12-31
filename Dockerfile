FROM debian:stable-slim

LABEL org.opencontainers.image.title="Rancher CLI and kubectl" \
      org.opencontainers.image.description="Deploy to Rancher-managed Kubernetes clusters from CI with Rancher CLI, kubectl, curl and jq." \
      org.opencontainers.image.source="https://github.com/MardorZ/rancher-cli" \
      org.opencontainers.image.documentation="https://github.com/MardorZ/rancher-cli#how-to-use-the-image"

RUN apt-get -o Acquire::Retries=3 update --error-on=any \
    && apt-get -o Acquire::Retries=3 install -y --no-install-recommends ca-certificates curl jq \
    && rm -rf /var/lib/apt/lists/*

# All three images share the OS and Rancher layers. Never accept a binary
# without the corresponding digest for the target architecture.
COPY versions.json /usr/local/share/versions.json
RUN set -eu; \
    pins=/usr/local/share/versions.json; \
    arch="$(dpkg --print-architecture)"; \
    version="$(jq -er '.rancher.version' "$pins")"; \
    sha="$(jq -er --arg arch "$arch" '.rancher[$arch]' "$pins")"; \
    tmp="$(mktemp -d)"; \
    cd "$tmp"; \
    curl -fsSL --retry 4 --retry-all-errors --connect-timeout 15 --max-time 120 \
        -o rancher.tar.gz "https://github.com/rancher/cli/releases/download/v$version/rancher-linux-$arch-v$version.tar.gz"; \
    echo "$sha  rancher.tar.gz" | sha256sum -c -; \
    tar -xzf rancher.tar.gz "rancher-v$version/rancher"; \
    install -m 0755 "rancher-v$version/rancher" /usr/local/bin/rancher; \
    cd /; \
    rm -rf "$tmp"; \
    rancher --version

# A plain docker build selects the first (newest) pinned kubectl.
ARG KUBECTL_VERSION
RUN set -eu; \
    arch="$(dpkg --print-architecture)"; \
    pin="$(jq -ce --arg version "${KUBECTL_VERSION:-}" \
        'if $version == "" then .kubectl[0] else .kubectl[] | select(.version == $version) end' \
        /usr/local/share/versions.json)"; \
    version="$(echo "$pin" | jq -er '.version')"; \
    sha="$(echo "$pin" | jq -er --arg arch "$arch" '.[$arch]')"; \
    cd /tmp; \
    curl -fsSL --retry 4 --retry-all-errors --connect-timeout 15 --max-time 120 \
        -o kubectl "https://dl.k8s.io/release/v$version/bin/linux/$arch/kubectl"; \
    echo "$sha  kubectl" | sha256sum -c -; \
    install -m 0755 kubectl /usr/local/bin/kubectl; \
    rm kubectl; \
    kubectl version --client
