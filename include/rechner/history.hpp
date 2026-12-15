#pragma once

#include "rechner/calculator.hpp"

#include <filesystem>
#include <vector>

namespace rechner {

struct HistoryEntry {
    std::string expression;
    double result;
    AngleMode mode;
};

class History {
public:
    static constexpr std::size_t capacity = 100;

    explicit History(std::filesystem::path file);
    [[nodiscard]] std::vector<HistoryEntry> entries() const;
    void append(const HistoryEntry& entry) const;

private:
    std::filesystem::path file_;
};

}  // namespace rechner
