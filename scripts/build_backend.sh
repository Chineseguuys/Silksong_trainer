#!/usr/bin/env bash
# Build the BepInEx plugin and install it into the game's plugins folder.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"

# Prefer an explicitly configured DOTNET_ROOT, then a local SDK install.
# Do not point DOTNET_ROOT at a missing directory: that breaks a system-wide
# dotnet from /usr/bin on a fresh machine.
if [[ -n "${DOTNET_ROOT:-}" ]]; then
  if [[ -x "$DOTNET_ROOT/dotnet" ]]; then
    export PATH="$DOTNET_ROOT:$PATH"
  else
    echo "Warning: DOTNET_ROOT=$DOTNET_ROOT does not contain dotnet; ignoring it." >&2
    unset DOTNET_ROOT
  fi
fi

if [[ -z "${DOTNET_ROOT:-}" && -x "$HOME/.local_software/dotnet/dotnet" ]]; then
  DOTNET_ROOT="$HOME/.local_software/dotnet"
  export DOTNET_ROOT
  export PATH="$DOTNET_ROOT:$PATH"
fi

if ! command -v dotnet >/dev/null 2>&1; then
  echo "dotnet SDK not found. Install .NET 8+ SDK (pacman -S dotnet-sdk)" >&2
  echo "or set DOTNET_ROOT to a local SDK directory." >&2
  exit 1
fi

if [[ ! -d "$GAME_DIR" ]]; then
  echo "Game directory not found: $GAME_DIR" >&2
  echo "Set GAME_DIR=/path/to/Hollow Knight Silksong and retry." >&2
  exit 1
fi

if [[ ! -d "$GAME_DIR/BepInEx/core" ]]; then
  echo "BepInEx 6 not found in $GAME_DIR/BepInEx/core." >&2
  echo "Run scripts/install_bepinex.sh first." >&2
  exit 1
fi

dotnet build "$ROOT/backend/SilksongTrainer/SilksongTrainer.csproj" \
  -c Release -p:GameDir="$GAME_DIR"

dest="$GAME_DIR/BepInEx/plugins/SilksongTrainer"
install -d "$dest"
install -m 644 "$ROOT/backend/SilksongTrainer/bin/Release/SilksongTrainer.dll" "$dest/"

echo "Installed: $dest/SilksongTrainer.dll"
