#!/bin/zsh
# Makes the pictures of the README again, into docs/media/: animals, poses, the film, and the app's windows.
#   ./build.sh && scripts/showcase.sh
# For the website, twice as large and with the walking animals:
#   scripts/render.sh build/Loppy.app/Contents/MacOS/Loppy --showcase <folder> --scale 2
#   scripts/render.sh build/Loppy.app/Contents/MacOS/Loppy --showcase <folder> --only web
set -euo pipefail
cd "$(dirname "$0")/.."
# From inside the app bundle, where the texts are.
APP=build/Loppy.app/Contents/MacOS/Loppy; OUT=docs/media; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
[[ -x $APP ]] || { echo "Run first: ./build.sh" >&2; exit 1; }
scripts/render.sh $APP --showcase $OUT

# window <name in docs/media> <title or -> <rows to cut off> <screen of --ui, the first one that exists>...
window() {
  local name=$1 title=$2 crop=$3; shift 3
  for screen in "$@"; do
    # All screens of its kind: the first ones are sometimes taken before their animals are drawn.
    [[ -f "$TMP/ui-$screen-light.png" ]] || scripts/render.sh $APP --ui "$TMP/ui.png" --screen "$([[ $screen == add-* ]] && echo $screen || echo ${screen%%-*})" -AppleLanguages '(en)'
    [[ -f "$TMP/ui-$screen-light.png" ]] || continue
    for look in light dark; do
      local more=(); [[ $title != - ]] && more=(--title "$title"); [[ $look == dark ]] && more+=(--dark)
      scripts/render.sh $APP --frame "$TMP/ui-$screen-$look.png" --to "$OUT/$name-$look.png" --crop $crop $more
    done
    echo "$name: $screen"; return
  done
  echo "$name: none of these screens exists: $*" >&2; exit 1
}
window menu - 0 menu-several menu-survival
window add "Add Pet" 0 add-3-look-dog
window settings Settings 62 settings-survival
du -ch $OUT/*-{light,dark}.* | tail -1
