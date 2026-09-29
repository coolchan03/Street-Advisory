#!/usr/bin/env sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if ! command -v pwsh >/dev/null 2>&1; then
  echo "v21 changes/errors retest requires PowerShell 7 (pwsh) on Linux/Raspberry Pi." >&2
  exit 127
fi
exec pwsh -NoLogo -NoProfile -File "$ROOT/RUN-STREET-v21.0-CHANGES-RETEST.ps1" -NoPause
