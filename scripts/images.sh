#!/usr/bin/env bash
# Export the tested local images, combine the two native builds, then promote
# the exact same OCI indexes to both registries. No rebuilding at publish time.
set -euo pipefail

root="${RUNNER_TEMP:?}/images"
rancher=$(jq -er '.rancher.version' versions.json)
versions=$(jq -er '.kubectl[].version' versions.json)
newest=$(jq -er '.kubectl[0].version' versions.json)
hub=mardorz/rancher-kubectl
mkdir -p "$root"

case "$1" in
  export)
    for version in $versions; do
      pair="$rancher-kubectl-$version"
      skopeo copy "docker-daemon:$hub:$pair" "oci:$root/native:$pair"
    done
    ;;
  assemble)
    for version in $versions; do
      pair="$rancher-kubectl-$version"
      list="localhost/rancher-kubectl:$pair"
      buildah manifest create "$list"
      for arch in amd64 arm64; do
        source="oci:$root/$arch:$pair"
        skopeo inspect --config "$source" | jq -e --arg cpu "$arch" --arg r "$rancher" --arg k "$version" '
          .os == "linux" and .architecture == $cpu and
          .config.Labels["org.opencontainers.image.version"] == $r and
          .config.Labels["io.k8s.kubectl.version"] == $k'
        buildah manifest add "$list" "$source"
      done
      buildah manifest push --all --format oci "$list" "oci:$root/combined:$pair"
      skopeo inspect --raw "oci:$root/combined:$pair" | jq -e '
        [.manifests[].platform | .os + "/" + .architecture] | sort == ["linux/amd64", "linux/arm64"]'
    done
    ;;
  check|publish)
    # PRs exercise the same promotion and digest checks in a local OCI store.
    targets=("oci:$root/test-registry")
    if [[ $1 == publish ]]; then
      [[ $GITHUB_REF == refs/heads/main && $GITHUB_EVENT_NAME != pull_request ]]
      [[ $(gh api "repos/$GITHUB_REPOSITORY/commits/main" --jq .sha) == "$GITHUB_SHA" ]] ||
        { echo 'main has advanced. Refusing to publish an outdated build.' >&2; exit 1; }
      export REGISTRY_AUTH_FILE="$RUNNER_TEMP/registry-auth.json"
      trap 'rm -f "$REGISTRY_AUTH_FILE"' EXIT
      printf '%s' "$GH_TOKEN" | skopeo login --username "$GITHUB_ACTOR" --password-stdin ghcr.io
      printf '%s' "$DOCKERHUB_TOKEN" | skopeo login --username mardorz --password-stdin docker.io
      targets=("docker://ghcr.io/$hub" "docker://docker.io/$hub")
    fi

    promote() {
      local tag=$1 target copied
      for target in "${targets[@]}"; do
        skopeo copy --quiet --all --preserve-digests --retry-times 3 "$source" "$target:$tag"
        copied=$(skopeo inspect --retry-times 3 --raw "$target:$tag" | sha256sum | cut -d' ' -f1)
        [[ $copied == "$digest" ]] || { echo "Digest mismatch for $target:$tag" >&2; exit 1; }
        echo "$target:$tag verified sha256:$digest"
      done
    }

    # Verify every exact pair first. Move the rolling aliases and latest last.
    : > "$root/digests"
    for version in $versions; do
      pair="$rancher-kubectl-$version"
      source="oci:$root/combined:$pair"
      digest=$(skopeo inspect --raw "$source" | sha256sum | cut -d' ' -f1)
      promote "$pair"
      echo "$pair sha256:$digest" >> "$root/digests"
    done
    while read -r pair hash; do
      source="oci:$root/combined:$pair"
      digest=${hash#sha256:}
      version=${pair#*-kubectl-}
      promote "kubectl-${version%.*}"
    done < "$root/digests"
    source="oci:$root/combined:$rancher-kubectl-$newest"
    digest=$(skopeo inspect --raw "$source" | sha256sum | cut -d' ' -f1)
    promote "$rancher"
    promote latest
    digests=$(jq -Rnc '[inputs | split(" ") | {key:.[0],value:.[1]}] | from_entries' < "$root/digests")
    echo "digests=$digests" >> "$GITHUB_OUTPUT"
    ;;
  *) exit 2 ;;
esac
