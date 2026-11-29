#!/usr/bin/env bash
# Linux / WSL profile of v0 and v1 with perf (or Valgrind callgrind when perf
# is not usable, which is common on WSL). Output: results/linux_profile_*.txt
#
#   bash scripts/profile_linux.sh [lines=200000]

set -eu
cd "$(dirname "$0")/.."
LINES=${1:-200000}
BUILD="${LOGSTAT_LINUX_BUILD:-$HOME/logstat-build}"
mkdir -p results data
cmake -S . -B "$BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$BUILD"
LOG="$BUILD/access_$LINES.log"   # keep the big file off /mnt/c
[ -f "$LOG" ] || "$BUILD/gen_logs" "$LOG" "$LINES" 42

for v in v0 v1; do
    out="results/linux_profile_$v.txt"
    if command -v perf >/dev/null && perf record -o /dev/null -- true 2>/dev/null; then
        perf record -g -o "$BUILD/perf_$v.data" -- "$BUILD/logstat" "$LOG" --variant "$v" >/dev/null
        { echo "# perf report, $v, $LINES lines, $(g++ --version | head -n1)"; \
          perf report -i "$BUILD/perf_$v.data" --stdio --no-children --percent-limit 2 2>/dev/null | head -n 80; } > "$out"
    else
        valgrind --tool=callgrind --callgrind-out-file="$BUILD/callgrind_$v.out" \
            "$BUILD/logstat" "$LOG" --variant "$v" >/dev/null 2>&1
        { echo "# valgrind callgrind, $v, $LINES lines, $(g++ --version | head -n1)"; \
          callgrind_annotate --inclusive=yes "$BUILD/callgrind_$v.out" | head -n 60; } > "$out"
    fi
    echo "wrote $out"
done
