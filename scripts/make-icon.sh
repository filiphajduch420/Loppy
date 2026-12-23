#!/bin/zsh
# Draws build/AppIcon.icns with the app's own renderer (AppIcon.image in PetArt).
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p build "$TMP/AppIcon.iconset"
# One small program out of the drawing code and a main: independent of where SwiftPM keeps its products.
for f in Sources/PetCore/*.swift Sources/PetArt/*.swift; do
  sed '/^import PetCore$/d' "$f" > "$TMP/$(basename "$(dirname "$f")")-$(basename "$f")"
done
cat > "$TMP/main.swift" <<'SWIFT'
import Foundation
import ImageIO

let dir = CommandLine.arguments[1]
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "\(dir)/icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
        guard let image = AppIcon.image(pixels: base * scale),
              let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: name) as CFURL, "public.png" as CFString, 1, nil) else { exit(1) }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { exit(1) }
    }
}
SWIFT
swiftc -O -swift-version 6 -target arm64-apple-macos26.0 "$TMP"/*.swift -o "$TMP/icon"
scripts/render.sh "$TMP/icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o build/AppIcon.icns
echo "Built build/AppIcon.icns ($(du -h build/AppIcon.icns | cut -f1 | tr -d ' '))"
