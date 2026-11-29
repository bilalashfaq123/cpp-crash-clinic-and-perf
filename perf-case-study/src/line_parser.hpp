#pragma once
// Hand-written parser for one access-log line, used by v1, v2 and v3.
// It accepts exactly what the v0 regular expression accepts:
//
//   ^(\S+) \S+ \S+ \[([^\]]+)\] "(\S+) (\S+) (\S+)" (\d{3}) (\d+) (\d+\.\d{1,3})$
//
// No allocation: all results are views into the line.

#include <charconv>
#include <cstdint>
#include <string>
#include <string_view>

namespace logstat {

struct ParsedLine {
    std::string_view method;
    std::string_view target;  // path plus optional "?query"
    int status = 0;
    std::int64_t bytes = 0;
    std::int64_t latency_us = 0;
};

namespace detail {

inline bool is_space(char c) { return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v'; }
inline bool is_digit(char c) { return c >= '0' && c <= '9'; }

class Cursor {
public:
    explicit Cursor(std::string_view s) : s_(s) {}

    bool literal(char c) {
        if (i_ < s_.size() && s_[i_] == c) {
            ++i_;
            return true;
        }
        return false;
    }
    // One or more non-space characters.
    bool token(std::string_view& out) { return run(out, [](char c) { return !is_space(c); }); }
    // One or more characters other than `stop`.
    bool until(char stop, std::string_view& out) { return run(out, [stop](char c) { return c != stop; }); }
    bool digits(std::string_view& out) { return run(out, is_digit); }
    bool at_end() const { return i_ == s_.size(); }

private:
    template <class Pred>
    bool run(std::string_view& out, Pred pred) {
        const std::size_t begin = i_;
        while (i_ < s_.size() && pred(s_[i_])) ++i_;
        out = s_.substr(begin, i_ - begin);
        return i_ > begin;
    }

    std::string_view s_;
    std::size_t i_ = 0;
};

template <class T>
bool to_int(std::string_view s, T& out) {
    auto [end, ec] = std::from_chars(s.data(), s.data() + s.size(), out);
    return ec == std::errc{} && end == s.data() + s.size();
}

}  // namespace detail

inline bool parse_line(std::string_view line, ParsedLine& out) {
    using namespace detail;
    Cursor c(line);
    std::string_view skip, request_tail, status, bytes, whole, frac;

    if (!(c.token(skip) && c.literal(' ') && c.token(skip) && c.literal(' ') && c.token(skip) &&
          c.literal(' ') && c.literal('[') && c.until(']', skip) && c.literal(']') && c.literal(' ') &&
          c.literal('"') && c.token(out.method) && c.literal(' ') && c.token(out.target) &&
          c.literal(' ') && c.token(request_tail)))
        return false;
    // The protocol token must end with the closing quote: `HTTP/1.1"`.
    if (request_tail.size() < 2 || request_tail.back() != '"') return false;

    if (!(c.literal(' ') && c.digits(status) && status.size() == 3 && c.literal(' ') && c.digits(bytes) &&
          c.literal(' ') && c.digits(whole) && c.literal('.') && c.digits(frac) && frac.size() <= 3 &&
          c.at_end()))
        return false;

    std::int64_t ms = 0, sub = 0;
    if (!to_int(status, out.status) || !to_int(bytes, out.bytes) || !to_int(whole, ms) || !to_int(frac, sub))
        return false;
    for (std::size_t i = frac.size(); i < 3; ++i) sub *= 10;  // "18.2" -> 200 us
    out.latency_us = ms * 1000 + sub;
    return true;
}

// "/api/v1/orders/18273?expand=items" -> "/api/v1/orders/{id}"
// Path segments made only of digits become "{id}"; the query is dropped.
inline void append_route(std::string_view target, std::string& out) {
    const std::size_t q = target.find('?');
    std::string_view path = target.substr(0, q);
    std::size_t start = 0;
    while (start < path.size()) {
        std::size_t slash = path.find('/', start + 1);
        if (slash == std::string_view::npos) slash = path.size();
        std::string_view segment = path.substr(start, slash - start);  // includes the leading '/'
        bool numeric = segment.size() > 1 && segment[0] == '/';
        for (std::size_t i = 1; numeric && i < segment.size(); ++i) numeric = detail::is_digit(segment[i]);
        if (numeric) out += "/{id}";
        else out.append(segment.data(), segment.size());
        start = slash;
    }
}

}  // namespace logstat
