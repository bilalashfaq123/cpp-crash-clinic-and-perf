// `ledger import`: converts accounts into the fixed-width format read by the
// old C reporting library.

#include "ledger.hpp"

#include <cstdint>
#include <cstdio>
#include <cstring>

namespace ledger {
namespace {

// Record layout expected by the legacy C library. Owner names travel as
// NUL-terminated C strings that the caller allocates and frees.
struct LegacyRecord {
    int id;
    char* owner;
    long long balance_cents;
};

LegacyRecord to_legacy(const Account& account) {
    LegacyRecord record{};
    record.id = account.id;
    // FIX (bug 1, heap-buffer-overflow): the buffer needs one extra byte for
    // the '\0' that memcpy copies. It used to be allocated one byte short.
    const std::size_t bytes = account.owner.size() + 1;
    record.owner = new char[bytes];
    std::memcpy(record.owner, account.owner.c_str(), bytes);
    record.balance_cents = account.balance_cents;
    return record;
}

void release(LegacyRecord& record) {
    delete[] record.owner;
    record.owner = nullptr;
}

// Rolling hash written into the export header so the receiving side can
// detect a truncated or edited file.
//
// FIX (bug 6, signed integer overflow): `int` overflow is undefined behaviour,
// and the optimiser is allowed to assume it never happens. Unsigned arithmetic
// wraps by definition, and gives the same checksum the receiver expects.
std::uint32_t export_checksum(const std::vector<Account>& accounts) {
    std::uint32_t hash = 17u;
    for (const auto& account : accounts) {
        for (char c : account.owner) hash = hash * 31u + static_cast<std::uint32_t>(c);
        hash = hash * 31u + static_cast<std::uint32_t>(account.balance_cents % 1000003);
    }
    return hash;
}

}  // namespace

int cmd_import(const std::string& accounts_csv) {
    const std::vector<Account> accounts = load_accounts(accounts_csv);

    std::printf("# LEGACY EXPORT v2  records=%zu  checksum=%08x\n", accounts.size(),
                static_cast<unsigned>(export_checksum(accounts)));

    std::vector<LegacyRecord> records;
    records.reserve(accounts.size());
    for (const auto& account : accounts) records.push_back(to_legacy(account));

    for (const auto& r : records) std::printf("%06d|%-28s|%15lld\n", r.id, r.owner, r.balance_cents);

    for (auto& r : records) release(r);
    std::printf("# exported %zu records\n", records.size());
    return 0;
}

}  // namespace ledger
