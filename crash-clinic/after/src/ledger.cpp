#include "ledger.hpp"

#include <fstream>
#include <stdexcept>

namespace ledger {
namespace {

std::vector<std::string> split_csv_line(const std::string& line) {
    std::vector<std::string> fields;
    std::string field;
    bool quoted = false;
    for (char c : line) {
        if (c == '"') {
            quoted = !quoted;
        } else if (c == ',' && !quoted) {
            fields.push_back(field);
            field.clear();
        } else if (c != '\r') {
            field += c;
        }
    }
    fields.push_back(field);
    return fields;
}

std::vector<std::vector<std::string>> read_csv_rows(const std::string& path,
                                                    std::size_t expected_columns) {
    std::ifstream in(path);
    if (!in) throw std::runtime_error("cannot open " + path);

    std::vector<std::vector<std::string>> rows;
    std::string line;
    std::getline(in, line);  // header
    while (std::getline(in, line)) {
        if (line.empty() || line == "\r") continue;
        auto fields = split_csv_line(line);
        if (fields.size() != expected_columns)
            throw std::runtime_error(path + ": bad row: " + line);
        rows.push_back(std::move(fields));
    }
    return rows;
}

}  // namespace

std::int64_t parse_cents(const std::string& text) {
    std::size_t dot = text.find('.');
    std::int64_t whole = std::stoll(text.substr(0, dot));
    std::int64_t frac = 0;
    if (dot != std::string::npos) {
        std::string digits = text.substr(dot + 1) + "00";
        frac = std::stoll(digits.substr(0, 2));
    }
    return text[0] == '-' ? whole * 100 - frac : whole * 100 + frac;
}

std::string format_money(std::int64_t cents) {
    bool negative = cents < 0;
    std::uint64_t value = negative ? 0 - static_cast<std::uint64_t>(cents)
                                   : static_cast<std::uint64_t>(cents);
    std::string whole = std::to_string(value / 100);
    for (int i = static_cast<int>(whole.size()) - 3; i > 0; i -= 3) whole.insert(i, ",");
    std::uint64_t frac = value % 100;
    return (negative ? "-$" : "$") + whole + (frac < 10 ? ".0" : ".") + std::to_string(frac);
}

std::vector<Account> load_accounts(const std::string& path) {
    auto rows = read_csv_rows(path, 3);  // id,owner,balance
    std::vector<Account> accounts;
    accounts.reserve(rows.size());
    for (const auto& r : rows) {
        accounts.push_back(Account{std::stoi(r[0]), r[1], parse_cents(r[2])});
    }
    return accounts;
}

std::vector<Transfer> load_transfers(const std::string& path) {
    auto rows = read_csv_rows(path, 4);  // from,to,amount,memo
    std::vector<Transfer> transfers;
    transfers.reserve(rows.size());
    for (const auto& r : rows) {
        Transfer t{std::stoi(r[0]), std::stoi(r[1]), parse_cents(r[2]), r[3]};
        if (t.from == t.to) throw std::runtime_error(path + ": transfer to the same account");
        transfers.push_back(std::move(t));
    }
    return transfers;
}

}  // namespace ledger
