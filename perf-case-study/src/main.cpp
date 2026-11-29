// logstat: per-route request count, 5xx rate and latency percentiles for a
// web access log.
//
//   logstat <access.log> [--variant v0|v1|v2|v3] [--threads N] [--top N] [--profile]
//
// The last line is machine readable for the benchmark script:
//   variant=v3 threads=8 elapsed_ms=123.4 digest=0123456789abcdef

#include "logstat.hpp"
#include "sampling_profiler.hpp"

#include <algorithm>
#include <chrono>
#include <cinttypes>
#include <cstdio>
#include <cstring>
#include <exception>
#include <string>
#include <thread>

namespace {

int usage() {
    std::fprintf(stderr,
                 "usage: logstat <access.log> [--variant v0|v1|v2|v3] [--threads N] [--top N] [--profile]\n"
                 "  v0  baseline: std::regex + getline + std::map + full sort\n"
                 "  v1  hand-written parser\n"
                 "  v2  whole-file read + hash map + nth_element\n"
                 "  v3  v2 split across threads (default: all hardware threads)\n");
    return 2;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc < 2) return usage();
    const std::string path = argv[1];
    std::string variant = "v3";
    unsigned threads = std::max(1u, std::thread::hardware_concurrency());
    std::size_t top = 12;
    bool profile = false;

    for (int i = 2; i < argc; ++i) {
        const std::string arg = argv[i];
        const bool has_value = i + 1 < argc;
        if (arg == "--variant" && has_value) variant = argv[++i];
        else if (arg == "--threads" && has_value) threads = static_cast<unsigned>(std::stoul(argv[++i]));
        else if (arg == "--top" && has_value) top = std::stoul(argv[++i]);
        else if (arg == "--profile") profile = true;
        else return usage();
    }

    try {
        logstat::SamplingProfiler profiler;
        if (profile) profiler.start();

        const auto started = std::chrono::steady_clock::now();
        logstat::Report report;
        if (variant == "v0") report = logstat::analyze_v0_baseline(path);
        else if (variant == "v1") report = logstat::analyze_v1_manual_parse(path);
        else if (variant == "v2") report = logstat::analyze_v2_bulk_read_hash(path);
        else if (variant == "v3") report = logstat::analyze_v3_parallel(path, threads);
        else return usage();
        const std::chrono::duration<double, std::milli> elapsed = std::chrono::steady_clock::now() - started;

        if (profile) profiler.stop();

        logstat::print_report(report, top, stdout);
        if (profile) profiler.print(stdout, 15);
        std::printf("\nvariant=%s threads=%u elapsed_ms=%.1f digest=%016" PRIx64 "\n", variant.c_str(),
                    variant == "v3" ? threads : 1u, elapsed.count(), logstat::digest(report));
    } catch (const std::exception& e) {
        std::fprintf(stderr, "error: %s\n", e.what());
        return 1;
    }
    return 0;
}
