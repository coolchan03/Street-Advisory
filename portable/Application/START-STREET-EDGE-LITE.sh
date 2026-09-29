#!/usr/bin/env sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if ! command -v pwsh >/dev/null 2>&1; then
  echo "EDGE-LITE requires PowerShell 7+ (pwsh)." >&2
  exit 1
fi
exec pwsh -NoLogo -NoProfile -File "$ROOT/tools/START-STREET-EDGE-LITE.ps1" "$@"
