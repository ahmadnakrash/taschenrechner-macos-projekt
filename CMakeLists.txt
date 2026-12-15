cmake_minimum_required(VERSION 3.20)
project(WissenschaftlicherTaschenrechner VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(MSVC)
    add_compile_options(/W4 /utf-8)
else()
    add_compile_options(-Wall -Wextra -Wpedantic)
endif()

add_library(rechner_kern
    src/calculator.cpp
    src/history.cpp
    src/lexer.cpp
    src/parser.cpp
)
target_include_directories(rechner_kern PUBLIC include)

add_executable(taschenrechner src/main.cpp)
target_link_libraries(taschenrechner PRIVATE rechner_kern)

include(CTest)
if(BUILD_TESTING)
    add_executable(rechner_tests tests/rechner_tests.cpp)
    target_link_libraries(rechner_tests PRIVATE rechner_kern)
    add_test(NAME Rechenkern_und_Verlauf COMMAND rechner_tests)
    add_test(NAME Terminal_und_Neustart
             COMMAND "${CMAKE_COMMAND}"
                     "-DRECHNER=$<TARGET_FILE:taschenrechner>"
                     "-DTEST_DIR=${CMAKE_CURRENT_BINARY_DIR}/terminal-test"
                     -P "${CMAKE_CURRENT_SOURCE_DIR}/tests/terminal.cmake")
endif()
