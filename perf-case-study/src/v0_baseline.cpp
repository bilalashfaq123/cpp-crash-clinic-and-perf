// v0 - the original code. Correct and easy to read, and typical of what a
// client sends: std::getline, std::regex for parsing and for the route
// pattern, std::map keyed by a fresh std::string, and a full sort per route.

#include "logstat.hpp"

#include <cmath>
#include <fstream>
#include <map>
#include <regex>
#include <stdexcept>

namespace logstat {

Report analyze_v0_baseline(const std::string& path) {
    std::ifstream in(path);
    if (!in) throw std::runtime_error("cannot open " + path);

    // ip - - [timestamp] "METHOD target PROTOCOL" status bytes latency_ms
    const std::regex line_re(
        R"re(^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+) (\S+)" (\d{3}) (\d+) (\d+\.\d{1,3})$)re");
    const std::regex numeric_segment(R"(/\d+(?=/|$))");

    std::map<std::string, RouteAccumulator> routes;
    Report report;
    std::string line;
    while (std::getline(in, line)) {
        ++report.lines;
        std::smatch m;
        if (!std::regex_match(line, m, line_re)) {
            ++report.malformed;
            continue;
        }
        const std::string target = m[4].str();
        const std::string path_only = target.substr(0, target.find('?'));
        const std::string route = m[3].str() + " " + std::regex_replace(path_only, numeric_segment, "/{id}");

        const int status = std::stoi(m[6].str());
        const long long bytes = std::stoll(m[7].str());
        const long long latency_us = std::llround(std::stod(m[8].str()) * 1000.0);
        routes[route].add(status, bytes, latency_us);
    }

    for (const auto& [route, acc] : routes) report.routes.push_back(summarize_by_sorting(route, acc));
    sort_routes(report.routes);
    return report;
}

}  // namespace logstat
