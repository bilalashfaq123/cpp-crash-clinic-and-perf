# Gig 01 gallery: how to reproduce each shot

The gallery plan in `01-cpp-debug-optimize/gig-final.md` has image 1 (cover, made with Gemini, not from this folder), image 2 (sanitizer report before and after), image 3 (benchmark chart) and the video (AddressSanitizer finds a use-after-free, fix, clean run). Everything below comes from real runs of the code in this folder.

| Shot | Command | Status |
|---|---|---|
| Image 2: sanitizer before/after | `run_shot2.ps1` | Verified after a clean build, 28 Nov 2026. A real capture is already saved: `crash-clinic/screenshots/asan_before_after_1280x769.png` |
| Image 3: benchmark chart | `run_shot3.ps1` (or `-ChartOnly`) | Verified after a clean build, 28 Nov 2026 |
| Video: find and fix the use-after-free | `run_video.ps1 -Step setup`, then `.\demo.ps1` | Verified after a clean build, 28 Nov 2026, except opening VS Code and the recording itself |
| Extra: all Windows checks | `crash-clinic\scripts\run_windows_checks.ps1` | Verified (MSVC ASan, clang-cl ASan+UBSan, CRT leak report, hang test) |
| Extra: hang and race counts | `crash-clinic\scripts\flaky_transfer.ps1` | Verified |
| Extra: profiler output | `logstat.exe ... --profile` | Verified |
| Extra: Valgrind / ThreadSanitizer before/after | `run_shot4_linux.ps1` | **Pending**: WSL is not installed on this PC yet (see the end of this file) |

## One-time setup on a clean checkout

- Windows 10 or 11 with Visual Studio 2022 Build Tools ("Desktop development with C++": MSVC v143 and a Windows SDK), CMake 3.20 or newer and Ninja on PATH. Python 3.12 is needed only for the chart, and VS Code only for the video.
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

Capture: press PrtScn (or Win+Shift+S, full-screen snip) and paste into Paint. Crop to x 0-1732, y 0-1040: this is the 5:3 gallery shape, and it keeps everything that matters because the right window is empty past x 1550. Resize to 1280x769 and save as `01-cpp-debug-optimize/images/image-2.png`. Close the two windows afterwards.

Variant: `.\run_shot2.ps1 -Command import` shows the `heap-buffer-overflow` bug instead (WRITE of size 25 into a 24-byte block, `legacy_export.cpp:24`).

The ASan options the script sets only shorten the report so it fits: relative paths, one line per stack frame, 6-frame allocation stacks and no legend. The finding itself is unchanged; the full-length reports are in `crash-clinic/reports/windows/`.

## Gallery image 3: benchmark chart

```powershell
powershell -ExecutionPolicy Bypass -File .\run_shot3.ps1 -ChartOnly   # redraw from the committed numbers (seconds)
powershell -ExecutionPolicy Bypass -File .\run_shot3.ps1              # measure again (about 5 minutes) and redraw
```

The script creates `.venv` with matplotlib if it is missing, then writes and opens `perf-case-study\results\benchmark_chart_1280x769.png`. That file is the gallery image, so upload it as is; no screenshot is needed. `benchmark_chart.png` is the same chart at twice the resolution.

The chart shows v0 22.78 s, v1 1.98 s (11.5x), v2 462 ms (49.3x) and v3 181 ms (126.1x). Each bar is the median of 5 runs on a 1,000,000-line log, and the hardware is printed at the bottom. A full re-measure overwrites `results\`, and the numbers will move by a few percent. If you re-measure, update the table in `perf-case-study/README.md` to match. Close other heavy programs before measuring.

## Video (45-60 s): AddressSanitizer finds the use-after-free

Prepare once (also builds, so no compiler output appears in the recording):

```powershell
powershell -ExecutionPolicy Bypass -File .\run_video.ps1 -Step setup
```

This copies the buggy sources to `crash-clinic\video-demo` (a scratch copy; `before\` is never edited) and opens VS Code on `src\report.cpp` at line 17. In VS Code: close the side bar (Ctrl+B), zoom in twice (Ctrl+=), open the terminal (Ctrl+`), and drag it to about half the window height. Start recording with Win+Alt+R (Xbox Game Bar records the VS Code window) or OBS.

| Time | Do this | Screen shows |
|---|---|---|
| 0-10 s | In the terminal: `.\demo.ps1` | The AddressSanitizer report and a red `exit code 1` |
| 10-25 s | Scroll to `READ of size 8 ... src\report.cpp:32` and `freed by thread T0 here ... src\report.cpp:23` | The bad read happens after `push_back` freed the vector's memory |
| 25-35 s | In the editor, on line 17, delete the `&` in `const Account& largest` and save (Ctrl+S) | The reference into the vector becomes a copy |
| 35-45 s | `.\demo.ps1` again | Rebuild, the full table, green `exit code 0  AddressSanitizer reported no errors` |
| 45-60 s | End card with the four things to send (code, error message, compiler, OS) | Not from this folder |

For a retake: `.\run_video.ps1 -Step reset` puts the bug back. `-Step autofix` makes the line 17 edit for you, if you'd rather not type on camera.

The gig video script opens on a "Segmentation fault" terminal. Windows does not print that message, so use the AddressSanitizer crash above as the opening shot, and don't stage a fake one.

## Extra shots (README, LinkedIn, inbox replies)

**Hang and race counts (Windows).** This needs the `win-release` build first, so run `crash-clinic\scripts\run_windows_checks.ps1` once (about 3 minutes; it also rewrites `crash-clinic\reports\windows\`). Then:

```powershell
powershell -ExecutionPolicy Bypass -File .\crash-clinic\scripts\flaky_transfer.ps1 -Runs 50
```

It runs the transfer 50 times per build and prints, for example, `ledger_before ok 44 hung (deadlock) 3 wrong counters (data race) 3` and `ledger_after ok 50 hung 0 wrong 0` (an earlier run gave 33 / 13 / 4 for the buggy build). The before counts change from run to run because the bugs are intermittent. Capture the terminal with Win+Shift+S, window snip.

**Profiler output.** After `run_shot3.ps1` without `-ChartOnly`:

```powershell
.\perf-case-study\build\win-release\logstat.exe .\perf-case-study\data\access_1000000.log --variant v0 --profile
```

This takes about 35 seconds and ends with the sampling profile: 84% of samples are inside `std::regex`. Saved copies: `perf-case-study\results\profile_v0.txt`, `profile_v1.txt` and `profile_v2.txt`.

**Valgrind and ThreadSanitizer, before and after (pending WSL).**

```powershell
powershell -ExecutionPolicy Bypass -File .\run_shot4_linux.ps1 -Tool valgrind   # leak: "definitely lost" vs "All heap blocks were freed"
powershell -ExecutionPolicy Bypass -File .\run_shot4_linux.ps1 -Tool tsan       # "data race" + "lock-order-inversion" vs no warnings
```

These need WSL Ubuntu, which is not installed on this PC yet. Install it from an administrator PowerShell with `wsl --install -d Ubuntu --no-launch`, reboot, start Ubuntu once to create a user, then run `sudo apt update && sudo apt install -y build-essential cmake ninja-build valgrind` inside it. The same layout as image 2 opens, with the buggy build on the left and the fixed build on the right; the left one is the "red report / 0 errors" image from PROJECTS.md. The full Linux log set comes from `wsl -d Ubuntu -- bash crash-clinic/scripts/run_linux_checks.sh`, which writes `crash-clinic/reports/linux/`.
