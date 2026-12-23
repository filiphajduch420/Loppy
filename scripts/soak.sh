#!/bin/zsh
# The long run (SPEC 6.3): an animal nobody can see or click does anything in any order, always in the same one.
#   scripts/soak.sh [hours, 4] [warm-up in minutes, 60] [seconds between samples, 60]
# Writes one line a sample to build/soak.txt. Fails when the animal crashes, hangs or grows by 10 MB or more after
# the warm-up. The Mac may sleep meanwhile, that time does not count (keep it awake with caffeinate -i if you like).
set -uo pipefail
cd "$(dirname "$0")/.."
hours=${1:-4}; warm=${2:-60}; every=${3:-60}; limit=10; seed=${SEED:-1}
zmodload zsh/mathfunc
total=$(( int(hours * 3600 / every) ))
first=$(( int(warm * 60 / every) ))
(( total > first + 1 )) || { echo "nothing left after the warm-up"; exit 2; }
B=.build/release/Loppy; out=build/soak.txt; log=build/soak-actions.txt
[[ -x $B ]] || { echo "build first: swift build -c release"; exit 2; }
mkdir -p build
cp $B build/soak-Loppy || exit 2         # a new build meanwhile must not pull the program from under it
LOPPY_FOLDER=$PWD/build/soak-data build/soak-Loppy --demo soak --unseen --name Micka --soak $seed > $log 2>&1 & pid=$!
trap 'kill $pid 2>/dev/null; rm -f build/soak-Loppy' EXIT
trap 'echo stopped; exit 130' INT TERM HUP

mb() { footprint $pid 2>/dev/null | awk '/phys_footprint:/{v=$2; if ($3=="KB") v/=1024; if ($3=="GB") v*=1024; printf "%.1f", v; exit}'; }
cpu() { ps -o time= -p $pid | tr -d ' '; }
median() { printf '%s\n' "$@" | sort -n | awk '{a[NR]=$1} END {print a[int((NR+1)/2)]}'; }
fail() { echo "FAILED: $1" | tee -a $out; tail -3 $log; exit 1; }

echo "$(date '+%F %T')  $hours h, warm-up $warm min, seed $seed, pid $pid" | tee $out
sizes=(); last=""; stuck=0
for i in {1..$total}; do
  sleep $every & wait $!          # so that an interruption is noticed at once
  kill -0 $pid 2>/dev/null || { wait $pid; fail "the animal is gone, exit code $?"; }
  m=$(mb); [[ -n $m ]] || fail "no memory reading"
  now=$(tail -1 $log)
  # Its own line comes every 20 s: the same one for more than a minute means that it hangs.
  if [[ $now == $last ]]; then (( stuck += every )); else stuck=0; fi
  (( stuck <= 60 )) || fail "nothing has happened for $stuck s"
  last=$now
  printf '%s  %6s MB  cpu %s  %s\n' "$(date +%T)" $m "$(cpu)" "$now" | tee -a $out
  (( i > first )) && sizes+=($m)
done
n=$(( $#sizes < 20 ? ($#sizes + 1) / 2 : 10 ))
a=$(median $sizes[1,$n]); b=$(median $sizes[-$n,-1]); g=$(( b - a ))
printf 'after the warm-up %.1f MB, at the end %.1f MB, grown by %.1f MB (limit %d)\n' $a $b $g $limit | tee -a $out
(( g < limit )) || fail "too much memory"
echo ok | tee -a $out
