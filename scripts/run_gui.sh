#!/usr/bin/env bash
# Start the trainer GUI.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/gui/build/linux/x64/release/bundle/silksong_trainer"

if [[ ! -x "$BIN" ]]; then
  echo "GUI is not built yet. Run scripts/build_gui.sh first." >&2
  exit 1
fi

exec "$BIN" "$@"
