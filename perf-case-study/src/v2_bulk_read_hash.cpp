// v2 - step 2: read the whole file in one call and scan the lines in place.
// After step 1 the profile is dominated by std::getline: the stream hands
// over the file one character at a time (streambuf::snextc) and appends each
// one to the line string. Two smaller changes ride along, since the loop is
// being rewritten anyway: a hash map for the route lookup (no string
// compares down a tree) and nth_element instead of a full sort for the
// percentiles.

#include "file_buffer.hpp"
#include "line_parser.hpp"
#include "logstat.hpp"

#include <cstring>
#include <unordered_map>

namespace logstat {

Report analyze_v2_bulk_read_hash(const std::string& path) {
    const std::string data = read_whole_file(path);

    std::unordered_map<std::string, RouteAccumulator> routes;
    routes.reserve(64);
    Report report;
    std::string route;
    ParsedLine parsed;

    for_each_line(data.data(), data.data() + data.size(), [&](std::string_view line) {
        ++report.lines;
        if (!parse_line(line, parsed)) {
            ++report.malformed;
            return;
        }
        route.assign(parsed.method);
        route += ' ';
        append_route(parsed.target, route);
        routes[route].add(parsed.status, parsed.bytes, parsed.latency_us);
    });

    report.routes.reserve(routes.size());
    for (auto& [name, acc] : routes) report.routes.push_back(summarize_by_selection(name, acc));
    sort_routes(report.routes);
    return report;
}

}  // namespace logstat
