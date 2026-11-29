#pragma once
// A small sampling profiler for the calling thread (Windows).
//
// Every ~1 ms a helper thread suspends the profiled thread, records its call
// stack, and resumes it. print() names the addresses with DbgHelp (needs the
// PDB) and lists the functions with the most samples, inclusive and self.
// On Linux use `perf record -g` instead; there this class does nothing.

#include <cstddef>
#include <cstdio>
#include <memory>

namespace logstat {

class SamplingProfiler {
public:
    SamplingProfiler();
    ~SamplingProfiler();
    SamplingProfiler(const SamplingProfiler&) = delete;
    SamplingProfiler& operator=(const SamplingProfiler&) = delete;

    void start();  // profiles the thread that calls start()
    void stop();
    void print(std::FILE* out, std::size_t top) const;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace logstat
