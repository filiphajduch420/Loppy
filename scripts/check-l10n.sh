#!/bin/zsh
# Every text of the app exists in English and Czech, no translation is unused, no Czech is written into the code.
# The compiler itself lists the texts, so nothing is missed. Needs a finished `swift build -c release`.
#   scripts/check-l10n.sh --keys   only prints the texts found in the code
set -euo pipefail
cd "$(dirname "$0")/.."
BIN="$(swift build -c release --show-bin-path)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
swiftc -c -module-name Loppy -swift-version 6 -target arm64-apple-macosx26.0 -I "$BIN" -I "$BIN/Modules" -wmo -o "$T/Loppy.o" \
  -emit-localized-strings -emit-localized-strings-path "$T" Sources/Loppy/*.swift 2> "$T/log" || { grep error: "$T/log" >&2; exit 1; }
/usr/bin/python3 - "$T" "${1:-}" <<'PY'
import glob, json, re, subprocess, sys
folder, option = sys.argv[1], sys.argv[2]
used = {}
for f in glob.glob(folder + "/*.stringsdata"):
    d = json.load(open(f))
    for items in d["tables"].values():
        for i in items: used.setdefault(i["key"], d["source"].split("/")[-1])
used.pop("", None)
if option == "--keys":
    print("\n".join(sorted(used))); sys.exit()
bad = []
if len(used) < 50: bad.append(f"only {len(used)} texts found in the code, something is wrong with this check")
marks = lambda s: sorted(re.sub(r"\d+\$", "", m) for m in re.findall(r"%(?:\d+\$)?(?:lld|@|lf|%)", s))
for lang in ["en", "cs"]:
    path = f"Resources/{lang}.lproj/Localizable.strings"
    table = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path]))
    for k, f in used.items():
        if k not in table: bad.append(f"{lang}: missing “{k}” ({f})")
    for k, v in table.items():
        if k not in used: bad.append(f"{lang}: unused “{k}”")
        if not v.strip(): bad.append(f"{lang}: empty “{k}”")
        if marks(k) != marks(v): bad.append(f"{lang}: different placeholders in “{k}”")
    seen = re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', open(path, encoding="utf-8").read(), re.M)
    for k in sorted({k for k in seen if seen.count(k) > 1}): bad.append(f"{lang}: twice “{k}”")
# Czech in the sources. The language's own name is right, and the debug pictures use Czech names on purpose.
for f in glob.glob("Sources/**/*.swift", recursive=True):
    if f.endswith("UISnapshot.swift"): continue
    for n, line in enumerate(open(f, encoding="utf-8"), 1):
        if re.search("[áčďéěíňóřšťúůýžÁČĎÉĚÍŇÓŘŠŤÚŮÝŽ]", line.replace('Text(verbatim: "Čeština")', "")):
            bad.append(f"{f}:{n}: Czech text in the code")
print("\n".join(bad), file=sys.stderr, end="\n" if bad else "")
sys.exit(1 if bad else 0)
PY
