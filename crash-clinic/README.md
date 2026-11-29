# C++ crash clinic: six real bugs, found with sanitizers, fixed and re-checked

`ledger` is a small C++17 account-ledger tool (CSV import, balance report, transaction history, multi-threaded transfers). The `before/` version contains six bugs of the kind that crash, corrupt or freeze real programs. Each one is caught by standard tools on Windows (MSVC and clang-cl) and Linux (GCC, Valgrind, ThreadSanitizer), then fixed in `after/`, and the same checks are run again on the fixed build: 32 checks in all, every bug caught in `before/` and every check clean in `after/`. All logs in `reports/` are unedited tool output.

| # | Bug | Where (before/) | Caught by | Fix (after/) |
|---|---|---|---|---|
| 1 | Heap buffer overflow (1 byte, missing room for `'\0'`) | `legacy_export.cpp:23-24` | AddressSanitizer (MSVC, GCC): `heap-buffer-overflow`, WRITE of size 25 into a 24-byte block. Valgrind: `Invalid write of size 1` | allocate `size() + 1` |
| 2 | Use-after-free (reference into a vector, then `push_back` reallocates) | `report.cpp:17`, freed at `:23`, read at `:32` | AddressSanitizer (MSVC, GCC): `heap-use-after-free`, with the free and allocation stacks. Valgrind: `Invalid read of size 8` | keep the vector const, print the TOTAL row separately |
| 3 | Memory leak (`new` entries, destructor only clears the pointers) | `history.cpp:21,24` | Valgrind: `definitely lost: 38,400 bytes in 800 blocks`. LeakSanitizer. MSVC CRT debug heap: 2,400 leaked blocks | store entries by value |
| 4 | Data race (shared counters updated under per-account locks) | `transfer_engine.cpp:66,71-72` | ThreadSanitizer: `data race` at `transfer_engine.cpp:71` and `:72`. Windows Release: wrong counters in 0-4 runs per batch of 50 (three batches) | `std::atomic` counters |
| 5 | Deadlock (lock order depends on transfer direction) | `transfer_engine.cpp:62-63` | ThreadSanitizer: `lock-order-inversion (potential deadlock)`. Valgrind Helgrind: `lock order violated`. Windows Release: hangs in 1-13 runs per batch of 50, and in all 5 runs so far with `--repeat 2000` | lock both accounts in one global order (lower id first) |
| 6 | Signed integer overflow (undefined behaviour in a checksum) | `legacy_export.cpp:39-40` | UndefinedBehaviorSanitizer (clang-cl 23 and GCC): `signed integer overflow: 556191509 * 31 cannot be represented in type 'int'` | `std::uint32_t` arithmetic, same checksum |

Results: [Windows summary](reports/windows/SUMMARY.md) (16 checks, MSVC 19.44 and clang-cl 23) · [Linux summary](reports/linux/SUMMARY.md) (16 checks, Ubuntu on WSL2, g++ 15.2, Valgrind 3.26) · [hang/race counts](reports/windows/flaky-transfer.txt) · screenshots in [../gallery](../gallery).

## Layout

```
before/src/      buggy version          after/src/     fixed version (each fix has a FIX comment)
data/            fictional accounts and 400 transfers (make_data.py regenerates them)
cmake/           warnings + sanitizer switches shared by both builds
scripts/         run_windows_checks.ps1, flaky_transfer.ps1, run_linux_checks.sh, shot_linux.sh
reports/         tool output, windows/ and linux/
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
# (from Windows, in this folder: wsl -d Ubuntu -- bash scripts/run_linux_checks.sh)
```

Presets: `win-asan` (MSVC `/fsanitize=address`), `win-clang-asan-ubsan` (clang-cl), `win-crt-leaks` (MSVC Debug, CRT leak report), `win-release`, `linux-memcheck`, `linux-tsan`, `linux-asan-ubsan`.

## Notes

- MSVC's AddressSanitizer has no leak checker, so on Windows the leak is shown with the CRT debug heap (`_CrtSetDbgFlag`, Debug build). On Linux, Valgrind and LeakSanitizer report it directly.
- The Linux scripts copy the sources to `/tmp/crash-clinic` and build there, so the logs carry no home-folder paths. The TSan run of the buggy build ends in a real deadlock and is stopped by its timeout (exit code 124) after printing its reports.
- The deadlock fix uses a fixed lock order rather than `std::scoped_lock`. Both are correct, but Helgrind misreads the try-and-back-off inside `std::lock` as a lock-order violation, and a fix the tools can confirm is easier to prove to a client.
- Bugs 4 and 5 are intermittent, as such bugs are in real programs: most runs of the buggy build look fine. `flaky_transfer.ps1` runs it many times to show the failure rate; the fixed build must pass every run.
