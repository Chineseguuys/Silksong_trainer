#!/usr/bin/env bash
# Install BepInEx 6 (Unity.Mono, Linux x64) into the native Linux Silksong install.
set -euo pipefail

GAME_DIR="${GAME_DIR:-$HOME/.local/share/Steam/steamapps/common/Hollow Knight Silksong}"
URL="https://builds.bepinex.dev/projects/bepinex_be/793/BepInEx-Unity.Mono-linux-x64-6.0.0-be.793%2Bdbc82f0.zip"
SHA256="492cee0b54ed978c3e14af62ce569d2488b48312e8089c7962ed37d400856560"

if [[ ! -d "$GAME_DIR" ]]; then
  echo "Game directory not found: $GAME_DIR" >&2
  echo "Set GAME_DIR=/path/to/Hollow Knight Silksong and retry." >&2
  exit 1
fi

if [[ -d "$GAME_DIR/BepInEx" ]]; then
  if [[ -f "$GAME_DIR/BepInEx/core/BepInEx.Core.dll" && "${FORCE:-0}" != "1" ]]; then
    echo "BepInEx 6 already present in: $GAME_DIR/BepInEx"
    echo "Set FORCE=1 to reinstall it."
    exit 0
  fi

  if [[ "${FORCE:-0}" != "1" ]]; then
    echo "An older BepInEx installation was found in: $GAME_DIR/BepInEx" >&2
    echo "BepInEx 5 does not work with the native Linux build (mono out of sync)." >&2
    echo "Remove that directory first, or rerun with FORCE=1 to replace it." >&2
    exit 1
  fi

  echo "FORCE=1: removing the previous BepInEx directory ..."
  rm -rf "$GAME_DIR/BepInEx"
fi

for cmd in curl python3 sha256sum; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Required command not found: $cmd" >&2
    exit 1
  fi
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [[ -n "${BEPINEX_ZIP:-}" ]]; then
  if [[ ! -f "$BEPINEX_ZIP" ]]; then
    echo "BEPINEX_ZIP not found: $BEPINEX_ZIP" >&2
    exit 1
  fi
  echo "Using local BepInEx archive: $BEPINEX_ZIP"
  cp "$BEPINEX_ZIP" "$tmp/bepinex.zip"
else
  echo "Downloading BepInEx 6 be.793 ..."
  curl -fL --retry 3 -o "$tmp/bepinex.zip" "$URL"
fi

echo "Verifying checksum ..."
echo "$SHA256  $tmp/bepinex.zip" | sha256sum -c -

mkdir -p "$tmp/ex"
python3 - "$tmp/bepinex.zip" "$tmp/ex" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY

cp -r "$tmp/ex/BepInEx" "$GAME_DIR/"
cp "$tmp/ex/libdoorstop.so" "$tmp/ex/run_bepinex.sh" "$tmp/ex/.doorstop_version" "$GAME_DIR/"
chmod +x "$GAME_DIR/run_bepinex.sh"
sed -i 's/^executable_name=""/executable_name="Hollow Knight Silksong"/' "$GAME_DIR/run_bepinex.sh"

cat <<EOF
BepInEx 6 installed.

Next steps:
  1. Steam -> Hollow Knight Silksong -> Properties -> Launch Options:
         ./run_bepinex.sh %command%
  2. Build and install the trainer plugin:
         ./scripts/build_backend.sh
  3. Start the game from Steam, then run the GUI:
         ./scripts/run_gui.sh
EOF
