#!/usr/bin/env bash
set -euo pipefail

plan="$PWD/scripts/plan.sh"
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
cd "$sandbox"
git init -q
git config user.name test
git config user.email test@example.invalid
export GITHUB_OUTPUT="$sandbox/outputs" GITHUB_STEP_SUMMARY="$sandbox/summary"

expect() {
  : > "$GITHUB_OUTPUT"
  GITHUB_EVENT_NAME="$1" bash "$plan"
  grep -q '^pins=' "$GITHUB_OUTPUT"
  local result=skip
  if grep -qx 'build=true' "$GITHUB_OUTPUT"; then result=build; fi
  [[ $result == "$2" ]] || { echo "Expected $2, got $result for $3"; exit 1; }
  echo "Passed $3"
}

echo '{}' > versions.json
git add versions.json
git commit -qm initial
expect schedule build 'first publication'
echo old > IMAGES.md
git add IMAGES.md
GIT_COMMITTER_DATE="$(date -d '8 days ago' -R)" git commit -qm old
expect schedule build 'weekly refresh'
echo new > IMAGES.md
git commit -qam recorded
expect schedule skip 'unchanged clients'
expect workflow_dispatch build 'manual rebuild'
expect pull_request build 'PR checks'
echo note > README.md
git add README.md
git commit -qm docs
expect schedule skip 'documentation only'
echo '{"updated":true}' > versions.json
expect schedule build 'upstream change'
git commit -qam pins
expect schedule build 'interrupted release'
