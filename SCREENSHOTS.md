# Gig 01 gallery: how to reproduce each shot

The gallery plan in `01-cpp-debug-optimize/gig-final.md` has image 1 (cover, made with Gemini, not from this folder), image 2 (sanitizer report before and after), image 3 (benchmark chart) and the video (AddressSanitizer finds a use-after-free, fix, clean run). Everything below comes from real runs of the code in this folder.

The finished files are in `gallery/`, every image at 1280x769:

| File | Gallery slot | Made with |
|---|---|---|
| `image-2-asan-before-after-1280x769.png` | Image 2 | `run_shot2.ps1`, then `tools\Save-GalleryCrop.ps1` |
| `image-3-benchmark-chart-1280x769.png` | Image 3 | `run_shot3.ps1` (copy of `perf-case-study/results/benchmark_chart_1280x769.png`) |
| `gig01-demo.mp4` (49.9 s, 1280x720, H.264, silent, not in git) | Video | `make_video.ps1` |
| `extra-valgrind-before-after-1280x769.png` | Spare image, README, LinkedIn | `run_shot4_linux.ps1 -Tool valgrind` |
| `extra-tsan-data-race-before-after-1280x769.png` | Spare image, README, LinkedIn | `run_shot4_linux.ps1 -Tool tsan` |
| `extra-tsan-deadlock-before-after-1280x769.png` | Spare image, README, LinkedIn | `run_shot4_linux.ps1 -Tool tsan-deadlock` |

| Command | Status |
|---|---|
| `run_shot2.ps1` | Verified after a clean build, 29 Nov 2026 |
| `run_shot3.ps1` / `-ChartOnly` | Verified after a clean build, 29 Nov 2026 |
| `make_video.ps1` | Verified, 29 Nov 2026 (frames checked) |
| `run_video.ps1 -Step setup` + `.\demo.ps1` (manual recording in VS Code) | Verified, except opening VS Code |
| `run_shot4_linux.ps1 -Tool valgrind / tsan / tsan-deadlock` | Verified in WSL Ubuntu, 29 Nov 2026 |
| `crash-clinic\scripts\run_windows_checks.ps1`, `flaky_transfer.ps1` | Verified |
| `wsl -d Ubuntu -- bash scripts/run_linux_checks.sh` (in `crash-clinic`) | Verified |

## One-time setup on a clean checkout

- Windows 10 or 11 with Visual Studio 2022 Build Tools ("Desktop development with C++": MSVC v143 and a Windows SDK), CMake 3.20 or newer and Ninja on PATH. LLVM (clang-cl) is needed for the UBSan check, Python 3.12 for the chart, and ffmpeg (`pip install imageio-ffmpeg` into `.venv`, or on PATH) for the video.
- For the Linux shots: WSL Ubuntu with `sudo apt install -y build-essential cmake ninja-build valgrind`.
- Open Windows PowerShell in `portfolio\01-cpp-debug-optimize`. Every script loads the MSVC environment itself, so a normal PowerShell window is fine.
- Keep the checkout path under about 120 characters. The current one is 87. A deeper folder hits the Windows 260-character limit inside CMake's build tree, and MSVC then fails with `C1083: Cannot open compiler generated file`.
- The screen layouts were checked at 1920x1080, 100% scaling. Before capturing, minimise other windows (a thin strip of whatever is behind shows between the two panes), turn on Focus Assist (no notifications) and close any pop-up dialogs.

## Gallery image 2: sanitizer report, before and after

```powershell
powershell -ExecutionPolicy Bypass -File .\run_shot2.ps1
```

The first run builds the `win-asan` preset (about 30 seconds). Then two console windows open, each filling half the screen, and run the real programs:

- **Left (BEFORE):** blue banner `BEFORE: buggy build, MSVC /fsanitize=address (heap-use-after-free)`, the command `.\build\win-asan\before\ledger_before.exe report data\accounts.csv`, the balance table, then the AddressSanitizer report: `ERROR: AddressSanitizer: heap-use-after-free`, `READ of size 8`, `#0 ledger::cmd_report before\src\report.cpp:32`, "freed by thread T0 here" ending at `report.cpp:23` (the `push_back`), "previously allocated" at `ledger.cpp:71`, the `SUMMARY:` line, the shadow bytes and a red `exit code 1`.
- **Right (AFTER):** the same command on the fixed build: the table with its TOTAL row, `Largest account: Mei Lin Okafor, $2,381,291.00 (14.8% of total)` and a green `exit code 0  AddressSanitizer reported no errors`.

Capture with PrtScn and save the screen as a PNG (paste into Paint, save), then crop and resize it into the gallery:

```powershell
.\tools\Save-GalleryCrop.ps1 -In screen.png -Out gallery\image-2-asan-before-after-1280x769.png
```

The default crop is x 0-1732, y 0-1040: the 5:3 shape, without the taskbar and the empty right edge. Close the two windows afterwards.

Variant: `.\run_shot2.ps1 -Command import` shows the `heap-buffer-overflow` bug instead (WRITE of size 25 into a 24-byte block, `legacy_export.cpp:24`).

The ASan options the script sets only shorten the report so it fits: relative paths, one line per stack frame, 6-frame allocation stacks and no legend. The finding itself is unchanged; the full-length reports are in `crash-clinic/reports/windows/`.

## Gallery image 3: benchmark chart

```powershell
powershell -ExecutionPolicy Bypass -File .\run_shot3.ps1 -ChartOnly   # redraw from the committed numbers (seconds)
powershell -ExecutionPolicy Bypass -File .\run_shot3.ps1              # measure again (about 5 minutes) and redraw
```

The script creates `.venv` with matplotlib if it is missing, writes `perf-case-study\results\benchmark_chart_1280x769.png` and copies it to `gallery\image-3-benchmark-chart-1280x769.png`. That file is the gallery image, so no screenshot is needed. Add `-Open` to view it; without it, no image viewer is left open. `benchmark_chart.png` is the same chart at twice the resolution.

The headline, "same output, over 100x faster", and the line under it ("Across 3 measured sessions: 107x to 126x") come from `perf-case-study\results\sessions.csv`. The bars show one documented session (v0 22.78 s, v1 1.98 s, v2 462 ms, v3 181 ms; median of 5 runs each), with the hardware at the bottom. Absolute times vary a lot between sessions on this machine (v0 16.3 to 22.8 s), so a full re-measure gives different bars. After one, add its v0/v3 medians to `sessions.csv` and update `perf-case-study/README.md`.

## Video (about 50 s): AddressSanitizer finds the use-after-free

```powershell
powershell -ExecutionPolicy Bypass -File .\make_video.ps1        # writes gallery\gig01-demo.mp4
```

It takes about 2 minutes. Don't touch the mouse or keyboard while it runs, and keep other windows away from the top-left of the screen. `-Out` also accepts an absolute path. The recording is trimmed to start as the first command is typed, and the scratch copy it builds is deleted afterwards, so `run_video.ps1 -Step setup` (below) always starts clean.

1. It maps this folder to drive `V:` with `subst`, so the screen shows `PS V:\crash-clinic\video-demo>` and never a user name. The mapping is removed at the end, even after an error (`-Drive` picks another letter).
2. It rebuilds a scratch copy of the buggy code from `V:`, so the debug-info paths are neutral too.
3. It opens one console window (`tools\video_driver.ps1`) that types and really runs each command, and records only the window's text area with ffmpeg gdigrab: no title bar, no mouse pointer.
4. It appends the measured benchmark chart and burns captions into a separate strip below the picture.

| Time | Screen | Caption |
|---|---|---|
| 0-8 s | `.\demo.ps1`: within 2 seconds the buggy build stops with the AddressSanitizer report and a red `exit code 1` | AddressSanitizer stops the buggy build: heap-use-after-free |
| 8-19 s | Scroll back to `READ of size 8 ... src\report.cpp:32`, then to `freed by thread T0 ... report.cpp:23` | The report names the bad read and the push_back that freed the memory |
| 19-33 s | `Select-String` shows lines 17, 23 and 32. A typed one-line edit changes line 17, and `fc.exe /n` shows the diff against `before\src\report.cpp`: `const Account& largest` (red) became `const Account largest` (green) | The fix, line 17: keep a copy instead of a reference into the vector |
| 33-40 s | `.\demo.ps1` rebuilds (`[2/2] Linking`) and runs: full table, green `exit code 0  AddressSanitizer reported no errors` | Same flags and input: clean run, exit code 0 |
| 40-50 s | Benchmark chart | "Performance work is measured: same output, 107x to 126x faster across 3 sessions", then "Send your code, the error message, your compiler and your OS" |

The gig video script opens on a "Segmentation fault" terminal. Windows does not print that message, so the video opens on the real AddressSanitizer crash instead; nothing is staged.

If you'd rather record by hand in VS Code: run `.\run_video.ps1 -Step setup`, then `.\demo.ps1` in the VS Code terminal (it rebuilds by itself if its build folder was made from another path), delete the `&` on line 17 of `src\report.cpp`, save, and run `.\demo.ps1` again. `-Step reset` puts the bug back. VS Code shows your account and paths in its window, so crop those out.

## Spare shots: Valgrind and ThreadSanitizer, before and after (WSL)

```powershell
powershell -ExecutionPolicy Bypass -File .\run_shot4_linux.ps1 -Tool valgrind        # leak
powershell -ExecutionPolicy Bypass -File .\run_shot4_linux.ps1 -Tool tsan            # data race
powershell -ExecutionPolicy Bypass -File .\run_shot4_linux.ps1 -Tool tsan-deadlock   # lock-order inversion
```

The script copies the sources to `/tmp/crash-clinic` in WSL and builds and runs them there, so the screen shows only `crash-clinic$` prompts and relative paths. It uses the same two-window layout as image 2. Crop with `tools\Save-GalleryCrop.ps1` as above.

- **valgrind:** left: `definitely lost: 38,400 bytes in 800 blocks` and `ERROR SUMMARY: 2 errors`, red exit code 99. Right: `All heap blocks were freed -- no leaks are possible`, `ERROR SUMMARY: 0 errors`, green exit code 0.
- **tsan:** left: `WARNING: ThreadSanitizer: data race`, with a read and a previous write at `transfer_engine.cpp:71` made under different locks (M0, M1 vs M2, M3). Right: the transfer run with `[OK]` counters, exit code 0.
- **tsan-deadlock:** left: `WARNING: ThreadSanitizer: lock-order-inversion (potential deadlock)`, `Cycle in lock order graph: M0 => M1 => M2 => M0`, red exit code 66. Right: clean, exit code 0.

The data-race pane uses a small font (10) so the whole 92-line report fits between the banner and the exit code. Panes are placed by their visible frame, so they meet without a gap. The TSan panes stop at the first report so it fits, and the left window holds its view on that report until a key is pressed. The full runs are in `crash-clinic/reports/linux/`.

## Other extras

**All checks.** `crash-clinic\scripts\run_windows_checks.ps1` writes `crash-clinic\reports\windows\` (16 checks). In `crash-clinic`, `wsl -d Ubuntu -- bash scripts/run_linux_checks.sh` writes `crash-clinic\reports\linux\` (16 checks: Valgrind memcheck and Helgrind, ThreadSanitizer, ASan/LSan/UBSan).

**Hang and race counts.** After `run_windows_checks.ps1`:

```powershell
powershell -ExecutionPolicy Bypass -File .\crash-clinic\scripts\flaky_transfer.ps1 -Runs 50
```

It prints, for example, `ledger_before ok 44 hung (deadlock) 3 wrong counters (data race) 3` and `ledger_after ok 50 hung 0 wrong 0`. The buggy build's counts change from batch to batch (1-13 hangs and 0-4 wrong counters so far); the fixed build has passed every run.

**Profiler output.** After `run_shot3.ps1` without `-ChartOnly`:

```powershell
.\perf-case-study\build\win-release\logstat.exe .\perf-case-study\data\access_1000000.log --variant v0 --profile
```

This takes about 35 seconds and ends with the sampling profile: about 80% of samples are inside `std::regex`. Saved copies: `perf-case-study\results\profile_v0.txt` to `profile_v2.txt`.
