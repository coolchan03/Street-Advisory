#!/usr/bin/env sh
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -d "$HERE/Application" ]; then ROOT="$HERE"; SCRIPT="$HERE/SYNC-STREET-PORTABLE.ps1"; else ROOT=$(CDPATH= cd -- "$HERE/.." && pwd); SCRIPT="$HERE/SYNC-STREET-PORTABLE.ps1"; fi
if ! command -v pwsh >/dev/null 2>&1; then echo "PowerShell 7 (pwsh) is required on Linux/Raspberry Pi." >&2; exit 127; fi
exec pwsh -NoLogo -NoProfile -File "$SCRIPT" -PortableRoot "$ROOT" "$@"
