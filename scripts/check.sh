#!/bin/zsh
# Everything that must pass before a merge: build without warnings, tests, translations, pose sheets, no network code.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build; fail=0
step() { printf '%-34s' "$1"; }
ok() { echo ok; }; bad() { echo FAILED; fail=1; }

# The tests get their own build folder, so that both builds can run at the same time.
T0=$SECONDS
# Then two halves of the tests run next to each other, about equally long. Together they must be all there is.
half() { swift test --skip-build --ignore-lock --scratch-path .build/tests "$@"; }
FIRST=(PetDesktopTests PetPhotoTests PetArtTests); SECOND=(PetUpdateTests PetCoreTests LoppyTests)
{
  swift build --build-tests -j 4 --scratch-path .build/tests &&
  [[ "$(ls Tests | sort)" == "$(print -l $FIRST $SECOND | sort)" ]] || { echo "error: the tests do not build, or a folder in Tests is in neither half"; false; } && {
    half --filter "^(${(j:|:)SECOND})\\." > build/check-test-2.txt 2>&1 & second=$!
    half --filter "^(${(j:|:)FIRST})\\."; a=$?
    wait $second; b=$?; cat build/check-test-2.txt
    (( a == 0 && b == 0 ))
  }
} > build/check-test.txt 2>&1 & tests=$!
step "build (no warnings)"
if swift build -j 4 -c release > build/check-build.txt 2>&1 && ! grep -E '(warning|error):' build/check-build.txt | grep -v 'strip' ; then ok; else bad; grep -E '(warning|error):' build/check-build.txt | head; fi
# Only the updater talks to the network, and in one file only.
step "network code only in the updater"
good=1
if grep -rnE 'URLSession|URLRequest|NSURLConnection|NW(Connection|Listener|Browser)|import (Network|WebKit|MultipeerConnectivity)|CFSocket|CFStream|CFHTTP|getaddrinfo|AsyncImage|AVPlayer|bin/(curl|nc|ssh)' Sources \
  | grep -v '^Sources/PetUpdate/Downloads.swift:'; then good=0; fi
# Data(contentsOf:) and others load from the web too when they are given such an address. It can only come from a text …
if grep -rnE 'https?://|wss?://|ftp://|URL\(string:|URLComponents' Sources | grep -vE '^Sources/PetUpdate/UpdateSource.swift:|"x-apple.systempreferences:|LOPPY_UPDATE_FEED|^Sources/Loppy/AppInfo.swift:[0-9]+: *static let authors(Page|GitHub) = '; then good=0; fi
# The two pages of the author open in the browser, on a click, and are used for nothing else.
if grep -rnE 'authors(Page|GitHub)' Sources | grep -vE 'AppInfo.swift:|Link\("[A-Za-z]+", destination: AppInfo.authors(Page|GitHub)\)$'; then good=0; fi
# … or from something dropped into a window, so whoever opens a picture must ask first.
for f in $(grep -rlE 'CGImageSourceCreateWithURL|CGDataProvider\(url:|(NSImage|CIImage)\(contentsOf' Sources); do
  grep -q 'isFileURL' $f || { echo "$f opens a URL without isFileURL"; good=0; }
done
(( good )) && ok || bad
step "translations"
if [[ -x scripts/check-l10n.sh ]]; then scripts/check-l10n.sh && ok || bad; else echo "not there yet"; fi
step "pose sheets"
good=1; for s in cat dog rabbit; do
  scripts/render.sh .build/release/Loppy --sheet build/check-$s.png --species $s && [[ $(stat -f %z build/check-$s.png) -gt 50000 ]] || good=0
done; (( good )) && ok || bad
step "tests"
if wait $tests; then ok; else bad; grep -E '✘|error:|originates here' build/check-test.txt | head -20; fi
echo "$((SECONDS - T0)) s"
exit $fail
