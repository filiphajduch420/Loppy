#!/bin/zsh
# CPU and memory of the animal alone (percent of one core). Takes about a minute.
#   scripts/perf.sh [seconds]
# The processes are measured at the same time: together they need a few percent of one core. WindowServer is
# shared by everything on screen and is measured separately (scripts/perf-windowserver.sh).
set -uo pipefail
cd "$(dirname "$0")/.."
T=${1:-45}; B=.build/release/Loppy; D=560,4,400,62; LIMIT=$((T + 20))
names=(); pids=()
run() { local n=$1; shift; "$B" --demo "$@" --seconds $LIMIT >/dev/null & names+=($n); pids+=($!); }
trap 'kill $pids 2>/dev/null' EXIT
# --always: also when a full-screen app hides the desktop, otherwise everything would read zero.
for s in rabbit cat dog; do run "$s, always moving" move --species $s --name Test --always --fake-dock $D; done
run "cat, at rest" rest --species cat --always --fake-dock $D
run "cat, normal" normal --species cat --always --fake-dock $D
run hidden hidden
sleep 5
cpu() { ps -o time= -p $1 | awk -F: '{print $(NF-1)*60+$NF}'; }
start=(); for p in $pids; do start+=($(cpu $p)); done
sleep $T
for i in {1..$#pids}; do
  printf '%-24s %5.2f %% CPU   %s\n' "$names[$i]" $(( ($(cpu $pids[$i]) - start[$i]) * 100.0 / T )) \
    "$(footprint $pids[$i] 2>/dev/null | awk '/phys_footprint:/{print $2,$3; exit}')"
done
