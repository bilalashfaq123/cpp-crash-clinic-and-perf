# Linux check results

Generated 2026-11-29 10:04 on Ubuntu 26.04.1 LTS (WSL2) with g++ (Ubuntu 15.2.0-16ubuntu1) 15.2.0, valgrind-3.26.0.

| Log | Exit code | Finding |
|---|---|---|
| [valgrind-import-before.txt](valgrind-import-before.txt) | 99 | 1 ERROR SUMMARY: 27 errors;1 Invalid read of size 1;1 Invalid write of size 1;1 Invalid write of size 2;1 Invalid write of size 8 |
| [valgrind-report-before.txt](valgrind-report-before.txt) | 99 | 1 ERROR SUMMARY: 4 errors;1 Invalid read of size 1;3 Invalid read of size 8 |
| [valgrind-history-before.txt](valgrind-history-before.txt) | 99 | 1 ERROR SUMMARY: 2 errors;1 definitely lost: 38,400 bytes in 800 blocks |
| [helgrind-transfer-before.txt](helgrind-transfer-before.txt) | 99 | 1 ERROR SUMMARY: 374 errors;1 lock order violated |
| [tsan-transfer-before.txt](tsan-transfer-before.txt) | 124 | 2 SUMMARY: ThreadSanitizer: data race /tmp/crash-clinic/before/src/transfer_engine.cpp:71;2 SUMMARY: ThreadSanitizer: data race /tmp/crash-clinic/before/src/transfer_engine.cpp:72;29 SUMMARY: ThreadSanitizer: lock-order-inversion;1 TIMEOUT |
| [asan-import-before.txt](asan-import-before.txt) | 1 | 1 ERROR: AddressSanitizer: heap-buffer-overflow;2 UBSan signed integer overflow |
| [asan-report-before.txt](asan-report-before.txt) | 1 | 1 ERROR: AddressSanitizer: heap-use-after-free |
| [asan-history-before.txt](asan-history-before.txt) | 1 | 1 ERROR: LeakSanitizer: detected |
| [valgrind-import-after.txt](valgrind-import-after.txt) | 0 | 1 ERROR SUMMARY: 0 errors |
| [valgrind-report-after.txt](valgrind-report-after.txt) | 0 | 1 ERROR SUMMARY: 0 errors |
| [valgrind-history-after.txt](valgrind-history-after.txt) | 0 | 1 ERROR SUMMARY: 0 errors |
| [helgrind-transfer-after.txt](helgrind-transfer-after.txt) | 0 | 1 ERROR SUMMARY: 0 errors |
| [tsan-transfer-after.txt](tsan-transfer-after.txt) | 0 | clean |
| [asan-import-after.txt](asan-import-after.txt) | 0 | clean |
| [asan-report-after.txt](asan-report-after.txt) | 0 | clean |
| [asan-history-after.txt](asan-history-after.txt) | 0 | clean |
