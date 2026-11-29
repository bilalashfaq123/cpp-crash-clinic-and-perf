#!/usr/bin/env bash
# One screenshot pane for run_shot4_linux.ps1:
#   bash scripts/shot_linux.sh build    all            # copy + build (run once first)
#   bash scripts/shot_linux.sh valgrind before|after   # memory leak (ledger history)
#   bash scripts/shot_linux.sh tsan     before|after   # data race (ledger transfer)
#   bash scripts/shot_linux.sh tsan-deadlock before|after   # lock-order inversion (ledger transfer)
#
# Runs from a copy in $CLINIC_STAGE (default /tmp/crash-clinic) with relative
# paths, so no user name or checkout path appears on screen.
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
STAGE="${CLINIC_STAGE:-/tmp/crash-clinic}"
tool=${1:-} v=${2:-}

# Explicit black background: a plain reset (\033[0m) would fall back to the
# PowerShell console's default blue.
show() { printf '\033[32;40mcrash-clinic$ \033[33;40m%s\033[37;40m\n' "$*"; }

case $tool in
build)
    rm -rf "$STAGE/before" "$STAGE/after" "$STAGE/cmake" "$STAGE/data"
    mkdir -p "$STAGE"
    cp -r "$SRC/before" "$SRC/after" "$SRC/cmake" "$SRC/data" "$SRC/CMakeLists.txt" "$STAGE/"
    cd "$STAGE" || exit 1
    for spec in "memcheck -DCMAKE_BUILD_TYPE=Debug" "tsan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=thread"; do
        set -- $spec
        name=$1; shift
        cmake -S . -B "build/$name" -G Ninja "$@" >/dev/null && cmake --build "build/$name" >/dev/null || exit 1
        # Short run folders, so the command on screen is ./ledger_before ...
        mkdir -p "run-$name"
        for b in before after; do ln -sf "../build/$name/$b/ledger_$b" "run-$name/ledger_$b"; done
        ln -sfn ../data "run-$name/data"
    done
    ;;
valgrind)
    cd "$STAGE/run-memcheck" || exit 1
    show "valgrind --leak-check=full ./ledger_$v history data/accounts.csv data/transfers.csv"
    valgrind --leak-check=full --error-exitcode=99 "./ledger_$v" history data/accounts.csv data/transfers.csv
    ;;
tsan|tsan-deadlock)
    cd "$STAGE/run-tsan" || exit 1
    # For the screenshot: stop at the first report, plain colours, short
    # stack lines. tsan shows the data race (deadlock detection off, so the
    # race is the first report); tsan-deadlock shows the lock-order
    # inversion. reports/linux/tsan-transfer-*.txt has the full run.
    opts="color=never halt_on_error=1 strip_path_prefix=$STAGE/ stack_trace_format='    #%n %f %S'"
    [ "$tool" = tsan ] && opts="$opts detect_deadlocks=0"
    show "./ledger_$v transfer data/accounts.csv data/transfers.csv --threads 4    (g++ -fsanitize=thread)"
    # setarch -R: TSan needs ASLR off on newer kernels. timeout: the buggy build can deadlock.
    TSAN_OPTIONS="$opts" timeout 30 setarch "$(uname -m)" -R "./ledger_$v" transfer data/accounts.csv data/transfers.csv --threads 4
    ;;
*)
    echo "usage: $0 build all | valgrind|tsan before|after"; exit 2 ;;
esac
