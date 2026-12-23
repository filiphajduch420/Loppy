#!/bin/zsh
# Runs one debug picture at a time on the whole Mac, for at most 60 seconds (a runaway drawing loop once took
# the Mac down). Use it for every --sheet, --portraits, --analyze, --film and --ui run:
#   scripts/render.sh .build/release/Loppy --sheet /path/out.png --species cat
set -uo pipefail
LOCK=/tmp/loppy-render.lock
for _ in {1..600}; do
  if mkdir $LOCK 2>/dev/null; then echo $$ > $LOCK/pid; trap 'rm -rf $LOCK' EXIT INT TERM
    perl -e 'alarm 60; exec @ARGV' "$@"; exit $?
  fi
  # A lock whose owner is gone.
  p=$(cat $LOCK/pid 2>/dev/null) && [[ -n "$p" ]] && ! kill -0 $p 2>/dev/null && rm -rf $LOCK
  sleep 0.2
done
echo "render.sh: another picture is still running" >&2; exit 75
