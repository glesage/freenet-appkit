#!/usr/bin/env bash
# Materialize the Git revisions used by the default builds under build/deps.
set -euo pipefail
source "$(dirname "$0")/env.sh"

checkout() {
  local repo="$1" revision="$2" dir="$BUILD_DIR/deps/${1##*/}"
  if [ ! -d "$dir/.git" ]; then
    git init -q "$dir"
  fi
  if [ "$(git -C "$dir" rev-parse --verify HEAD 2>/dev/null || true)" != "$revision" ]; then
    git -C "$dir" fetch -q --depth=1 "https://github.com/$repo.git" "$revision"
    git -C "$dir" checkout -q --detach "$revision"
  fi
  echo "$repo at $revision"
}

# The fork carries crates/mobile. This is a commit on its main branch.
checkout glesage/freenet-core 8b064c2474ae923fbd7bfb43d100b81592ca46d3
checkout freenet/river 7524e092e62a02162fe7673327e15f427fe8a044
checkout freenet/atlas ca320184342c0c11affb5a211c135e69941ceab5
