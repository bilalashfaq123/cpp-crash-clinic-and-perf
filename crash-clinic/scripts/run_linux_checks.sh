#!/usr/bin/env bash
# Linux / WSL checks for before/ and after/:
#   Valgrind memcheck  (leaks, invalid reads/writes)
#   Valgrind helgrind  (data races, lock-order problems)
#   ThreadSanitizer    (data race, lock-order inversion = potential deadlock)
#   ASan + LSan + UBSan (GCC)
# Logs go to reports/linux/. Needs: g++ cmake ninja-build valgrind.
#
#   bash scripts/run_linux_checks.sh
#   (from Windows: wsl bash scripts/run_linux_checks.sh, inside crash-clinic)

set -u
cd "$(dirname "$0")/.."
ROOT=$(pwd)
OUT="$ROOT/reports/linux"
# Building on the Linux file system is much faster than on /mnt/c.
BUILD="${CLINIC_LINUX_BUILD:-$HOME/crash-clinic-build}"
mkdir -p "$OUT" "$BUILD"

for tool in g++ cmake ninja valgrind; do
    command -v "$tool" >/dev/null || { echo "missing: $tool (sudo apt install g++ cmake ninja-build valgrind)"; exit 1; }
done

configure_build() {  # name, extra cmake args...
    local name=$1; shift
    cmake -S "$ROOT" -B "$BUILD/$name" -G Ninja "$@" >/dev/null && cmake --build "$BUILD/$name" || exit 1
}
configure_build memcheck -DCMAKE_BUILD_TYPE=Debug
configure_build tsan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=thread
configure_build asan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=address,undefined

COMPILER=$(g++ --version | head -n1)
SUMMARY="$OUT/SUMMARY.md"
printf '# Linux check results\n\nGenerated %s with %s, %s.\n\n| Log | Exit code | Finding |\n|---|---|---|\n' \
    "$(date '+%Y-%m-%d %H:%M')" "$COMPILER" "$(valgrind --version)" > "$SUMMARY"

# run <log name> <timeout s> <command...>
run() {
    local name=$1 limit=$2; shift 2
    local log="$OUT/$name.txt"
    { echo "# compiler: $COMPILER"; echo; echo "\$ ${*/#$BUILD\//}"; } > "$log"
    timeout --kill-after=5 "$limit" "$@" >> "$log" 2>&1
    local code=$?
    [ $code -eq 124 ] && echo "TIMEOUT after ${limit}s (hung)" >> "$log"
    echo "exit code: $code" >> "$log"

    local finding
    finding=$(grep -ohE 'ERROR: (AddressSanitizer|LeakSanitizer): [a-z-]+|runtime error: [a-z ]+|WARNING: ThreadSanitizer: [a-z-]+( \(potential deadlock\))?|definitely lost: [0-9,]+ bytes in [0-9,]+ blocks|Invalid (read|write) of size [0-9]+|Possible data race|lock order "[^"]*" violated|ERROR SUMMARY: [0-9]+ errors' "$log" \
        | sed -E 's/runtime error: ([a-z ]+)/UBSan \1/' | sort | uniq -c | sed -E 's/^ +//' | paste -sd ';' -)
    printf '| [%s.txt](%s.txt) | %s | %s |\n' "$name" "$name" "$code" "${finding:-clean}" >> "$SUMMARY"
    printf '%-28s exit %-4s %s\n' "$name" "$code" "${finding:-clean}"
}

A=data/accounts.csv
T=data/transfers.csv
VG="valgrind --leak-check=full --show-leak-kinds=definite,indirect --error-exitcode=99"
ARCH=$(uname -m)

for v in before after; do
    M="$BUILD/memcheck/$v/ledger_$v"
    run "valgrind-import-$v"   120 $VG "$M" import "$A"
    run "valgrind-report-$v"   120 $VG "$M" report "$A"
    run "valgrind-history-$v"  120 $VG "$M" history "$A" "$T"
    run "helgrind-transfer-$v" 300 valgrind --tool=helgrind --error-exitcode=99 "$M" transfer "$A" "$T" --threads 4

    # setarch -R: TSan on newer kernels needs ASLR off (mmap_rnd_bits).
    run "tsan-transfer-$v" 120 setarch "$ARCH" -R "$BUILD/tsan/$v/ledger_$v" transfer "$A" "$T" --threads 4

    S="$BUILD/asan/$v/ledger_$v"
    run "asan-import-$v"  60 "$S" import "$A"
    run "asan-report-$v"  60 "$S" report "$A"
    run "asan-history-$v" 60 "$S" history "$A" "$T"
done

echo "Logs and SUMMARY.md written to $OUT"
