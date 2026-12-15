#include "rechner/calculator.hpp"
#include "rechner/history.hpp"

#include <chrono>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <numbers>
#include <stdexcept>
#include <string>
#include <string_view>

namespace {

void require(bool condition, std::string_view message) {
    if (!condition) {
        throw std::runtime_error(std::string(message));
    }
}

void number(std::string_view expression, double expected, const rechner::CalculationContext& context = {}) {
    const double actual = rechner::evaluate(expression, context);
    const double scale = std::abs(expected) > 1.0 ? std::abs(expected) : 1.0;
    require(std::abs(actual - expected) <= 1e-12 * scale, expression);
}

void error(std::string_view expression, std::string_view message, std::size_t offset,
           const rechner::CalculationContext& context = {}) {
    try {
        static_cast<void>(rechner::evaluate(expression, context));
    } catch (const rechner::CalculationError& caught) {
        require(std::string_view(caught.what()).find(message) != std::string_view::npos, caught.what());
        require(caught.position() == offset, "Falsche Fehlerposition");
        return;
    }
    throw std::runtime_error("Erwarteter Fehler blieb aus: " + std::string(expression));
}

void test_calculations() {
    number("2 + 3 * (4 - 1)", 11);
    number("2 + 3 * 4", 14);
    number("(2 + 3) * 4", 20);
    number("sqrt(81) + 2^3 * (5 - 2)", 33);
    number("10 - 3 - 2", 5);
    number("24 / 6 / 2", 2);
    number("2^3^2", 512);
    number("-2^2", -4);
    number("(-2)^2", 4);
    number("2^-3", 0.125);
    number("2*--3", 6);
    number("1,5 + .5 + 2. + ,25", 4.25);
    number("1,2e+3 + 5E-1", 1200.5);
    number("pi", std::numbers::pi);
    number("sqrt(0) + ln(e) + log(100)", 3);
    number("sin(30)", 0.5);
    number("sin(180) + cos(90) + tan(360)", 0);
    number("sin(390) + cos(60) + tan(45)", 2);
    const rechner::CalculationContext radians{rechner::AngleMode::radians, 7.0, 3.0};
    number("sin(pi/2) + cos(pi) + tan(pi/4)", 1, radians);
    number("Ans*2 + MR", 17, radians);
    require(rechner::format_number(1.25) == "1,25", "Dezimalkomma");
    require(rechner::format_number(-0.0) == "0", "Negative Null");

    error("", "erwartet", 0);
    error("5 / (3-3)", "Division durch null", 2);
    error("sqrt(-9)", "Quadratwurzel", 0);
    error("log(0)", "größer als null", 0);
    error("ln(-1)", "größer als null", 0);
    error("2 * (3 + 4", "Schließende Klammer", 10);
    error("2 + @", "Unbekanntes Zeichen", 4);
    error("tan(270)", "Tangens", 0);
    error("tan(pi/2)", "Tangens", 0, radians);
    error("tan(3*pi/2)", "Tangens", 0, radians);
    error("0^-1", "negativen Exponenten", 1);
    error("(-8)^0.5", "reellen Zahlenbereich", 4);
    error("1e309", "darstellbaren Bereichs", 0);
    error("1e308 * 2", "darstellbaren Bereichs", 6);
    error("1e+", "Exponenten", 1);
    error("1,2,3", "Unerwartete Eingabe", 3);
    error("sin 90", "Funktionsnamen", 4);
    error("foo(2)", "Unbekannter Name", 0);
    error("Ans", "erfolgreichen Berechnung", 0);
    error("2 pi", "Unerwartete Eingabe", 2);
    error(std::string(4097, '1'), "zu lang", 4096);
    error(std::string(130, '-') + "1", "tief verschachtelt", 129);
}

class TestDirectory {
public:
    TestDirectory() {
        const auto timestamp = std::chrono::steady_clock::now().time_since_epoch().count();
        const auto base = std::filesystem::temp_directory_path();
        const auto prefix = "wissenschaftlicher-taschenrechner-" + std::to_string(timestamp) + "-";
        for (int attempt = 0; attempt < 100; ++attempt) {
            path = base / (prefix + std::to_string(attempt));
            if (std::filesystem::create_directory(path)) {
                return;
            }
        }
        throw std::runtime_error("Temporäres Testverzeichnis konnte nicht erstellt werden.");
    }

    ~TestDirectory() {
        std::error_code cleanup_error;
        std::filesystem::remove_all(path, cleanup_error);
    }

    std::filesystem::path path;
};

void test_history() {
    const TestDirectory directory;
    const auto file = directory.path / "verlauf.tsv";
    const rechner::History history(file);
    require(history.entries().empty(), "Ein neuer Verlauf ist leer");

    const double exact_result = 1.0 / 3.0;
    history.append({"1\t/ 3", exact_result, rechner::AngleMode::radians});
    const rechner::History after_restart(file);
    const auto reloaded = after_restart.entries();
    require(reloaded.size() == 1, "Eintrag nach Neustart");
    require(reloaded.front().expression == "1\t/ 3", "Formel nach Neustart");
    require(reloaded.front().result == exact_result, "Volle Genauigkeit nach Neustart");
    require(reloaded.front().mode == rechner::AngleMode::radians, "Winkelmodus nach Neustart");

    for (std::size_t index = 0; index <= rechner::History::capacity; ++index) {
        const auto spelling = std::to_string(index);
        history.append({spelling, static_cast<double>(index), rechner::AngleMode::degrees});
    }
    const auto limited = history.entries();
    require(limited.size() == rechner::History::capacity, "Höchstens 100 Einträge");
    require(limited.front().expression == "1" && limited.back().expression == "100", "Älteste Einträge entfernen");

    const auto damaged_file = directory.path / "beschädigt.tsv";
    {
        std::ofstream damaged(damaged_file);
        damaged << "unerwartete Daten\n";
    }
    bool reported = false;
    try {
        rechner::History(damaged_file).append({"2+2", 4.0, rechner::AngleMode::degrees});
    } catch (const std::runtime_error& caught) {
        reported = std::string_view(caught.what()).find("Ungültiger Verlaufseintrag") != std::string_view::npos;
    }
    require(reported, "Beschädigten Verlauf melden");
    std::ifstream damaged(damaged_file);
    std::string preserved;
    std::getline(damaged, preserved);
    require(preserved == "unerwartete Daten", "Beschädigten Verlauf erhalten");
}

}  // namespace

int main() {
    try {
        test_calculations();
        test_history();
        std::cout << "Alle Tests für Rechenkern und Verlauf bestanden.\n";
        return 0;
    } catch (const std::exception& caught) {
        std::cerr << "Test fehlgeschlagen: " << caught.what() << '\n';
        return 1;
    }
}
