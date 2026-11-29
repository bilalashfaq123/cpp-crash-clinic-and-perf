// ledger: a small account-ledger tool.
//
//   ledger import   <accounts.csv>
//   ledger report   <accounts.csv>
//   ledger history  <accounts.csv> <transfers.csv>
//   ledger transfer <accounts.csv> <transfers.csv> [--threads N] [--repeat N]

#include "ledger.hpp"

#include <cstdio>
#include <exception>
#include <string>

#if defined(LEDGER_CRT_LEAK_CHECK) && defined(_MSC_VER) && defined(_DEBUG)
#include <crtdbg.h>
// MSVC Debug builds: list every heap block still allocated at exit, on stderr.
static void enable_crt_leak_report() {
    _CrtSetDbgFlag(_CRTDBG_ALLOC_MEM_DF | _CRTDBG_LEAK_CHECK_DF);
    for (int type : {_CRT_WARN, _CRT_ERROR, _CRT_ASSERT}) {
        _CrtSetReportMode(type, _CRTDBG_MODE_FILE);
        _CrtSetReportFile(type, _CRTDBG_FILE_STDERR);
    }
}
#else
static void enable_crt_leak_report() {}
#endif

static int usage() {
    std::fprintf(stderr,
                 "ledger (%s build)\n"
                 "usage:\n"
                 "  ledger import   <accounts.csv>\n"
                 "  ledger report   <accounts.csv>\n"
                 "  ledger history  <accounts.csv> <transfers.csv>\n"
                 "  ledger transfer <accounts.csv> <transfers.csv> [--threads N] [--repeat N]\n",
                 LEDGER_VARIANT);
    return 2;
}

int main(int argc, char** argv) {
    enable_crt_leak_report();
    if (argc < 3) return usage();

    const std::string command = argv[1];
    try {
        if (command == "import") return ledger::cmd_import(argv[2]);
        if (command == "report") return ledger::cmd_report(argv[2]);
        if (argc < 4) return usage();
        if (command == "history") return ledger::cmd_history(argv[2], argv[3]);
        if (command == "transfer") {
            int threads = 4;
            int repeat = 1;
            for (int i = 4; i + 1 < argc; i += 2) {
                const std::string flag = argv[i];
                if (flag == "--threads") threads = std::stoi(argv[i + 1]);
                else if (flag == "--repeat") repeat = std::stoi(argv[i + 1]);
                else return usage();
            }
            if (threads < 1 || repeat < 1) return usage();
            return ledger::cmd_transfer(argv[2], argv[3], threads, repeat);
        }
    } catch (const std::exception& e) {
        std::fprintf(stderr, "error: %s\n", e.what());
        return 1;
    }
    return usage();
}
