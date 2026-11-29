#pragma once
// Whole-file read and an in-place line scanner (used by v2 and v3).

#include <cstdio>
#include <cstring>
#include <filesystem>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>

namespace logstat {

inline std::string read_whole_file(const std::string& path) {
    std::unique_ptr<std::FILE, int (*)(std::FILE*)> f(std::fopen(path.c_str(), "rb"), &std::fclose);
    if (!f) throw std::runtime_error("cannot open " + path);
    std::string data(static_cast<std::size_t>(std::filesystem::file_size(path)), '\0');
    if (std::fread(data.data(), 1, data.size(), f.get()) != data.size())
        throw std::runtime_error("short read on " + path);
    return data;
}

// Calls fn(line) for every line in [begin, end), without the "\n" or "\r\n".
// Same line count as std::getline: a final line without "\n" still counts.
template <class Fn>
void for_each_line(const char* begin, const char* end, Fn&& fn) {
    while (begin < end) {
        const char* nl = static_cast<const char*>(std::memchr(begin, '\n', static_cast<std::size_t>(end - begin)));
        const char* line_end = nl ? nl : end;
        const char* trimmed = (line_end > begin && line_end[-1] == '\r') ? line_end - 1 : line_end;
        fn(std::string_view(begin, static_cast<std::size_t>(trimmed - begin)));
        begin = nl ? nl + 1 : end;
    }
}

}  // namespace logstat
