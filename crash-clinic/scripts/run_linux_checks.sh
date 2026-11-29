#!/usr/bin/env bash
# Linux / WSL checks for before/ and after/:
#   Valgrind memcheck  (overflow, use-after-free, leak)
#   Valgrind helgrind  (data race, lock-order violation)
#   ThreadSanitizer    (data race, lock-order inversion = potential deadlock)
#   ASan + LSan + UBSan (GCC)
# Logs go to reports/linux/. Needs: g++ cmake ninja-build valgrind.
#
#   bash scripts/run_linux_checks.sh
#   (from Windows, inside crash-clinic: wsl bash scripts/run_linux_checks.sh)
#
# The sources are copied to $CLINIC_STAGE (default /tmp/crash-clinic) and
# built and run there with relative paths. This keeps the logs free of the
# checkout path and user names, and the Linux file system builds faster
# than /mnt/c.

set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
OUT="$SRC/reports/linux"
STAGE="${CLINIC_STAGE:-/tmp/crash-clinic}"

for tool in g++ cmake ninja valgrind setarch timeout; do
    command -v "$tool" >/dev/null || { echo "missing: $tool (sudo apt install g++ cmake ninja-build valgrind)"; exit 1; }
done

rm -rf "$STAGE/before" "$STAGE/after" "$STAGE/cmake" "$STAGE/data"
mkdir -p "$STAGE" "$OUT"
cp -r "$SRC/before" "$SRC/after" "$SRC/cmake" "$SRC/data" "$SRC/CMakeLists.txt" "$STAGE/"
cd "$STAGE"

configure_build() {  # name, extra cmake args...
    local name=$1; shift
    cmake -S . -B "build/$name" -G Ninja "$@" >/dev/null && cmake --build "build/$name" >/dev/null || exit 1
}
configure_build memcheck -DCMAKE_BUILD_TYPE=Debug
configure_build tsan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=thread
configure_build asan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=address,undefined

COMPILER=$(g++ --version | head -n1)
SUMMARY="$OUT/SUMMARY.md"
rm -f "$OUT"/*.txt
printf '# Linux check results\n\nGenerated %s on %s (WSL2) with %s, %s.\n\n| Log | Exit code | Finding |\n|---|---|---|\n' \
    "$(date '+%Y-%m-%d %H:%M')" "$(. /etc/os-release && echo "$PRETTY_NAME")" "$COMPILER" "$(valgrind --version)" > "$SUMMARY"

# run <log name> <timeout s> <command...>
run() {
    local name=$1 limit=$2; shift 2
    local log="$OUT/$name.txt"
    { echo "# compiler: $COMPILER"; echo; echo "\$ $*"; } > "$log"
    timeout --kill-after=5 "$limit" "$@" >> "$log" 2>&1
    local code=$?
    [ $code -eq 124 ] && echo "TIMEOUT after ${limit}s (hung)" >> "$log"
    echo "exit code: $code" >> "$log"

    local finding
    finding=$(grep -ohE 'ERROR: (AddressSanitizer|LeakSanitizer): [a-z-]+|runtime error: [a-z ]+|SUMMARY: ThreadSanitizer: (data race [^ ]+|lock-order-inversion)|definitely lost: [0-9,]+ bytes in [0-9,]+ blocks|Invalid (read|write) of size [0-9]+|Possible data race|Thread #[0-9]+: lock order|ERROR SUMMARY: [0-9]+ errors|TIMEOUT' "$log" \
        | sed -E 's/runtime error: ([a-z ]+)/UBSan \1/; s/Thread #[0-9]+: lock order/lock order violated/' | sort | uniq -c | sed -E 's/^ +//' | paste -sd ';' -)
    printf '| [%s.txt](%s.txt) | %s | %s |\n' "$name" "$name" "$code" "${finding:-clean}" >> "$SUMMARY"
    printf '%-28s exit %-4s %s\n' "$name" "$code" "${finding:-clean}"
}

A=data/accounts.csv
T=data/transfers.csv
VG="valgrind --leak-check=full --show-leak-kinds=definite,indirect --error-exitcode=99"
ARCH=$(uname -m)

for v in before after; do
    M="./build/memcheck/$v/ledger_$v"
    run "valgrind-import-$v"   120 $VG "$M" import "$A"
    run "valgrind-report-$v"   120 $VG "$M" report "$A"
    run "valgrind-history-$v"  120 $VG "$M" history "$A" "$T"
    run "helgrind-transfer-$v" 300 valgrind --tool=helgrind --error-exitcode=99 "$M" transfer "$A" "$T" --threads 4

    # setarch -R: TSan needs ASLR off on newer kernels (mmap_rnd_bits).
    run "tsan-transfer-$v" 60 setarch "$ARCH" -R "./build/tsan/$v/ledger_$v" transfer "$A" "$T" --threads 4

    S="./build/asan/$v/ledger_$v"
    run "asan-import-$v"  60 "$S" import "$A"
    run "asan-report-$v"  60 "$S" report "$A"
    run "asan-history-$v" 60 "$S" history "$A" "$T"
done

echo "Logs and SUMMARY.md written to reports/linux"
