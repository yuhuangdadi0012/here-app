#!/usr/bin/env bash

set -euo pipefail

REPO_NAME="${1:-here-app}"

gh repo create "$REPO_NAME" \
  --private \
  --source=. \
  --remote=origin \
  --push

