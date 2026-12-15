#pragma once

#include <cstddef>
#include <optional>
#include <stdexcept>
#include <string>
#include <string_view>

namespace rechner {

enum class AngleMode { degrees, radians };

struct CalculationContext {
    AngleMode mode = AngleMode::degrees;
    std::optional<double> last_result;
    double memory = 0.0;
};

class CalculationError : public std::runtime_error {
public:
    CalculationError(std::string message, std::size_t position);
    [[nodiscard]] std::size_t position() const noexcept;

private:
    std::size_t position_;
};

[[nodiscard]] double evaluate(std::string_view expression, const CalculationContext& context = {});
[[nodiscard]] std::string format_number(double value);
[[nodiscard]] std::string_view mode_label(AngleMode mode);

}  // namespace rechner
