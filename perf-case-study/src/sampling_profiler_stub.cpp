#include "sampling_profiler.hpp"

namespace logstat {

struct SamplingProfiler::Impl {};

SamplingProfiler::SamplingProfiler() = default;
SamplingProfiler::~SamplingProfiler() = default;
void SamplingProfiler::start() {}
void SamplingProfiler::stop() {}
void SamplingProfiler::print(std::FILE* out, std::size_t) const {
    std::fprintf(out, "\n(--profile is Windows only; on Linux run: perf record -g ./logstat ...)\n");
}

}  // namespace logstat
