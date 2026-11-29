#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace ledger {

struct Account {
    int id = 0;
    std::string owner;
    std::int64_t balance_cents = 0;
};

struct Transfer {
    int from = 0;
    int to = 0;
    std::int64_t amount_cents = 0;
    std::string memo;
};

// CSV loading. Both functions throw std::runtime_error on bad input.
std::vector<Account> load_accounts(const std::string& path);
std::vector<Transfer> load_transfers(const std::string& path);

// "1234567.89" -> 123456789
std::int64_t parse_cents(const std::string& text);
// 123456789 -> "$1,234,567.89"
std::string format_money(std::int64_t cents);

// Commands (one per file).
int cmd_import(const std::string& accounts_csv);
int cmd_report(const std::string& accounts_csv);
int cmd_history(const std::string& accounts_csv, const std::string& transfers_csv);
int cmd_transfer(const std::string& accounts_csv, const std::string& transfers_csv,
                 int threads, int repeat);

}  // namespace ledger
