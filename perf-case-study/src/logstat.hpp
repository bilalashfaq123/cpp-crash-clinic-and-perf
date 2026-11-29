#pragma once

#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace logstat {

// Totals for one route while the log is being read.
struct RouteAccumulator {
    std::int64_t requests = 0;
    std::int64_t server_errors = 0;  // 5xx
    std::int64_t bytes = 0;
    std::vector<std::int64_t> latencies_us;

    void add(int status, std::int64_t response_bytes, std::int64_t latency_us) {
        ++requests;
        if (status >= 500) ++server_errors;
        bytes += response_bytes;
        latencies_us.push_back(latency_us);
    }
};

// Final numbers for one route ("GET /api/v1/orders/{id}").
struct RouteSummary {
    std::string route;
    std::int64_t requests = 0;
    std::int64_t server_errors = 0;
    std::int64_t bytes = 0;
    std::int64_t mean_us = 0;
    std::int64_t p50_us = 0;
    std::int64_t p95_us = 0;
    std::int64_t p99_us = 0;
};

struct Report {
    std::int64_t lines = 0;
    std::int64_t malformed = 0;
    std::vector<RouteSummary> routes;  // most requests first, then by name
};

// Percentiles use the nearest-rank method on integer microseconds, so every
// version produces bit-identical output.
RouteSummary summarize_by_sorting(const std::string& route, const RouteAccumulator& acc);
RouteSummary summarize_by_selection(const std::string& route, RouteAccumulator& acc);
void sort_routes(std::vector<RouteSummary>& routes);

void print_report(const Report& report, std::size_t top, std::FILE* out);
std::uint64_t digest(const Report& report);

// The four versions of the same analysis.
Report analyze_v0_baseline(const std::string& path);
Report analyze_v1_manual_parse(const std::string& path);
Report analyze_v2_bulk_read_hash(const std::string& path);
Report analyze_v3_parallel(const std::string& path, unsigned threads);

}  // namespace logstat
