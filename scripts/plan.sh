#!/usr/bin/env bash
# Git history records completed publications even when the version pins
# did not change. Retry missed builds and refresh Debian at least weekly.
set -euo pipefail

pins=$(jq -ce . versions.json)
echo "pins=$pins" >> "$GITHUB_OUTPUT"
if [[ $GITHUB_EVENT_NAME == schedule ]]; then
  last=$(git log -1 --format=%H -- IMAGES.md)
  if [[ -n $last ]]; then
    age=$(( $(date +%s) - $(git show -s --format=%ct "$last") ))
    if (( age < 7*86400 )) &&
       git diff --quiet "$last" -- Dockerfile .dockerignore versions.json '*.ps1' scripts .github/workflows/docker.yml; then
      echo 'Both architectures are current. Last verified build is under a week old.' >> "$GITHUB_STEP_SUMMARY"
      exit 0
    fi
  fi
fi
echo 'build=true' >> "$GITHUB_OUTPUT"
