// gen_logs: writes a synthetic web access log for the benchmark.
//
//   gen_logs <out.log> [lines=1000000] [seed=42]
//
// Output is byte-identical on every platform for the same arguments
// (own PRNG, integer maths only). About 0.1% of lines are truncated on
// purpose, to exercise the malformed-line path.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

namespace {

struct SplitMix64 {
    std::uint64_t state;
    std::uint64_t next() {
        std::uint64_t z = (state += 0x9E3779B97F4A7C15ull);
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
        return z ^ (z >> 31);
    }
    std::uint64_t below(std::uint64_t n) { return next() % n; }
};

struct Endpoint {
    const char* method;
    const char* pattern;  // '#' is replaced by a numeric id
    const char* query;    // optional, '#' replaced by a small number
    int weight;
    int base_latency_us;
    int error_per_mille;  // 5xx responses per 1000 requests
    int bytes_min, bytes_max;
};

const std::vector<Endpoint> kEndpoints = {
    {"GET", "/api/v1/products/#", "", 300, 9000, 2, 800, 6000},
    {"GET", "/api/v1/products", "?page=#&sort=price", 140, 22000, 3, 4000, 40000},
    {"GET", "/static/js/app.js", "", 120, 1500, 0, 180000, 180000},
    {"GET", "/api/v1/users/#/orders", "", 90, 31000, 6, 1500, 25000},
    {"GET", "/api/v1/orders/#", "?expand=items", 80, 14000, 4, 900, 9000},
    {"GET", "/health", "", 80, 300, 0, 15, 15},
    {"GET", "/api/v1/search", "?q=item#", 60, 65000, 9, 2000, 30000},
    {"POST", "/api/v1/orders", "", 40, 48000, 12, 300, 1200},
    {"POST", "/api/v1/auth/login", "", 35, 120000, 5, 250, 600},
    {"GET", "/static/css/site.css", "", 30, 1200, 0, 42000, 42000},
    {"PUT", "/api/v1/users/#", "", 12, 26000, 7, 200, 900},
    {"DELETE", "/api/v1/cart/#/items/#", "", 8, 11000, 15, 0, 0},
    {"GET", "/api/v1/orders/#/invoice.pdf", "", 5, 210000, 20, 50000, 400000},
};

const char* const kMonths[] = {"Jan", "Feb", "Mar", "Apr", "May", "Jun",
                               "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"};

std::string fill(const char* pattern, SplitMix64& rng, std::uint64_t max_id) {
    std::string out;
    for (const char* p = pattern; *p; ++p) {
        if (*p == '#') out += std::to_string(1 + rng.below(max_id));
        else out += *p;
    }
    return out;
}

// Long-tailed latency: base * (0.5 .. 1.5) and an occasional slow request.
std::int64_t latency_us(const Endpoint& e, SplitMix64& rng) {
    std::int64_t us = e.base_latency_us / 2 + static_cast<std::int64_t>(rng.below(static_cast<std::uint64_t>(e.base_latency_us) + 1));
    const std::uint64_t roll = rng.below(1000);
    if (roll < 50) us *= 3;   // 5% slow
    if (roll < 8) us *= 4;    // 0.8% very slow
    return us + 1;
}

}  // namespace

int main(int argc, char** argv) {
    if (argc < 2) {
        std::fprintf(stderr, "usage: gen_logs <out.log> [lines=1000000] [seed=42]\n");
        return 2;
    }
    const long long lines = argc > 2 ? std::atoll(argv[2]) : 1000000;
    SplitMix64 rng{argc > 3 ? std::strtoull(argv[3], nullptr, 10) : 42ull};

    std::FILE* out = std::fopen(argv[1], "wb");
    if (!out) {
        std::fprintf(stderr, "cannot write %s\n", argv[1]);
        return 1;
    }
    std::vector<char> buffer(1 << 20);
    std::setvbuf(out, buffer.data(), _IOFBF, buffer.size());

    int total_weight = 0;
    for (const auto& e : kEndpoints) total_weight += e.weight;

    std::int64_t clock_ms = 0;  // 1 Nov 2026 00:00:00 + clock_ms
    char line[512];
    for (long long i = 0; i < lines; ++i) {
        int pick = static_cast<int>(rng.below(static_cast<std::uint64_t>(total_weight)));
        const Endpoint* e = &kEndpoints.front();
        for (const auto& candidate : kEndpoints) {
            if (pick < candidate.weight) {
                e = &candidate;
                break;
            }
            pick -= candidate.weight;
        }

        clock_ms += static_cast<std::int64_t>(rng.below(60));
        const std::int64_t secs = clock_ms / 1000;
        const int day = 1 + static_cast<int>(secs / 86400) % 28;
        const int hh = static_cast<int>(secs / 3600 % 24), mm = static_cast<int>(secs / 60 % 60), ss = static_cast<int>(secs % 60);

        // Every rng call is its own statement: the order in which function
        // arguments are evaluated differs between compilers.
        const int ip1 = static_cast<int>(rng.below(4));
        const int ip2 = static_cast<int>(rng.below(256));
        const int ip3 = static_cast<int>(rng.below(256));
        std::string path = fill(e->pattern, rng, 99999);
        path += fill(e->query, rng, 50);
        int status = 200;
        const std::uint64_t roll = rng.below(1000);
        if (roll < static_cast<std::uint64_t>(e->error_per_mille)) status = roll % 2 ? 503 : 500;
        else if (roll > 985) status = 404;
        else if (std::string(e->method) == "POST") status = 201;
        const std::int64_t bytes = e->bytes_min + static_cast<std::int64_t>(rng.below(static_cast<std::uint64_t>(e->bytes_max - e->bytes_min) + 1));
        const std::int64_t lat = latency_us(*e, rng);

        int n = std::snprintf(line, sizeof line,
                              "10.%d.%d.%d - - [%02d/%s/2026:%02d:%02d:%02d +0000] \"%s %s HTTP/1.1\" %d %lld %lld.%03lld\n",
                              ip1, ip2, ip3, day, kMonths[10], hh, mm, ss, e->method,
                              path.c_str(), status, static_cast<long long>(bytes),
                              static_cast<long long>(lat / 1000), static_cast<long long>(lat % 1000));
        if (rng.below(1000) == 0) {  // truncated write, as after a crash
            n = n / 2;
            line[n++] = '\n';
        }
        std::fwrite(line, 1, static_cast<std::size_t>(n), out);
    }
    std::fclose(out);
    return 0;
}
