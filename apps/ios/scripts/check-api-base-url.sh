#!/bin/sh
set -eu

[ "${CONFIGURATION:-}" = Debug ] && exit 0

url="${HERE_API_BASE_URL:-}"
if ! printf '%s\n' "$url" | grep -Eq '^https://[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}(:[0-9]+)?/api/?$'; then
  echo "error: Set HERE_API_BASE_URL to the HTTPS endpoint ending in /api before building Here for release." >&2
  exit 1
fi
