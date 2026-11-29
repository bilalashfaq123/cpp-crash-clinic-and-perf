# C++ debugging and optimisation: two worked examples

| Project | Result |
|---|---|
| [crash-clinic/](crash-clinic/README.md) | Six planted bugs (heap overflow, use-after-free, leak, data race, deadlock, signed overflow), shown with AddressSanitizer, UBSan, the CRT debug heap and repeated-run hang/race counts, fixed, and re-checked clean. Valgrind and ThreadSanitizer runs are scripted for Linux/WSL |
| [perf-case-study/](perf-case-study/README.md) | A log-analysis program made 126x faster in three profiled steps (22.78 s to 181 ms), with identical output |

Both build with CMake and Ninja (MSVC on Windows, GCC on Linux). Measured numbers only, with the hardware named next to them.

- `tools/` shared PowerShell helpers (load the MSVC environment, open screenshot windows)
- `run_shot2.ps1`, `run_shot3.ps1`, `run_video.ps1` reproduce the gallery images and video; see [SCREENSHOTS.md](SCREENSHOTS.md)
