// v3 - step 3: split the buffer into one chunk per thread (cut at line
// boundaries), let each thread fill its own hash map with no locking, then
// merge the maps and compute the per-route summaries in parallel.

#include "file_buffer.hpp"
#include "line_parser.hpp"
#include "logstat.hpp"

#include <algorithm>
#include <atomic>
#include <cstring>
#include <thread>
#include <unordered_map>

namespace logstat {
namespace {

struct Partial {
    std::unordered_map<std::string, RouteAccumulator> routes;
    std::int64_t lines = 0;
    std::int64_t malformed = 0;
};

void scan_chunk(const char* begin, const char* end, Partial& out) {
    std::string route;
    ParsedLine parsed;
    out.routes.reserve(64);
    for_each_line(begin, end, [&](std::string_view line) {
        ++out.lines;
        if (!parse_line(line, parsed)) {
            ++out.malformed;
            return;
        }
        route.assign(parsed.method);
        route += ' ';
        append_route(parsed.target, route);
        out.routes[route].add(parsed.status, parsed.bytes, parsed.latency_us);
    });
}

}  // namespace

Report analyze_v3_parallel(const std::string& path, unsigned threads) {
    const std::string data = read_whole_file(path);
    threads = std::max(1u, threads);

    // Chunk boundaries: start just after a '\n' so no line is split.
    std::vector<const char*> cuts{data.data()};
    const char* const end = data.data() + data.size();
    for (unsigned t = 1; t < threads; ++t) {
        const char* guess = data.data() + data.size() * t / threads;
        guess = std::max(guess, cuts.back());
        const char* nl = static_cast<const char*>(std::memchr(guess, '\n', static_cast<std::size_t>(end - guess)));
        cuts.push_back(nl ? nl + 1 : end);
    }
    cuts.push_back(end);

    std::vector<Partial> partials(threads);
    {
        std::vector<std::thread> pool;
        for (unsigned t = 0; t < threads; ++t)
            pool.emplace_back(scan_chunk, cuts[t], cuts[t + 1], std::ref(partials[t]));
        for (auto& th : pool) th.join();
    }

    // Merge into the first partial. Latency order does not matter: the
    // percentiles are order-independent.
    Partial& merged = partials.front();
    for (std::size_t t = 1; t < partials.size(); ++t) {
        merged.lines += partials[t].lines;
        merged.malformed += partials[t].malformed;
        for (auto& [name, acc] : partials[t].routes) {
            RouteAccumulator& into = merged.routes[name];
            into.requests += acc.requests;
            into.server_errors += acc.server_errors;
            into.bytes += acc.bytes;
            into.latencies_us.insert(into.latencies_us.end(), acc.latencies_us.begin(), acc.latencies_us.end());
        }
    }

    Report report;
    report.lines = merged.lines;
    report.malformed = merged.malformed;

    std::vector<std::pair<const std::string, RouteAccumulator>*> items;
    for (auto& item : merged.routes) items.push_back(&item);
    report.routes.resize(items.size());
    std::atomic<std::size_t> next{0};
    {
        std::vector<std::thread> pool;
        for (unsigned t = 0; t < threads; ++t)
            pool.emplace_back([&] {
                for (std::size_t i = next++; i < items.size(); i = next++)
                    report.routes[i] = summarize_by_selection(items[i]->first, items[i]->second);
            });
        for (auto& th : pool) th.join();
    }
    sort_routes(report.routes);
    return report;
}

}  // namespace logstat
