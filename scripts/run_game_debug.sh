#!/usr/bin/env bash
# Launch the game directly with BepInEx, outside Steam (for development only).
# The game requires SteamAppId to pass its "launched through Steam" check.
set -euo pipefail

GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"
cd "$GAME_DIR"

exec env SteamAppId=1030300 SteamGameId=1030300 \
  ./run_bepinex.sh "Hollow Knight Silksong" "$@"
