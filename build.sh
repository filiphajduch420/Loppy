#!/bin/zsh
# Builds build/Loppy.app (release, Apple silicon) and signs it with the "Apple Development" certificate when
# there is one – macOS then keeps the Accessibility permission across rebuilds – otherwise ad hoc.
#   ./build.sh --install   also copies it to ~/Applications and starts it
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/Loppy.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Loppy" "$APP/Contents/MacOS/Loppy"
strip -x "$APP/Contents/MacOS/Loppy"
cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
# The icon is drawn by a script into build/AppIcon.icns; without either the app has the system's plain icon.
if [[ -f scripts/make-icon.sh && ( ! -f build/AppIcon.icns || scripts/make-icon.sh -nt build/AppIcon.icns ) ]]; then zsh scripts/make-icon.sh; fi
if [[ -f build/AppIcon.icns ]]; then cp build/AppIcon.icns "$APP/Contents/Resources/"; fi
CERT="$(security find-identity -v -p codesigning 2>/dev/null | awk '/"Apple Development/ {print $2; exit}')"
codesign --force --sign "${CERT:--}" "$APP"
echo "Built $APP ($(du -sh "$APP" | cut -f1 | tr -d ' '), $([[ -n "$CERT" ]] && echo 'development certificate' || echo 'ad hoc'))"
if [[ "${1:-}" == "--install" ]]; then
  # The running copy is asked to quit, so that it saves the animal, and it is waited for. Nothing is killed.
  ID="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' Info.plist)"
  if ! osascript -l JavaScript - "$ID" <<'JS'
function run(args) {
  ObjC.import('AppKit');
  const running = () => $.NSRunningApplication.runningApplicationsWithBundleIdentifier(args[0]);
  const list = running();
  for (let i = 0; i < list.count; i++) list.objectAtIndex(i).terminate;
  for (let i = 0; i < 50 && running().count > 0; i++) $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.2));
  if (running().count > 0) throw new Error('Loppy is still running');
}
JS
  then echo "Loppy did not quit. Quit it from its menu and try again; nothing was replaced." >&2; exit 1; fi
  # A whole copy first, then the swap: an interrupted copy never leaves half an app.
  mkdir -p ~/Applications; NEW=~/Applications/.Loppy-new.app; OLD=~/Applications/.Loppy-old.app
  rm -rf "$NEW" "$OLD"; cp -R "$APP" "$NEW"
  if [[ -e ~/Applications/Loppy.app ]]; then mv ~/Applications/Loppy.app "$OLD"; fi
  mv "$NEW" ~/Applications/Loppy.app; rm -rf "$OLD"
  open ~/Applications/Loppy.app
  echo "Installed and started ~/Applications/Loppy.app"
fi
