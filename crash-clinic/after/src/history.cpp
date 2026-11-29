// `ledger history`: per-account transaction history built from the transfer log.

#include "ledger.hpp"

#include <cstdio>
#include <cstdlib>
#include <map>
#include <utility>

namespace ledger {
namespace {

struct HistoryEntry {
    int counterparty;
    std::int64_t amount_cents;  // negative = money out
    std::string memo;
};

// FIX (bug 3, memory leak): entries used to be `new`-ed and kept as raw
// pointers, and the destructor only cleared the pointer vectors, so every
// entry leaked. Entries are now stored by value and freed automatically.
class TransactionLog {
public:
    void add(int account_id, HistoryEntry entry) { entries_[account_id].push_back(std::move(entry)); }

    const std::vector<HistoryEntry>& for_account(int account_id) const {
        static const std::vector<HistoryEntry> none;
        auto it = entries_.find(account_id);
        return it == entries_.end() ? none : it->second;
    }

private:
    std::map<int, std::vector<HistoryEntry>> entries_;
};

}  // namespace

int cmd_history(const std::string& accounts_csv, const std::string& transfers_csv) {
    const std::vector<Account> accounts = load_accounts(accounts_csv);
    const std::vector<Transfer> transfers = load_transfers(transfers_csv);

    TransactionLog log;
    for (const auto& t : transfers) {
        log.add(t.from, HistoryEntry{t.to, -t.amount_cents, t.memo});
        log.add(t.to, HistoryEntry{t.from, t.amount_cents, t.memo});
    }

    std::printf("%-6s %-28s %7s %18s  %s\n", "ID", "OWNER", "ENTRIES", "NET FLOW", "LARGEST MOVE");
    for (const auto& account : accounts) {
        const auto& entries = log.for_account(account.id);
        std::int64_t net = 0;
        const HistoryEntry* largest = nullptr;
        for (const HistoryEntry& e : entries) {
            net += e.amount_cents;
            if (!largest || std::llabs(e.amount_cents) > std::llabs(largest->amount_cents)) largest = &e;
        }
        std::printf("%-6d %-28s %7zu %18s  %s\n", account.id, account.owner.c_str(), entries.size(),
                    format_money(net).c_str(), largest ? largest->memo.c_str() : "-");
    }
    std::printf("\n%zu transfers, %zu history entries\n", transfers.size(), transfers.size() * 2);
    return 0;
}

}  // namespace ledger
