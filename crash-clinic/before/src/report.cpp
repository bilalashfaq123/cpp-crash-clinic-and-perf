// `ledger report`: balance table with a TOTAL row and the largest account.

#include "ledger.hpp"

#include <algorithm>
#include <cstdio>

namespace ledger {

int cmd_report(const std::string& accounts_csv) {
    std::vector<Account> accounts = load_accounts(accounts_csv);
    if (accounts.empty()) {
        std::puts("no accounts");
        return 0;
    }

    const Account& largest = *std::max_element(
        accounts.begin(), accounts.end(),
        [](const Account& a, const Account& b) { return a.balance_cents < b.balance_cents; });

    std::int64_t total = 0;
    for (const auto& account : accounts) total += account.balance_cents;
    accounts.push_back(Account{0, "TOTAL", total});  // printed as the last table row

    std::printf("%-6s %-28s %20s\n", "ID", "OWNER", "BALANCE");
    for (const auto& account : accounts) {
        if (account.id == 0) std::printf("%s\n", std::string(56, '-').c_str());
        std::printf("%-6s %-28s %20s\n", account.id ? std::to_string(account.id).c_str() : "",
                    account.owner.c_str(), format_money(account.balance_cents).c_str());
    }

    std::printf("\nLargest account: %s, %s (%.1f%% of total)\n", largest.owner.c_str(),
                format_money(largest.balance_cents).c_str(),
                100.0 * static_cast<double>(largest.balance_cents) / static_cast<double>(total));
    return 0;
}

}  // namespace ledger
