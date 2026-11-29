#include "sampling_profiler.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
// windows.h must come first
#include <dbghelp.h>
#include <timeapi.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstring>
#include <map>
#include <set>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

namespace logstat {
namespace {

constexpr std::size_t kMaxFrames = 256;  // std::regex matching recurses deeply

// Walks the stack of a suspended thread with the x64 unwind tables.
// Must not allocate: the suspended thread may hold the heap lock.
std::size_t capture_stack(HANDLE thread, DWORD64* pcs, std::size_t max) {
    CONTEXT ctx{};
    ctx.ContextFlags = CONTEXT_FULL;
    if (!GetThreadContext(thread, &ctx)) return 0;
    std::size_t n = 0;
    while (n < max && ctx.Rip) {
        pcs[n++] = ctx.Rip;
        DWORD64 image_base = 0;
        PRUNTIME_FUNCTION fn = RtlLookupFunctionEntry(ctx.Rip, &image_base, nullptr);
        if (!fn) {  // leaf function: the return address is on top of the stack
            ctx.Rip = *reinterpret_cast<const DWORD64*>(ctx.Rsp);
            ctx.Rsp += 8;
        } else {
            void* handler_data = nullptr;
            DWORD64 establisher_frame = 0;
            RtlVirtualUnwind(UNW_FLAG_NHANDLER, image_base, ctx.Rip, fn, &ctx, &handler_data,
                             &establisher_frame, nullptr);
        }
    }
    return n;
}

bool is_startup_frame(const std::string& name) {
    static const std::set<std::string> hidden = {
        "invoke_main", "__scrt_common_main_seh", "__scrt_common_main", "mainCRTStartup",
        "BaseThreadInitThunk", "RtlUserThreadStart"};
    const std::size_t bang = name.find('!');  // "ntdll!RtlUserThreadStart"
    return hidden.count(bang == std::string::npos ? name : name.substr(bang + 1)) != 0;
}

// "std::_Matcher<a,b<c>>::_Match_pat" -> "std::_Matcher<...>::_Match_pat".
// Instantiations of one template are counted together.
std::string collapse_templates(const std::string& name) {
    std::string out;
    int depth = 0;
    auto after_operator = [&out] {
        const auto ends_with = [&out](const char* s) {
            const std::size_t n = std::strlen(s);
            return out.size() >= n && out.compare(out.size() - n, n, s) == 0;
        };
        return ends_with("operator") || ends_with("operator<") || ends_with("operator-");
    };
    for (char c : name) {
        if (depth == 0 && (c == '<' || c == '>') && after_operator()) {
            out += c;  // operator<, operator<<, operator->
        } else if (c == '<') {
            if (depth++ == 0) out += "<...>";
        } else if (c == '>') {
            if (depth > 0) --depth;
            else out += c;
        } else if (depth == 0) {
            out += c;
        }
    }
    return out;
}

std::string shorten(std::string name, std::size_t width) {
    if (name.size() > width) name = name.substr(0, width - 3) + "...";
    return name;
}

}  // namespace

struct SamplingProfiler::Impl {
    HANDLE target = nullptr;
    std::thread sampler;
    std::atomic<bool> running{false};
    std::vector<std::vector<DWORD64>> stacks;
    std::chrono::steady_clock::time_point started;
    double elapsed_ms = 0;
};

SamplingProfiler::SamplingProfiler() : impl_(std::make_unique<Impl>()) {}

SamplingProfiler::~SamplingProfiler() {
    stop();
}

void SamplingProfiler::start() {
    if (impl_->running) return;
    DuplicateHandle(GetCurrentProcess(), GetCurrentThread(), GetCurrentProcess(), &impl_->target,
                    THREAD_SUSPEND_RESUME | THREAD_GET_CONTEXT | THREAD_QUERY_INFORMATION, FALSE, 0);
    impl_->running = true;
    impl_->started = std::chrono::steady_clock::now();
    impl_->sampler = std::thread([impl = impl_.get()] {
        timeBeginPeriod(1);
        std::array<DWORD64, kMaxFrames> pcs{};
        while (impl->running) {
            Sleep(1);
            if (SuspendThread(impl->target) == static_cast<DWORD>(-1)) break;
            const std::size_t n = capture_stack(impl->target, pcs.data(), pcs.size());
            ResumeThread(impl->target);
            if (n) impl->stacks.emplace_back(pcs.begin(), pcs.begin() + static_cast<std::ptrdiff_t>(n));
        }
        timeEndPeriod(1);
    });
}

void SamplingProfiler::stop() {
    if (!impl_->running) return;
    impl_->running = false;
    impl_->sampler.join();
    impl_->elapsed_ms =
        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - impl_->started).count();
    CloseHandle(impl_->target);
    impl_->target = nullptr;
}

void SamplingProfiler::print(std::FILE* out, std::size_t top) const {
    HANDLE process = GetCurrentProcess();
    SymSetOptions(SYMOPT_UNDNAME | SYMOPT_DEFERRED_LOADS);
    SymInitialize(process, nullptr, TRUE);

    std::unordered_map<DWORD64, std::string> cache;
    auto name_of = [&](DWORD64 addr) -> const std::string& {
        auto it = cache.find(addr);
        if (it != cache.end()) return it->second;
        alignas(SYMBOL_INFO) char buffer[sizeof(SYMBOL_INFO) + MAX_SYM_NAME];
        auto* sym = reinterpret_cast<SYMBOL_INFO*>(buffer);
        sym->SizeOfStruct = sizeof(SYMBOL_INFO);
        sym->MaxNameLen = MAX_SYM_NAME;
        DWORD64 displacement = 0;
        IMAGEHLP_MODULE64 module{};
        module.SizeOfStruct = sizeof module;
        const bool have_module = SymGetModuleInfo64(process, addr, &module) != FALSE;
        const std::string module_name = have_module ? std::string(module.ModuleName) : "?";

        std::string name;
        if (!SymFromAddr(process, addr, &displacement, sym)) {
            name = module_name + "!<unknown>";
        } else if (have_module && module.SymType == SymExport) {
            // System DLL without a PDB: only exported names are known, so a
            // far-away "nearest export" would be a wrong name.
            name = module_name + "!" + (displacement < 0x1000 ? sym->Name : std::string("<internal>"));
        } else {
            name = collapse_templates(sym->Name);
        }
        return cache.emplace(addr, std::move(name)).first->second;
    };

    std::map<std::string, std::size_t> self, inclusive;
    for (const auto& stack : impl_->stacks) {
        std::set<std::string> seen;  // count recursive functions once per sample
        for (std::size_t i = 0; i < stack.size(); ++i) {
            // Frames above the top are return addresses; step back into the call.
            const std::string& name = name_of(i == 0 ? stack[i] : stack[i] - 1);
            if (i == 0) ++self[name];
            if (seen.insert(name).second) ++inclusive[name];
        }
    }
    SymCleanup(process);

    const double total = static_cast<double>(impl_->stacks.size());
    auto print_table = [&](const char* title, const std::map<std::string, std::size_t>& counts) {
        std::vector<std::pair<std::string, std::size_t>> rows;
        for (const auto& [name, n] : counts)
            if (!is_startup_frame(name)) rows.emplace_back(name, n);
        std::sort(rows.begin(), rows.end(), [](const auto& a, const auto& b) { return a.second > b.second; });
        std::fprintf(out, "\n%s\n%8s %7s  %s\n", title, "samples", "share", "function");
        for (std::size_t i = 0; i < std::min(top, rows.size()); ++i)
            std::fprintf(out, "%8zu %6.1f%%  %s\n", rows[i].second, 100.0 * static_cast<double>(rows[i].second) / total,
                         shorten(rows[i].first, 110).c_str());
    };

    std::fprintf(out, "\n=== sampling profile: %zu samples of the main thread, one every %.1f ms ===\n",
                 impl_->stacks.size(), total > 0 ? impl_->elapsed_ms / total : 0.0);
    print_table("Inclusive (time in the function and everything it calls)", inclusive);
    print_table("Self (time in the function's own code)", self);
    std::fprintf(out, "\nNames shown as module!name come from DLL exports (no PDB) and are approximate.\n");
}

}  // namespace logstat
