#include "expression.hpp"

#include <cmath>
#include <numbers>

namespace rechner::detail {
namespace {

class Parser {
public:
    Parser(const std::vector<Token>& tokens, const CalculationContext& context)
        : tokens_(tokens), context_(context) {}

    double run() {
        const double value = expression(0);
        if (peek().kind != Kind::end) {
            throw CalculationError("Unerwartete Eingabe. Prüfe Rechenzeichen und Klammern.", peek().offset);
        }
        return value;
    }

private:
    const Token& peek() const { return tokens_[cursor_]; }
    const Token& take() { return tokens_[cursor_++]; }

    double expression(unsigned depth) {
        double value = product(depth);
        while (peek().kind == Kind::plus || peek().kind == Kind::minus) {
            const auto& op = take();
            const double right = product(depth);
            value = checked_result(op.kind == Kind::plus ? value + right : value - right, op.offset);
        }
        return value;
    }

    double product(unsigned depth) {
        double value = unary(depth);
        while (peek().kind == Kind::multiply || peek().kind == Kind::divide) {
            const auto& op = take();
            const double right = unary(depth);
            if (op.kind == Kind::divide && right == 0.0) {
                throw CalculationError("Division durch null.", op.offset);
            }
            value = checked_result(op.kind == Kind::multiply ? value * right : value / right, op.offset);
        }
        return value;
    }

    double unary(unsigned depth) {
        constexpr unsigned max_depth = 128;
        if (depth > max_depth) {
            throw CalculationError("Der Ausdruck ist zu tief verschachtelt.", peek().offset);
        }
        if (peek().kind == Kind::plus || peek().kind == Kind::minus) {
            const auto kind = take().kind;
            const double value = unary(depth + 1);
            return kind == Kind::minus ? -value : value;
        }
        return power(depth);
    }

    double power(unsigned depth) {
        const double base = primary(depth);
        if (peek().kind != Kind::power) {
            return base;
        }
        const auto& op = take();
        const double exponent = unary(depth + 1);
        if (base == 0.0 && exponent < 0.0) {
            throw CalculationError("Null kann keinen negativen Exponenten haben.", op.offset);
        }
        if (base < 0.0 && exponent != std::trunc(exponent)) {
            throw CalculationError("Diese Potenz ist im reellen Zahlenbereich nicht definiert.", op.offset);
        }
        return checked_result(std::pow(base, exponent), op.offset);
    }

    double bracketed(unsigned depth) {
        const double value = expression(depth + 1);
        if (peek().kind != Kind::close) {
            throw CalculationError("Schließende Klammer fehlt.", peek().offset);
        }
        take();
        return value;
    }

    double primary(unsigned depth) {
        const auto& token = peek();
        switch (token.kind) {
            case Kind::open:
                take();
                return bracketed(depth);
            case Kind::number:
                return take().number;
            case Kind::name:
                take();
                return named_value(token, depth);
            default:
                throw CalculationError("Hier wird eine Zahl, ein Name oder eine offene Klammer erwartet.", token.offset);
        }
    }

    double named_value(const Token& token, unsigned depth) {
        if (token.text == "pi") {
            return std::numbers::pi;
        }
        if (token.text == "e") {
            return std::numbers::e;
        }
        if (token.text == "Ans" || token.text == "ans") {
            if (!context_.last_result) {
                throw CalculationError("Ans ist erst nach einer erfolgreichen Berechnung verfügbar.", token.offset);
            }
            return checked_result(*context_.last_result, token.offset);
        }
        if (token.text == "MR" || token.text == "mr") {
            return checked_result(context_.memory, token.offset);
        }
        if (token.text != "sqrt" && token.text != "ln" && token.text != "log" &&
            token.text != "sin" && token.text != "cos" && token.text != "tan") {
            throw CalculationError("Unbekannter Name „" + std::string(token.text) + "“.", token.offset);
        }
        if (peek().kind != Kind::open) {
            throw CalculationError("Nach einem Funktionsnamen wird „(“ erwartet.", peek().offset);
        }
        take();
        return apply_function(token, bracketed(depth), context_.mode);
    }

    const std::vector<Token>& tokens_;
    const CalculationContext& context_;
    std::size_t cursor_ = 0;
};

}  // namespace

double parse(const std::vector<Token>& tokens, const CalculationContext& context) {
    return Parser(tokens, context).run();
}

}  // namespace rechner::detail
