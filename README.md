# C++ debugging and optimisation: two worked examples

![AddressSanitizer report on the buggy build, clean run on the fixed build](gallery/image-2-asan-before-after-1280x769.png)

| Project | Result |
|---|---|
| [crash-clinic/](crash-clinic/README.md) | Six planted bugs (heap overflow, use-after-free, leak, data race, deadlock, signed overflow), each caught with AddressSanitizer, UBSan, Valgrind, Helgrind, ThreadSanitizer or the CRT debug heap, fixed, and re-checked clean: 32 checks on Windows and Linux |
| [perf-case-study/](perf-case-study/README.md) | A log-analysis program made over 100x faster in three profiled steps (107x to 126x across 3 measured sessions), with identical output |

Both build with CMake and Ninja (MSVC and clang-cl on Windows, GCC on Linux/WSL). Measured numbers only, with the hardware named next to them.

- `gallery/` the gig gallery images (1280x769) and the demo video (`gig01-demo.mp4`, made by `make_video.ps1`, not in git)
- `run_shot2.ps1`, `run_shot3.ps1`, `run_shot4_linux.ps1`, `make_video.ps1` reproduce them; see [SCREENSHOTS.md](SCREENSHOTS.md)
- `tools/` shared PowerShell helpers (MSVC environment, screenshot windows, gallery crop, video driver)
