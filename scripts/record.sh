#!/usr/bin/env bash
set -euo pipefail

jq . <<< "$PINS" > versions.json
rancher=$(jq -er '.rancher.version' versions.json)
versions=$(jq -er '.kubectl[].version' versions.json)
newest=$(jq -er '.kubectl[0].version' versions.json)
run="https://github.com/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"

cat > IMAGES.md <<EOF
# Published images

[Verified build]($run) · [Client checksums](versions.json) · [Usage](README.md#how-to-use-the-image)

These tags support Linux on amd64 and arm64. Both registries serve the same
multi-platform digest. For a fixed build, copy the full reference below.
To use Docker Hub, remove the \`ghcr.io/\` prefix.

| Exact client pair | Rolling tags | Pinned image |
| --- | --- | --- |
EOF

for version in $versions; do
  pair="$rancher-kubectl-$version"
  digest=$(jq -er --arg pair "$pair" '.[$pair] | select(test("^sha256:[0-9a-f]{64}$"))' <<< "$DIGESTS")
  aliases="kubectl-${version%.*}"
  if [[ $version == "$newest" ]]; then aliases="$aliases, $rancher, latest"; fi
  printf '| `%s` | %s | `ghcr.io/mardorz/rancher-kubectl@%s` |\n' "$pair" "$aliases" "$digest" >> IMAGES.md
done
cat IMAGES.md >> "$GITHUB_STEP_SUMMARY"
if [[ ${1:-} == preview ]]; then exit 0; fi
[[ $1 == publish && $GITHUB_REF == refs/heads/main && $GITHUB_EVENT_NAME != pull_request ]]

# A normal fast-forward push refuses to overwrite a newer main.
git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git add -- versions.json
if ! git diff --cached --quiet; then
  git commit -m "Pin published Rancher CLI $rancher and kubectl $newest with its two previous minor lines"
  git push origin HEAD:main
fi
target=$(git rev-parse HEAD)
for version in $versions; do
  pair="$rancher-kubectl-$version"
  if gh release view "v$pair" >/dev/null 2>&1; then continue; fi
  digest=$(jq -er --arg pair "$pair" '.[$pair]' <<< "$DIGESTS")
  latest=false
  if [[ $version == "$newest" ]]; then latest=true; fi
  cat > "$RUNNER_TEMP/notes.md" <<EOF
Linux/amd64 and Linux/arm64 with [Rancher CLI v$rancher](https://github.com/rancher/cli/releases/tag/v$rancher) and [kubectl v$version](https://github.com/kubernetes/kubernetes/releases/tag/v$version).

### Pull by client versions

\`\`\`sh
docker pull ghcr.io/mardorz/rancher-kubectl:$pair
docker pull mardorz/rancher-kubectl:$pair
\`\`\`

### Pin this build

\`\`\`sh
docker pull ghcr.io/mardorz/rancher-kubectl@$digest
\`\`\`

Tags can receive Debian rebuilds. See [current digests](https://github.com/$GITHUB_REPOSITORY/blob/main/IMAGES.md), [usage](https://github.com/$GITHUB_REPOSITORY#how-to-use-the-image) or the [original build]($run).
EOF
  gh release create "v$pair" --target "$target" --latest="$latest" \
    --notes-file "$RUNNER_TEMP/notes.md" --title "Rancher CLI $rancher · kubectl $version"
done

# Only mark this build complete once every release exists. A failed release
# leaves the previous marker intact, so the next scheduled check retries.
git add -- IMAGES.md
if ! git diff --cached --quiet; then
  git commit -m "Record verified multi-platform digests for Rancher CLI $rancher"
  git push origin HEAD:main
fi
