// `ledger transfer`: applies the transfer log on several worker threads,
// then checks that no money was created or lost.

#include "ledger.hpp"

#include <atomic>
#include <chrono>
#include <cstdio>
#include <memory>
#include <mutex>
#include <thread>
#include <unordered_map>

namespace ledger {
namespace {

struct LiveAccount {
    int id = 0;
    std::int64_t balance_cents = 0;
    std::mutex mutex;
};

class TransferEngine {
public:
    explicit TransferEngine(const std::vector<Account>& accounts) {
        for (const auto& a : accounts) {
            auto live = std::make_unique<LiveAccount>();
            live->id = a.id;
            live->balance_cents = a.balance_cents;
            by_id_[a.id] = live.get();
            accounts_.push_back(std::move(live));
        }
    }

    void run(const std::vector<Transfer>& batch, int threads, int repeat) {
        const std::size_t total = batch.size() * static_cast<std::size_t>(repeat);
        std::atomic<std::size_t> next{0};
        std::vector<std::thread> workers;
        for (int i = 0; i < threads; ++i) {
            workers.emplace_back([&] {
                for (std::size_t n = next++; n < total; n = next++) apply(batch[n % batch.size()]);
            });
        }
        for (auto& w : workers) w.join();
    }

    std::int64_t money_supply() const {
        std::int64_t sum = 0;
        for (const auto& a : accounts_) sum += a->balance_cents;
        return sum;
    }

    std::int64_t applied() const { return applied_; }
    std::int64_t rejected() const { return rejected_; }
    std::int64_t volume_cents() const { return volume_cents_; }

private:
    void apply(const Transfer& t) {
        LiveAccount& from = *by_id_.at(t.from);
        LiveAccount& to = *by_id_.at(t.to);

        // FIX (bug 5, deadlock): locking `from` then `to` meant a transfer
        // A->B and a transfer B->A could each hold one lock and wait forever
        // for the other. Every thread now takes the two locks in the same
        // global order (lower account id first), so no cycle can form.
        LiveAccount& first = from.id < to.id ? from : to;
        LiveAccount& second = from.id < to.id ? to : from;
        std::lock_guard<std::mutex> first_lock(first.mutex);
        std::lock_guard<std::mutex> second_lock(second.mutex);

        if (from.balance_cents < t.amount_cents) {
            ++rejected_;
            return;
        }
        from.balance_cents -= t.amount_cents;
        to.balance_cents += t.amount_cents;
        ++applied_;
        volume_cents_ += t.amount_cents;
    }

    std::vector<std::unique_ptr<LiveAccount>> accounts_;
    std::unordered_map<int, LiveAccount*> by_id_;

    // FIX (bug 4, data race): these counters are shared by every worker, but
    // the account locks only protect the two accounts of one transfer, so two
    // workers could update them at the same time and lose increments.
    std::atomic<std::int64_t> applied_{0};
    std::atomic<std::int64_t> rejected_{0};
    std::atomic<std::int64_t> volume_cents_{0};
};

}  // namespace

int cmd_transfer(const std::string& accounts_csv, const std::string& transfers_csv, int threads,
                 int repeat) {
    const std::vector<Account> accounts = load_accounts(accounts_csv);
    const std::vector<Transfer> transfers = load_transfers(transfers_csv);

    TransferEngine engine(accounts);
    const std::int64_t supply_before = engine.money_supply();
    const auto started = std::chrono::steady_clock::now();
    engine.run(transfers, threads, repeat);
    const auto elapsed = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - started);

    const std::int64_t expected = static_cast<std::int64_t>(transfers.size()) * repeat;
    const std::int64_t processed = engine.applied() + engine.rejected();
    const std::int64_t supply_after = engine.money_supply();
    const bool counters_ok = processed == expected;
    const bool supply_ok = supply_after == supply_before;

    std::printf("Transfer run: %zu transfers x %d round(s) on %d worker threads\n", transfers.size(),
                repeat, threads);
    std::printf("  applied    %lld\n", static_cast<long long>(engine.applied()));
    std::printf("  rejected   %lld (insufficient funds)\n", static_cast<long long>(engine.rejected()));
    std::printf("  processed  %lld of %lld  [%s]\n", static_cast<long long>(processed),
                static_cast<long long>(expected), counters_ok ? "OK" : "MISMATCH");
    std::printf("  volume     %s\n", format_money(engine.volume_cents()).c_str());
    std::printf("  money      %s before, %s after  [%s]\n", format_money(supply_before).c_str(),
                format_money(supply_after).c_str(), supply_ok ? "OK" : "MISMATCH");
    std::printf("  elapsed    %.1f ms\n", elapsed.count());
    return counters_ok && supply_ok ? 0 : 1;
}

}  // namespace ledger
