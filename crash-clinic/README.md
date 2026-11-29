# C++ crash clinic: six real bugs, found with sanitizers, fixed and re-checked

`ledger` is a small C++17 account-ledger tool (CSV import, balance report, transaction history, multi-threaded transfers). The `before/` version contains six bugs of the kind that crash, corrupt or freeze real programs. Each one is shown failing, either by a standard tool or, for the two threading bugs, by repeated runs that hang or give wrong totals. Each is then fixed in `after/`, and the same check is run again on the fixed build. All logs in `reports/` are unedited tool output.

| # | Bug | Where (before/) | Caught by | Fix (after/) |
|---|---|---|---|---|
| 1 | Heap buffer overflow (1 byte, missing room for `'\0'`) | `legacy_export.cpp:23-24` | AddressSanitizer: `heap-buffer-overflow`, WRITE of size 25 into a 24-byte block | allocate `size() + 1` |
| 2 | Use-after-free (reference into a vector, then `push_back` reallocates) | `report.cpp:17`, freed at `:23`, read at `:32` | AddressSanitizer: `heap-use-after-free`, with the free and allocation stacks | keep the vector const, print the TOTAL row separately |
| 3 | Memory leak (`new` entries, destructor only clears the pointers) | `history.cpp:21,24` | MSVC CRT debug heap: 2,400 leaked blocks. Valgrind / LeakSanitizer on Linux | store entries by value |
| 4 | Data race (shared counters updated under per-account locks) | `transfer_engine.cpp:66,71-72` | Wrong counters in some Release runs (3 of 50 in the logged run, 4 of 50 in an earlier one). ThreadSanitizer on Linux | `std::atomic` counters |
| 5 | Deadlock (lock order depends on transfer direction) | `transfer_engine.cpp:62-63` | Hangs in some Release runs (3 of 50 logged, 13 of 50 earlier), and in all 3 runs so far with `--repeat 2000` and all 3 under ASan. ThreadSanitizer on Linux: lock-order-inversion | `std::scoped_lock(from, to)` |
| 6 | Signed integer overflow (undefined behaviour in a checksum) | `legacy_export.cpp:39-40` | UndefinedBehaviorSanitizer (clang-cl 23): `signed integer overflow: 556191509 * 31 cannot be represented in type 'int'` | `std::uint32_t` arithmetic, same checksum |

Results: [Windows summary](reports/windows/SUMMARY.md) (16 checks: each bug caught in `before/`, all clean in `after/`) · [hang/race counts](reports/windows/flaky-transfer.txt) · [screenshot](screenshots/asan_before_after_1280x769.png). The Linux logs (Valgrind, Helgrind, ThreadSanitizer) are scripted in `scripts/run_linux_checks.sh` and written to `reports/linux/` once WSL is installed on this PC.

## Layout

```
before/src/      buggy version          after/src/     fixed version (each fix has a FIX comment)
data/            fictional accounts and 400 transfers (make_data.py regenerates them)
cmake/           warnings + sanitizer switches shared by both builds
scripts/         run_windows_checks.ps1, flaky_transfer.ps1, run_linux_checks.sh, shot_linux.sh
reports/         tool output (windows/; linux/ once run under WSL)
screenshots/     real capture of the ASan before/after run (gallery image 2)
```

## Reproduce

Windows (Visual Studio 2022 Build Tools, CMake, Ninja; LLVM for the clang-cl UBSan build):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_windows_checks.ps1   # builds 3-4 presets, writes reports\windows
powershell -ExecutionPolicy Bypass -File scripts\flaky_transfer.ps1 -Runs 50
```

Or by hand, from a Developer PowerShell:

```powershell
cmake --preset win-asan
cmake --build --preset win-asan
build\win-asan\before\ledger_before.exe report data\accounts.csv   # ASan: heap-use-after-free
build\win-asan\after\ledger_after.exe  report data\accounts.csv    # clean, exit code 0
```

Linux or WSL (g++, cmake, ninja-build, valgrind):

```bash
bash scripts/run_linux_checks.sh    # Valgrind memcheck + helgrind, TSan, ASan/LSan/UBSan -> reports/linux
```

Presets: `win-asan` (MSVC `/fsanitize=address`), `win-clang-asan-ubsan` (clang-cl), `win-crt-leaks` (MSVC Debug, CRT leak report), `win-release`, `linux-memcheck`, `linux-tsan`, `linux-asan-ubsan`.

## Notes

- MSVC's AddressSanitizer has no leak checker, so on Windows the leak is shown with the CRT debug heap (`_CrtSetDbgFlag`, Debug build). On Linux, Valgrind and LeakSanitizer report it directly.
- Bugs 4 and 5 are intermittent, as such bugs are in real programs: most runs of the buggy build look fine. `flaky_transfer.ps1` runs it many times to show the failure rate; the fixed build must pass every run.
