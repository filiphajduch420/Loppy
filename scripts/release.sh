#!/bin/zsh
# Builds everything a release needs into dist/: the disk image, its SHA-256 and its signature for the updates in the app.
# It uploads and tags nothing; the commands for that are printed at the end.
#   scripts/release.sh 0.2.0
# Before: the version in Info.plist, a "## 0.2.0" section in CHANGELOG.md, both committed; once ever: the key
# (swift scripts/sign-update.swift genkey).
# The app is signed ad hoc. An "Apple Development" certificate contains its owner's name or e-mail and is not meant for
# giving apps to others, so a release never uses it.
# LOPPY_TEST_KEYCHAIN=<file> is a rehearsal: a throwaway key, no demands on the repository, no scripts/check.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
stop() { echo "error: $1" >&2; exit 1; }

V="${1:-}"
[[ "$V" =~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' ]] || stop "usage: scripts/release.sh 0.2.0"
DMG="Loppy-v$V.dmg"
TEST="${LOPPY_TEST_KEYCHAIN:-}"
# The notes: what CHANGELOG.md says about this version.
NOTES="$(awk -v v="$V" '/^## /{on=($2==v); next} on' CHANGELOG.md | sed '/./,$!d')"

if [[ -z "$TEST" ]]; then
  [[ -z "$(git status --porcelain)" ]] || stop "there are uncommitted changes; a release must be exactly what is in the repository"
  git rev-parse -q --verify "refs/tags/v$V" >/dev/null && stop "v$V has been released already"
  [[ "$(plutil -extract CFBundleShortVersionString raw Info.plist)" == "$V" ]] || stop "Info.plist has another version. Change it and commit:
  plutil -replace CFBundleShortVersionString -string $V Info.plist"
  [[ -n "$NOTES" ]] || stop "CHANGELOG.md has no section \"## $V\""
  grep -q "^## $V.*not released" CHANGELOG.md && stop "CHANGELOG.md still says that $V is not released"
  grep -q 'static let ownersKey = ""' Sources/PetUpdate/UpdateSource.swift && stop "there is no key yet. Once: swift scripts/sign-update.swift genkey"
  security find-generic-password -s "Loppy update signing" -a ed25519 >/dev/null 2>&1 || stop "the signing key is not in this Mac's keychain"
  scripts/check.sh || stop "scripts/check.sh failed"
fi

T="$(mktemp -d)"; trap 'rm -rf "${T:?}"' EXIT
rm -f build/AppIcon.icns    # drawn anew, never one from an older drawing
./build.sh
APP="$T/image/Loppy.app"
mkdir "$T/image"; cp -R build/Loppy.app "$APP"

# Both processors in one file. Each gets its own build folder: that works without the full Xcode too.
echo "Building for Intel …"
if swift build -c release --arch x86_64 --product Loppy --scratch-path .build/intel > "$T/intel.txt" 2>&1; then
  INTEL="$(swift build -c release --arch x86_64 --scratch-path .build/intel --show-bin-path)/Loppy"
  cp "$INTEL" "$T/intel"; strip -x "$T/intel"
  lipo -create "$APP/Contents/MacOS/Loppy" "$T/intel" -output "$T/both"; mv "$T/both" "$APP/Contents/MacOS/Loppy"
else
  tail -5 "$T/intel.txt" >&2; echo "warning: no Intel build, this release is for Apple silicon only" >&2
fi

P="$APP/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$V" "$P"
plutil -replace CFBundleVersion -string "$V" "$P"
# Only a copy with this mark updates itself (Installer.releaseMark).
plutil -replace LoppyRelease -bool true "$P"
cp LICENSE "$APP/Contents/Resources/LICENSE"
codesign --force --options runtime --sign - "$APP"
codesign --verify --strict "$APP"
# Not through a pipe: "grep -q" leaves early, codesign then fails, and pipefail takes that for a wrong signature.
SIGNED="$(codesign -dv "$APP" 2>&1)"
[[ "$SIGNED" == *Signature=adhoc* ]] || stop "the app is not signed ad hoc"
grep -rqF "$HOME" "$APP" && stop "the app contains the path of your home folder, and with it your name"

ln -s /Applications "$T/image/Applications"
mkdir -p dist
rm -f "dist/$DMG" "dist/$DMG.sha256" "dist/$DMG.sig"
hdiutil create -quiet -volname Loppy -srcfolder "$T/image" -format UDZO "dist/$DMG"
(cd dist && shasum -a 256 "$DMG" > "$DMG.sha256")
echo "Signing. macOS asks for the key: enter your password and choose Allow (not Always Allow)."
swift scripts/sign-update.swift sign "dist/$DMG"
swift scripts/sign-update.swift verify "dist/$DMG"
{
  echo 'SHA-256 checksum:'; echo '```'; cat "dist/$DMG.sha256"; echo '```'; echo
  echo '> **First launch:** Loppy is not signed with a paid Apple Developer ID, so macOS blocks it at first. Open it once, click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. [Step by step, also in Czech](https://github.com/filiphajduch420/Loppy#macos-will-not-open-loppy). Updates that Loppy installs itself do not need this.'
  echo; print -r -- "$NOTES"
} > "dist/notes-v$V.md"

echo
echo "dist/$DMG: $(du -h "dist/$DMG" | cut -f1 | tr -d ' '), $(lipo -archs "$APP/Contents/MacOS/Loppy"), SHA-256 $(cut -d' ' -f1 "dist/$DMG.sha256")"
echo "Try it: open the image, drag Loppy out and start it. Then publish it with"
echo "  git tag v$V && git push origin main v$V"
echo "  gh release create v$V dist/$DMG dist/$DMG.sha256 dist/$DMG.sig --title 'Loppy $V' --notes-file dist/notes-v$V.md"
echo "Everyone who has Loppy gets it within about a day."
