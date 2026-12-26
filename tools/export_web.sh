#!/usr/bin/env bash
# Run after the project's normal import/validation step.
set -euo pipefail
cd "$(dirname "$0")/.."
out=build/web
mkdir -p "$out"
touch build/.gdignore

godot="${GODOT_BIN:-godot}"
if [[ -z "${GODOT_BIN:-}" ]] && ! command -v godot >/dev/null; then
  godot=godot4
fi
"$godot" --headless --path . --log-file "$PWD/build/export.log" --export-release Web "$out/index.html"
if [[ ! -s build/export.log ]] || grep -Eq '^(SCRIPT |SHADER )?ERROR:' build/export.log; then
  echo "Web export failed. Check build/export.log" >&2
  exit 1
fi
for file in index.html index.js index.wasm index.pck; do
  test -s "$out/$file" || { echo "Missing web export: $file" >&2; exit 1; }
done

# The desktop field book and loading screen use the same art as the jar.
cp assets/environments/forest/{front,thumbnail}.png assets/plants/*.png "$out/"
cp assets/fonts/{Nunito-Bold.ttf,OFL.txt,NotoSansSC-OFL.txt} "$out/"
