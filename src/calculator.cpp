#include "expression.hpp"

#include <algorithm>
#include <cmath>
#include <iomanip>
#include <locale>
#include <numbers>
#include <sstream>
#include <utility>

namespace rechner {

CalculationError::CalculationError(std::string message, std::size_t position)
    : std::runtime_error(std::move(message)), position_(position) {}

std::size_t CalculationError::position() const noexcept {
    return position_;
}

double evaluate(std::string_view expression, const CalculationContext& context) {
    return detail::parse(detail::tokenize(expression), context);
}

std::string format_number(double value) {
    if (value == 0.0) {
        return "0";
    }
    std::ostringstream stream;
    stream.imbue(std::locale::classic());
    stream << std::setprecision(12) << value;
    auto result = stream.str();
    std::replace(result.begin(), result.end(), '.', ',');
    return result;
}

std::string_view mode_label(AngleMode mode) {
    return mode == AngleMode::degrees ? "DEG" : "RAD";
}

namespace detail {

double checked_result(double value, std::size_t offset) {
    if (!std::isfinite(value)) {
        throw CalculationError("Das Ergebnis liegt außerhalb des darstellbaren Bereichs.", offset);
    }
    return value;
}

double apply_function(const Token& function, double value, AngleMode mode) {
    const auto name = function.text;
    if (name == "sqrt") {
        if (value < 0.0) {
            throw CalculationError("Die Quadratwurzel einer negativen Zahl ist im reellen Zahlenbereich nicht definiert.",
                                   function.offset);
        }
        return std::sqrt(value);
    }
    if (name == "ln" || name == "log") {
        if (value <= 0.0) {
            throw CalculationError("Der Logarithmus benötigt ein Argument größer als null.", function.offset);
        }
        return name == "ln" ? std::log(value) : std::log10(value);
    }

    const bool degrees = mode == AngleMode::degrees;
    const double half_pi = std::numbers::pi / 2.0;
    const double angle = degrees ? std::remainder(value, 360.0) : value;
    const double radians = degrees ? angle * (std::numbers::pi / 180.0) : angle;
    if (name == "sin") {
        if (degrees && std::abs(angle) == 180.0) {
            return 0.0;
        }
        return std::sin(radians);
    }
    if (name == "cos") {
        if (degrees && std::abs(angle) == 90.0) {
            return 0.0;
        }
        return std::cos(radians);
    }
    const double reduced = degrees ? std::remainder(angle, 180.0) : std::remainder(value, std::numbers::pi);
    if (std::abs(reduced) == (degrees ? 90.0 : half_pi)) {
        throw CalculationError("Der Tangens ist für diesen Winkel nicht definiert.", function.offset);
    }
    if (degrees) {
        return std::tan(reduced * (std::numbers::pi / 180.0));
    }
    return std::tan(radians);
}

}  // namespace detail
}  // namespace rechner
