// v1 - step 1: replace std::regex with a hand-written parser.
// The profile of v0 shows most of the time inside std::regex. Everything else
// (getline, std::map, full sort) is unchanged so the effect of this one
// change can be measured on its own.

#include "line_parser.hpp"
#include "logstat.hpp"

#include <fstream>
#include <map>
#include <stdexcept>

namespace logstat {

Report analyze_v1_manual_parse(const std::string& path) {
    std::ifstream in(path);
    if (!in) throw std::runtime_error("cannot open " + path);

    std::map<std::string, RouteAccumulator, std::less<>> routes;
    Report report;
    std::string line;
    std::string route;  // reused buffer: no allocation per line once it has grown
    ParsedLine parsed;
    while (std::getline(in, line)) {
        ++report.lines;
        if (!parse_line(line, parsed)) {
            ++report.malformed;
            continue;
        }
        route.assign(parsed.method);
        route += ' ';
        append_route(parsed.target, route);

        auto it = routes.find(route);
        if (it == routes.end()) it = routes.emplace(route, RouteAccumulator{}).first;
        it->second.add(parsed.status, parsed.bytes, parsed.latency_us);
    }

    for (const auto& [name, acc] : routes) report.routes.push_back(summarize_by_sorting(name, acc));
    sort_routes(report.routes);
    return report;
}

}  // namespace logstat
