#include "logstat.hpp"

#include <algorithm>
#include <numeric>

namespace logstat {
namespace {

// Nearest-rank percentile: the ceil(n * pct / 100)-th smallest value.
std::size_t rank_index(std::size_t n, std::size_t pct) { return (n * pct + 99) / 100 - 1; }

RouteSummary base_summary(const std::string& route, const RouteAccumulator& acc) {
    RouteSummary s;
    s.route = route;
    s.requests = acc.requests;
    s.server_errors = acc.server_errors;
    s.bytes = acc.bytes;
    const std::int64_t sum =
        std::accumulate(acc.latencies_us.begin(), acc.latencies_us.end(), std::int64_t{0});
    s.mean_us = acc.requests ? sum / acc.requests : 0;
    return s;
}

std::string with_commas(std::int64_t v) {
    std::string s = std::to_string(v);
    for (int i = static_cast<int>(s.size()) - 3; i > 0; i -= 3) s.insert(static_cast<std::size_t>(i), ",");
    return s;
}

}  // namespace

RouteSummary summarize_by_sorting(const std::string& route, const RouteAccumulator& acc) {
    RouteSummary s = base_summary(route, acc);
    std::vector<std::int64_t> sorted = acc.latencies_us;
    std::sort(sorted.begin(), sorted.end());
    if (!sorted.empty()) {
        s.p50_us = sorted[rank_index(sorted.size(), 50)];
        s.p95_us = sorted[rank_index(sorted.size(), 95)];
        s.p99_us = sorted[rank_index(sorted.size(), 99)];
    }
    return s;
}

RouteSummary summarize_by_selection(const std::string& route, RouteAccumulator& acc) {
    RouteSummary s = base_summary(route, acc);
    auto& v = acc.latencies_us;
    if (!v.empty()) {
        // Each nth_element partitions the range, so the next search only has
        // to look at the part above the previous percentile.
        auto p50 = v.begin() + static_cast<std::ptrdiff_t>(rank_index(v.size(), 50));
        auto p95 = v.begin() + static_cast<std::ptrdiff_t>(rank_index(v.size(), 95));
        auto p99 = v.begin() + static_cast<std::ptrdiff_t>(rank_index(v.size(), 99));
        std::nth_element(v.begin(), p50, v.end());
        std::nth_element(p50, p95, v.end());
        std::nth_element(p95, p99, v.end());
        s.p50_us = *p50;
        s.p95_us = *p95;
        s.p99_us = *p99;
    }
    return s;
}

void sort_routes(std::vector<RouteSummary>& routes) {
    std::sort(routes.begin(), routes.end(), [](const RouteSummary& a, const RouteSummary& b) {
        return a.requests != b.requests ? a.requests > b.requests : a.route < b.route;
    });
}

void print_report(const Report& report, std::size_t top, std::FILE* out) {
    std::fprintf(out, "lines %s   malformed %s   routes %zu\n\n", with_commas(report.lines).c_str(),
                 with_commas(report.malformed).c_str(), report.routes.size());
    std::fprintf(out, "%-36s %10s %6s %9s %9s %9s %9s\n", "ROUTE", "REQUESTS", "5XX%", "MEAN ms",
                 "P50 ms", "P95 ms", "P99 ms");
    const std::size_t n = std::min(top, report.routes.size());
    for (std::size_t i = 0; i < n; ++i) {
        const RouteSummary& r = report.routes[i];
        std::fprintf(out, "%-36s %10s %6.2f %9.3f %9.3f %9.3f %9.3f\n", r.route.c_str(),
                     with_commas(r.requests).c_str(),
                     r.requests ? 100.0 * static_cast<double>(r.server_errors) / static_cast<double>(r.requests) : 0.0,
                     static_cast<double>(r.mean_us) / 1000.0, static_cast<double>(r.p50_us) / 1000.0,
                     static_cast<double>(r.p95_us) / 1000.0, static_cast<double>(r.p99_us) / 1000.0);
    }
    if (n < report.routes.size()) std::fprintf(out, "... %zu more routes\n", report.routes.size() - n);
}

std::uint64_t digest(const Report& report) {
    // FNV-1a over every field, so two versions match only if all output matches.
    std::uint64_t h = 1469598103934665603ull;
    auto mix = [&h](const void* data, std::size_t size) {
        const auto* p = static_cast<const unsigned char*>(data);
        for (std::size_t i = 0; i < size; ++i) h = (h ^ p[i]) * 1099511628211ull;
    };
    mix(&report.lines, sizeof report.lines);
    mix(&report.malformed, sizeof report.malformed);
    for (const RouteSummary& r : report.routes) {
        mix(r.route.data(), r.route.size());
        for (std::int64_t v : {r.requests, r.server_errors, r.bytes, r.mean_us, r.p50_us, r.p95_us, r.p99_us})
            mix(&v, sizeof v);
    }
    return h;
}

}  // namespace logstat
