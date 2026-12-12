#!/usr/bin/env bash
# Build the BepInEx plugin and install it into the game's plugins folder.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"
DOTNET_ROOT="${DOTNET_ROOT:-$HOME/.local_software/dotnet}"
export DOTNET_ROOT
export PATH="$DOTNET_ROOT:$PATH"

if ! command -v dotnet >/dev/null 2>&1; then
  echo "dotnet SDK not found. Install .NET 8 SDK or set DOTNET_ROOT." >&2
  exit 1
fi

if [[ ! -d "$GAME_DIR/BepInEx/core" ]]; then
  echo "BepInEx not found in $GAME_DIR. Run scripts/install_bepinex.sh first." >&2
  exit 1
fi

dotnet build "$ROOT/backend/SilksongTrainer/SilksongTrainer.csproj" \
  -c Release -p:GameDir="$GAME_DIR"

dest="$GAME_DIR/BepInEx/plugins/SilksongTrainer"
install -d "$dest"
install -m 644 "$ROOT/backend/SilksongTrainer/bin/Release/SilksongTrainer.dll" "$dest/"

echo "Installed: $dest/SilksongTrainer.dll"
