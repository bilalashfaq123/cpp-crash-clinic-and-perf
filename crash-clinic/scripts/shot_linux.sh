#!/usr/bin/env bash
# One screenshot pane for run_shot4_linux.ps1:
#   bash scripts/shot_linux.sh valgrind before|after   # memory leak (ledger history)
#   bash scripts/shot_linux.sh tsan     before|after   # data race + lock-order inversion (ledger transfer)
#   bash scripts/shot_linux.sh build    all            # build both (run once first)
set -u
cd "$(dirname "$0")/.."
tool=${1:-} v=${2:-}
BUILD="${CLINIC_LINUX_BUILD:-$HOME/crash-clinic-build}"

build() {  # name, cmake args...
    local name=$1; shift
    cmake -S . -B "$BUILD/$name" -G Ninja "$@" >/dev/null && cmake --build "$BUILD/$name" >/dev/null || exit 1
}

show() { printf '\033[33m$ %s\033[0m\n' "$*"; }

case $tool in
build)
    build memcheck -DCMAKE_BUILD_TYPE=Debug
    build tsan -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCLINIC_SANITIZER=thread
    ;;
valgrind)
    cd "$BUILD/memcheck/$v" && cp -r "$OLDPWD/data" . 2>/dev/null
    show "valgrind --leak-check=full ./ledger_$v history data/accounts.csv data/transfers.csv"
    valgrind --leak-check=full --error-exitcode=99 "./ledger_$v" history data/accounts.csv data/transfers.csv
    ;;
tsan)
    cd "$BUILD/tsan/$v" && cp -r "$OLDPWD/data" . 2>/dev/null
    show "./ledger_$v transfer data/accounts.csv data/transfers.csv --threads 4    # built with -fsanitize=thread"
    # setarch -R: TSan needs ASLR off on newer kernels. timeout: the buggy build can deadlock.
    timeout 60 setarch "$(uname -m)" -R "./ledger_$v" transfer data/accounts.csv data/transfers.csv --threads 4
    ;;
*)
    echo "usage: $0 build all | valgrind|tsan before|after"; exit 2 ;;
esac
