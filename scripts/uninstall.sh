#!/usr/bin/env bash
# Remove the trainer. With --all, also remove BepInEx 6 and the Doorstop launcher.
set -euo pipefail

GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"

rm -rf "$GAME_DIR/BepInEx/plugins/SilksongTrainer"
echo "Removed trainer plugin."

if [[ "${1:-}" == "--all" ]]; then
  rm -rf "$GAME_DIR/BepInEx"
  rm -f "$GAME_DIR/libdoorstop.so" "$GAME_DIR/run_bepinex.sh" "$GAME_DIR/.doorstop_version"
  echo "Removed BepInEx 6 and Doorstop."
fi

echo
echo "Remember to clear the Steam launch option if you removed BepInEx:"
echo "  Steam -> Silksong -> Properties -> Launch Options"
