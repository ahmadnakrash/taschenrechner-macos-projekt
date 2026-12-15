#pragma once

#include "rechner/calculator.hpp"

#include <vector>

namespace rechner::detail {

enum class Kind { number, name, plus, minus, multiply, divide, power, open, close, end };

struct Token {
    Kind kind;
    std::size_t offset;
    std::string_view text;
    double number = 0.0;
};

std::vector<Token> tokenize(std::string_view expression);
double parse(const std::vector<Token>& tokens, const CalculationContext& context);
double apply_function(const Token& function, double value, AngleMode mode);
double checked_result(double value, std::size_t offset);

}  // namespace rechner::detail
