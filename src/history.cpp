#include "rechner/history.hpp"

#include <cerrno>
#include <cmath>
#include <deque>
#include <fstream>
#include <iomanip>
#include <limits>
#include <locale>
#include <sstream>
#include <system_error>
#include <utility>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>
#endif

namespace rechner {
namespace {

class FileLock {
public:
    explicit FileLock(std::filesystem::path lock_path) {
#ifdef _WIN32
        handle_ = CreateFileW(lock_path.c_str(), GENERIC_READ | GENERIC_WRITE,
                              FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_ALWAYS,
                              FILE_ATTRIBUTE_NORMAL, nullptr);
        if (handle_ == INVALID_HANDLE_VALUE) {
            throw std::system_error(static_cast<int>(GetLastError()), std::system_category(),
                                    "Verlaufssperre kann nicht geöffnet werden");
        }
        OVERLAPPED range{};
        if (!LockFileEx(handle_, LOCKFILE_EXCLUSIVE_LOCK, 0, 1, 0, &range)) {
            const auto code = static_cast<int>(GetLastError());
            CloseHandle(handle_);
            throw std::system_error(code, std::system_category(), "Verlauf kann nicht gesperrt werden");
        }
#else
        handle_ = open(lock_path.c_str(), O_CREAT | O_RDWR, 0600);
        if (handle_ < 0) {
            throw std::system_error(errno, std::generic_category(), "Verlaufssperre kann nicht geöffnet werden");
        }
        int result;
        do {
            result = flock(handle_, LOCK_EX);
        } while (result == -1 && errno == EINTR);
        if (result == -1) {
            const int code = errno;
            close(handle_);
            throw std::system_error(code, std::generic_category(), "Verlauf kann nicht gesperrt werden");
        }
#endif
    }

    ~FileLock() {
#ifdef _WIN32
        CloseHandle(handle_);
#else
        close(handle_);
#endif
    }

    FileLock(const FileLock&) = delete;
    FileLock& operator=(const FileLock&) = delete;

private:
#ifdef _WIN32
    HANDLE handle_;
#else
    int handle_;
#endif
};

std::filesystem::path with_suffix(std::filesystem::path path, std::string_view suffix) {
    path += suffix;
    return path;
}

std::deque<HistoryEntry> load(const std::filesystem::path& file) {
    if (!std::filesystem::exists(file)) {
        return {};
    }
    if (!std::filesystem::is_regular_file(file)) {
        throw std::runtime_error("Der Verlaufspfad muss auf eine reguläre Datei zeigen.");
    }

    std::ifstream input(file);
    if (!input) {
        throw std::runtime_error("Die Verlaufsdatei kann nicht geöffnet werden.");
    }
    std::deque<HistoryEntry> entries;
    std::string line;
    std::size_t line_number = 0;
    while (std::getline(input, line)) {
        ++line_number;
        std::istringstream row(line);
        row.imbue(std::locale::classic());
        std::string mode;
        HistoryEntry entry{};
        if (!(row >> mode >> entry.result >> std::quoted(entry.expression)) ||
            !(row >> std::ws).eof() || (mode != "DEG" && mode != "RAD") ||
            !std::isfinite(entry.result) || entry.expression.empty()) {
            throw std::runtime_error("Ungültiger Verlaufseintrag in Zeile " + std::to_string(line_number) + ".");
        }
        entry.mode = mode == "DEG" ? AngleMode::degrees : AngleMode::radians;
        entries.push_back(std::move(entry));
        if (entries.size() > History::capacity) {
            entries.pop_front();
        }
    }
    if (input.bad() || !input.eof()) {
        throw std::runtime_error("Die Verlaufsdatei konnte nicht vollständig gelesen werden.");
    }
    return entries;
}

void save(const std::filesystem::path& file, const std::deque<HistoryEntry>& entries) {
    const auto temp = with_suffix(file, ".tmp");
    const auto temp_status = std::filesystem::symlink_status(temp);
    if (std::filesystem::exists(temp_status)) {
        if (!std::filesystem::is_regular_file(temp_status)) {
            throw std::runtime_error("Der Pfad für die temporäre Verlaufsdatei ist belegt.");
        }
        std::filesystem::remove(temp);
    }

    bool opened = false;
    try {
        std::ofstream output;
        output.exceptions(std::ios::failbit | std::ios::badbit);
        output.open(temp, std::ios::trunc);
        opened = true;
        output.imbue(std::locale::classic());
        output << std::setprecision(std::numeric_limits<double>::max_digits10);
        for (const auto& entry : entries) {
            output << mode_label(entry.mode) << '\t' << entry.result << '\t'
                   << std::quoted(entry.expression) << '\n';
        }
        output.close();
        std::filesystem::rename(temp, file);
    } catch (...) {
        if (opened) {
            std::error_code cleanup_error;
            std::filesystem::remove(temp, cleanup_error);
        }
        throw;
    }
}

}  // namespace

History::History(std::filesystem::path file) : file_(std::move(file)) {}

std::vector<HistoryEntry> History::entries() const {
    if (!std::filesystem::exists(file_)) {
        return {};
    }
    const FileLock lock(with_suffix(file_, ".lock"));
    const auto stored = load(file_);
    return {stored.begin(), stored.end()};
}

void History::append(const HistoryEntry& entry) const {
    if (entry.expression.empty() || entry.expression.find_first_of("\r\n") != std::string::npos ||
        !std::isfinite(entry.result)) {
        throw std::invalid_argument("Der Verlaufseintrag ist ungültig.");
    }

    const FileLock lock(with_suffix(file_, ".lock"));
    auto stored = load(file_);
    stored.push_back(entry);
    if (stored.size() > capacity) {
        stored.pop_front();
    }
    save(file_, stored);
}

}  // namespace rechner
