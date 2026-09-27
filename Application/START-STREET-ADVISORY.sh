#!/usr/bin/env sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if ! command -v pwsh >/dev/null 2>&1; then
  echo "Street Advisory on Linux/Raspberry Pi requires PowerShell 7 (pwsh)." >&2
  exit 127
fi
exec pwsh -NoLogo -NoProfile -File "$ROOT/Street-Advisory-Dashboard.ps1" "$@"
