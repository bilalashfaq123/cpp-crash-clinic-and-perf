// `ledger report`: balance table with a TOTAL row and the largest account.

#include "ledger.hpp"

#include <algorithm>
#include <cstdio>

namespace ledger {
namespace {

void print_row(const char* id, const std::string& owner, std::int64_t cents) {
    std::printf("%-6s %-28s %20s\n", id, owner.c_str(), format_money(cents).c_str());
}

}  // namespace

int cmd_report(const std::string& accounts_csv) {
    const std::vector<Account> accounts = load_accounts(accounts_csv);
    if (accounts.empty()) {
        std::puts("no accounts");
        return 0;
    }

    // FIX (bug 2, heap-use-after-free): `largest` used to be a reference into
    // `accounts`, and pushing the TOTAL row afterwards reallocated the vector
    // and freed the memory it pointed to. The vector is now const and the
    // TOTAL row is printed separately, so the reference stays valid.
    const Account& largest = *std::max_element(
        accounts.begin(), accounts.end(),
        [](const Account& a, const Account& b) { return a.balance_cents < b.balance_cents; });

    std::int64_t total = 0;
    for (const auto& account : accounts) total += account.balance_cents;

    std::printf("%-6s %-28s %20s\n", "ID", "OWNER", "BALANCE");
    for (const auto& account : accounts)
        print_row(std::to_string(account.id).c_str(), account.owner, account.balance_cents);
    std::printf("%s\n", std::string(56, '-').c_str());
    print_row("", "TOTAL", total);

    std::printf("\nLargest account: %s, %s (%.1f%% of total)\n", largest.owner.c_str(),
                format_money(largest.balance_cents).c_str(),
                100.0 * static_cast<double>(largest.balance_cents) / static_cast<double>(total));
    return 0;
}

}  // namespace ledger
