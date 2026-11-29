# Windows check results

Generated 2026-11-28 18:48 with Microsoft (R) C/C++ Optimizing Compiler Version 19.44.35230 for x64.

| Log | Tool | Exit code | Finding |
|---|---|---|---|
| [asan-import-before.txt](asan-import-before.txt) | MSVC /fsanitize=address | 1 | ASan heap-buffer-overflow |
| [asan-report-before.txt](asan-report-before.txt) | MSVC /fsanitize=address | 1 | ASan heap-use-after-free |
| [asan-history-before.txt](asan-history-before.txt) | MSVC /fsanitize=address | 0 | clean |
| [asan-transfer-before.txt](asan-transfer-before.txt) | MSVC /fsanitize=address | timeout | hang (deadlock) |
| [clang-ubsan-import-before.txt](clang-ubsan-import-before.txt) | clang-cl -fsanitize=address,undefined | 1 | ASan heap-buffer-overflow, UBSan signed integer overflow |
| [clang-ubsan-report-before.txt](clang-ubsan-report-before.txt) | clang-cl -fsanitize=address,undefined | 1 | ASan heap-use-after-free |
| [crt-leaks-history-before.txt](crt-leaks-history-before.txt) | MSVC Debug CRT leak report | 0 | CRT memory leaks |
| [hang-transfer-before.txt](hang-transfer-before.txt) | Release build, 20 s timeout | timeout | hang (deadlock) |
| [asan-import-after.txt](asan-import-after.txt) | MSVC /fsanitize=address | 0 | clean |
| [asan-report-after.txt](asan-report-after.txt) | MSVC /fsanitize=address | 0 | clean |
| [asan-history-after.txt](asan-history-after.txt) | MSVC /fsanitize=address | 0 | clean |
| [asan-transfer-after.txt](asan-transfer-after.txt) | MSVC /fsanitize=address | 0 | clean |
| [clang-ubsan-import-after.txt](clang-ubsan-import-after.txt) | clang-cl -fsanitize=address,undefined | 0 | clean |
| [clang-ubsan-report-after.txt](clang-ubsan-report-after.txt) | clang-cl -fsanitize=address,undefined | 0 | clean |
| [crt-leaks-history-after.txt](crt-leaks-history-after.txt) | MSVC Debug CRT leak report | 0 | clean |
| [hang-transfer-after.txt](hang-transfer-after.txt) | Release build, 20 s timeout | 0 | clean |
