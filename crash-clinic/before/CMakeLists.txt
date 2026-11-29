add_executable(ledger_before
  src/main.cpp
  src/ledger.cpp
  src/legacy_export.cpp
  src/report.cpp
  src/history.cpp
  src/transfer_engine.cpp
)
clinic_configure(ledger_before "before")
