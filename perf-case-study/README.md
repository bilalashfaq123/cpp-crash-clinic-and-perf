# C++ performance case study: log analysis over 100x faster, same output

`logstat` reads a web server access log and reports, for each route, the request count, the 5xx error rate and the mean, p50, p95 and p99 latency. On a 1,000,000-line (95 MB) log, three profiled steps make it **107x to 126x faster** (three measured sessions on the same machine; the median of each session is below), and every version produces bit-identical results, checked with a digest of the full report.

![Run time per version](results/benchmark_chart.png)

Session 1 (23 Nov 2026), the one the chart shows:

| Version | Change | Median | Speed-up |
|---|---|---|---|
| v0 | original: `std::regex`, `std::getline`, `std::map`, full sort per route | 22,778 ms | 1x |
| v1 | hand-written parser instead of `std::regex` | 1,985 ms | 11.5x |
| v2 | read the file in one call and scan lines in place, plus hash map and `nth_element` | 463 ms | 49.3x |
| v3 | v2 split across 8 threads, one hash map per thread, merged at the end | 181 ms | 126.1x |

Measured on an Intel Xeon E3-1240 V2 (4 cores / 8 threads, 3.4 GHz), 8 GB RAM, Windows 10 Pro, MSVC 19.44 Release `/O2` x64. Median of 5 timed runs per version after one warm-up run, file in the OS cache, wall-clock time of the whole analysis including the file read. Raw numbers: [runs.csv](results/runs.csv), [summary.csv](results/summary.csv), [hardware.txt](results/hardware.txt). All three sessions on the same machine ([sessions.csv](results/sessions.csv)), with the same output digest `c58832738bfc8712` each time:

| Session | v0 median | v3 median | Speed-up |
|---|---|---|---|
| 1, 23 Nov 2026 (table and chart above) | 22,778 ms | 181 ms | 126.1x |
| 2, 28 Nov 2026, clean build | 20,297 ms | 172 ms | 117.8x |
| 3, 29 Nov 2026, independent re-run | 16,330 ms | 153 ms | 106.7x |

Absolute times vary a lot between sessions on this desktop machine: v0 by 28% (16.3 to 22.8 s), v3 by 15%. Within a session, runs are close; see runs.csv. That is why the headline is "over 100x" and not the best session's 126x.

## How each step was chosen

Each step fixes the biggest item in a profile of the previous version. Profiling used two tools: on Windows, `logstat --profile`, a small sampling profiler built into the program (`src/sampling_profiler_win.cpp`), which every ~2 ms suspends the main thread, walks its stack with the x64 unwind tables and names the frames from the PDB; on Linux (WSL), Valgrind callgrind (`scripts/profile_linux.sh`, output in `results/linux_profile_v*.txt`). `perf` is not available under WSL.

1. **v0 profile** ([profile_v0.txt](results/profile_v0.txt)): 84% of samples are inside `std::regex`: `regex_match` on each line (64%) and `regex_replace` for the route pattern (20%). The engine copies its match state as it goes (`_Tgt_state_t`, 27%), so `operator new` alone takes 28%. Fix: a hand-written parser (`src/line_parser.hpp`) that accepts exactly the same lines as the regex, with no allocation.
2. **v1 profile** ([profile_v1.txt](results/profile_v1.txt)): 71% in `std::getline`, mostly `streambuf::snextc`, which hands over the file one character at a time. Fix: one `fread` of the whole file and a `memchr` line scan (`src/file_buffer.hpp`). The route lookup moves to `std::unordered_map`, and the percentiles use `nth_element` instead of a full sort.
3. **v2 profile** ([profile_v2.txt](results/profile_v2.txt)): no single hotspot is left (parsing 46%, route normalisation 22%, file read 7%). The remaining work is spread evenly, so it is split across threads at line boundaries, with no locks while parsing.

## Build and run

Visual Studio 2022 Build Tools, CMake 3.20+ and Ninja. From a Developer PowerShell:

```powershell
cmake -S . -B build\win-release -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=cl
cmake --build build\win-release
build\win-release\gen_logs.exe data\access_1000000.log 1000000 42      # deterministic test log
build\win-release\logstat.exe data\access_1000000.log --variant v0 --profile
build\win-release\logstat.exe data\access_1000000.log --variant v3
```

The whole measurement (build, test log, 5 runs per version, profiles), then the chart:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\bench.ps1 -Runs 5 -Lines 1000000
..\.venv\Scripts\python.exe scripts\make_chart.py       # needs matplotlib
```

On Linux or WSL, `bash scripts/profile_linux.sh` profiles v0 and v1 with `perf`, or with Valgrind callgrind where perf is not available (as on WSL).

## Files

```
src/v0_baseline.cpp .. v3_parallel.cpp   the four versions, one file each
src/line_parser.hpp                      hand-written parser shared by v1-v3
src/report.cpp                           percentiles, report printing, digest
src/gen_logs.cpp                         test log generator (fixed seed, identical on every platform)
scripts/bench.ps1, make_chart.py         measurement and chart
results/                                 measured numbers, profiles, chart
```
