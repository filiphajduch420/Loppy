#!/bin/zsh
# What the moving animal costs WindowServer: alternates nothing and a moving animal, so slow changes of the
# background load cancel out. One pair at a time, because WindowServer is shared.
#   scripts/perf-windowserver.sh [seconds per slot] [rounds]
set -uo pipefail
cd "$(dirname "$0")/.."
S=${1:-7}; R=${2:-4}; B=.build/release/Loppy; WS=$(pgrep -x WindowServer)
cpu() { ps -o time= -p $WS | awk -F: '{print $(NF-1)*60+$NF}'; }
slot() { local a=$(cpu); sleep $S; echo $(( ($(cpu) - a) * 100.0 / S )); }
off=0; on=0
for r in {1..$R}; do
  x=$(slot)
  $B --demo move --fake-dock 560,4,400,62 --seconds $((S + 3)) >/dev/null & p=$!
  sleep 1; y=$(slot); kill $p 2>/dev/null; wait $p 2>/dev/null
  (( off += x, on += y )); printf 'round %d: off %.1f %%, moving %.1f %%\n' $r $x $y
done
printf 'mean off %.1f %%, moving %.1f %%\n' $((off / R)) $((on / R))
