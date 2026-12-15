#include "rechner/calculator.hpp"
#include "rechner/history.hpp"

#include <cmath>
#include <filesystem>
#include <iostream>
#include <string>
#include <string_view>

#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace {

constexpr std::string_view help = R"(Gib eine Formel oder einen Befehl ein.

  2 + 3 * (4 - 1)     Grundrechenarten und Klammern
  2^8                Potenz
  sqrt(81)           Quadratwurzel
  sin(30)            Winkelfunktionen sin, cos und tan
  log(100) + ln(e)   Logarithmen und Konstanten pi, e
  1,5 + 2.5          Dezimalkomma oder Dezimalpunkt
  Ans / 2            Letztes Ergebnis weiterverwenden
  MR * 2             Speicherwert in einer Formel verwenden

  DEG / RAD          Winkelmodus wählen
  M+ / M-            Letztes Ergebnis zum Speicher addieren / abziehen
  MR / MC            Speicher anzeigen / löschen
  verlauf            Letzte 100 Berechnungen anzeigen
  hilfe              Diese Übersicht anzeigen
  ende               Rechner schließen

)";

std::string_view trim(std::string_view input) {
    constexpr std::string_view whitespace = " \t\r\n\f\v";
    const auto first = input.find_first_not_of(whitespace);
    if (first == std::string_view::npos) {
        return {};
    }
    return input.substr(first, input.find_last_not_of(whitespace) - first + 1);
}

std::string lower_command(std::string_view input) {
    std::string result(input);
    for (char& character : result) {
        if (character >= 'A' && character <= 'Z') {
            character = static_cast<char>(character - 'A' + 'a');
        }
    }
    return result;
}

void print_history(const rechner::History& history) {
    try {
        const auto entries = history.entries();
        if (entries.empty()) {
            std::cout << "Der Verlauf ist leer.\n";
        }
        for (auto entry = entries.rbegin(); entry != entries.rend(); ++entry) {
            std::cout << '[' << rechner::mode_label(entry->mode) << "] " << entry->expression << " = "
                      << rechner::format_number(entry->result) << '\n';
        }
    } catch (const std::exception& error) {
        std::cerr << "Verlauf konnte nicht geladen werden: " << error.what() << '\n';
    }
}

void change_memory(rechner::CalculationContext& context, bool add) {
    if (!context.last_result) {
        std::cerr << "Berechne zuerst einen Wert für den Speicher.\n";
        return;
    }
    const double current = *context.last_result;
    const double next = add ? context.memory + current : context.memory - current;
    if (!std::isfinite(next)) {
        std::cerr << "Der Speicherwert liegt außerhalb des darstellbaren Bereichs.\n";
        return;
    }
    context.memory = next;
    std::cout << "Speicher = " << rechner::format_number(next) << '\n';
}

void calculate(std::string_view expression, rechner::CalculationContext& context,
               const rechner::History& history) {
    try {
        const double result = rechner::evaluate(expression, context);
        context.last_result = result;
        std::cout << "= " << rechner::format_number(result) << '\n';
        try {
            history.append({std::string(expression), result, context.mode});
        } catch (const std::exception& error) {
            std::cerr << "Verlauf konnte nicht gespeichert werden: " << error.what() << '\n';
        }
    } catch (const rechner::CalculationError& error) {
        std::cerr << "Fehler an Position " << error.position() + 1 << ": " << error.what() << '\n';
    }
}

int run(const rechner::History& history) {
    std::cout << "Wissenschaftlicher Taschenrechner\n"
              << "Gib eine Formel ein. Mit „hilfe“ siehst du alle Befehle.\n";

    rechner::CalculationContext context;
    std::string line;
    for (;;) {
        std::cout << '[' << rechner::mode_label(context.mode) << "] > " << std::flush;
        if (!std::getline(std::cin, line)) {
            if (std::cin.eof()) {
                std::cout << '\n';
                break;
            }
            std::cerr << "Die Eingabe konnte nicht gelesen werden.\n";
            return 1;
        }

        const auto expression = trim(line);
        if (expression.empty()) {
            continue;
        }
        const auto command = lower_command(expression);
        if (command == "ende") {
            break;
        }
        if (command == "hilfe") {
            std::cout << help;
        } else if (command == "verlauf") {
            print_history(history);
        } else if (command == "deg" || command == "rad") {
            context.mode = command == "deg" ? rechner::AngleMode::degrees : rechner::AngleMode::radians;
            std::cout << "Winkelmodus " << rechner::mode_label(context.mode) << '\n';
        } else if (command == "m+" || command == "m-") {
            change_memory(context, command == "m+");
        } else if (command == "mr") {
            std::cout << "Speicher = " << rechner::format_number(context.memory) << '\n';
        } else if (command == "mc") {
            context.memory = 0.0;
            std::cout << "Speicher gelöscht.\n";
        } else {
            calculate(expression, context, history);
        }
    }
    std::cout << "Auf Wiedersehen!\n";
    return 0;
}

}  // namespace

int main(int argc, char* argv[]) {
#ifdef _WIN32
    SetConsoleCP(CP_UTF8);
    SetConsoleOutputCP(CP_UTF8);
#endif

    constexpr std::string_view usage = "Aufruf: taschenrechner [--verlauf DATEI]\n";
    if (argc == 2 && std::string_view(argv[1]) == "--hilfe") {
        std::cout << usage << '\n' << help;
        return 0;
    }
    try {
        if (argc == 1) {
            return run(rechner::History("rechner-verlauf.tsv"));
        }
        if (argc == 3 && std::string_view(argv[1]) == "--verlauf" && argv[2][0] != '\0') {
            return run(rechner::History(std::filesystem::path(argv[2])));
        }
        std::cerr << usage;
        return 2;
    } catch (const std::exception& error) {
        std::cerr << "Programmfehler: " << error.what() << '\n';
        return 1;
    }
}
