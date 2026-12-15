#include "expression.hpp"

#include <algorithm>
#include <cmath>
#include <locale>
#include <sstream>

namespace rechner::detail {
namespace {

bool is_digit(char symbol) {
    return symbol >= '0' && symbol <= '9';
}

bool is_letter(char symbol) {
    return (symbol >= 'a' && symbol <= 'z') || (symbol >= 'A' && symbol <= 'Z');
}

bool is_decimal(char symbol) {
    return symbol == '.' || symbol == ',';
}

Token read_number(std::string_view input, std::size_t& cursor) {
    const std::size_t start = cursor;
    const auto consume_digits = [&] {
        const auto before = cursor;
        while (cursor < input.size() && is_digit(input[cursor])) {
            ++cursor;
        }
        return cursor != before;
    };

    const bool whole_digits = consume_digits();
    bool fraction_digits = false;
    if (cursor < input.size() && is_decimal(input[cursor])) {
        ++cursor;
        fraction_digits = consume_digits();
    }
    if (!whole_digits && !fraction_digits) {
        throw CalculationError("Ungültige Zahl.", start);
    }

    if (cursor < input.size() && (input[cursor] == 'e' || input[cursor] == 'E')) {
        const auto exponent = cursor++;
        if (cursor < input.size() && (input[cursor] == '+' || input[cursor] == '-')) {
            ++cursor;
        }
        if (!consume_digits()) {
            throw CalculationError("Im Exponenten fehlt eine Ziffer.", exponent);
        }
    }

    const auto spelling = input.substr(start, cursor - start);
    std::string normalized(spelling);
    std::replace(normalized.begin(), normalized.end(), ',', '.');
    std::istringstream parser(normalized);
    parser.imbue(std::locale::classic());
    double value = 0.0;
    if (!(parser >> value) || !parser.eof() || !std::isfinite(value)) {
        throw CalculationError("Die Zahl liegt außerhalb des darstellbaren Bereichs.", start);
    }
    return {Kind::number, start, spelling, value};
}

}  // namespace

std::vector<Token> tokenize(std::string_view expression) {
    constexpr std::size_t max_length = 4096;
    if (expression.size() > max_length) {
        throw CalculationError("Der Ausdruck ist zu lang.", max_length);
    }

    std::vector<Token> tokens;
    for (std::size_t cursor = 0; cursor < expression.size();) {
        const char symbol = expression[cursor];
        if (std::string_view(" \t\r\n\f\v").find(symbol) != std::string_view::npos) {
            ++cursor;
            continue;
        }
        if (is_digit(symbol) || is_decimal(symbol)) {
            tokens.push_back(read_number(expression, cursor));
            continue;
        }
        if (is_letter(symbol)) {
            const auto start = cursor;
            do {
                ++cursor;
            } while (cursor < expression.size() && is_letter(expression[cursor]));
            tokens.push_back({Kind::name, start, expression.substr(start, cursor - start)});
            continue;
        }

        Kind kind;
        switch (symbol) {
            case '+': kind = Kind::plus; break;
            case '-': kind = Kind::minus; break;
            case '*': kind = Kind::multiply; break;
            case '/': kind = Kind::divide; break;
            case '^': kind = Kind::power; break;
            case '(': kind = Kind::open; break;
            case ')': kind = Kind::close; break;
            default:
                if (symbol >= '!' && symbol <= '~') {
                    throw CalculationError("Unbekanntes Zeichen „" + std::string(1, symbol) + "“.", cursor);
                }
                throw CalculationError("Unbekanntes Zeichen.", cursor);
        }
        tokens.push_back({kind, cursor, expression.substr(cursor, 1)});
        ++cursor;
    }
    tokens.push_back({Kind::end, expression.size(), {}});
    return tokens;
}

}  // namespace rechner::detail
