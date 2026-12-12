#!/usr/bin/env bash
# Build the Flutter Linux desktop front-end (pinned to Flutter 3.50.0 via fvm).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FVM_BIN="${FVM_BIN:-$HOME/.local_software/fvm/bin/fvm}"

cd "$ROOT/gui"

if [[ -x "$FVM_BIN" ]]; then
  "$FVM_BIN" flutter build linux --release
elif command -v fvm >/dev/null 2>&1; then
  fvm flutter build linux --release
else
  flutter build linux --release
fi

echo "Built: $ROOT/gui/build/linux/x64/release/bundle/silksong_trainer"
