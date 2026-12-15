file(MAKE_DIRECTORY "${TEST_DIR}")
file(REMOVE "${TEST_DIR}/verlauf.tsv")
file(WRITE "${TEST_DIR}/eingabe.txt" "2 + 3 * (4 - 1)\nM+\nMR * 2\nM-\nMR\nMC\nMR\nrad\nsin(pi/2)\n1/0\nAns+2\nende\n")

execute_process(
    COMMAND "${RECHNER}" --verlauf "${TEST_DIR}/verlauf.tsv"
    INPUT_FILE "${TEST_DIR}/eingabe.txt"
    OUTPUT_VARIABLE ausgabe
    ERROR_VARIABLE fehler
    RESULT_VARIABLE status
    ENCODING UTF-8
)
if(NOT status STREQUAL "0")
    message(FATAL_ERROR "Der erste Start ist fehlgeschlagen. ${status} ${fehler}")
endif()

foreach(erwartet "= 11" "= 22" "Speicher = 11" "Speicher = -11" "Speicher = 0" "Winkelmodus RAD" "= 1" "= 3")
    string(FIND "${ausgabe}" "${erwartet}" position)
    if(position EQUAL -1)
        message(FATAL_ERROR "Fehlende Ausgabe: ${erwartet}\n${ausgabe}")
    endif()
endforeach()

if(NOT fehler MATCHES "Division durch null")
    message(FATAL_ERROR "Fehlende Fehlermeldung. ${fehler}")
endif()

file(WRITE "${TEST_DIR}/eingabe.txt" "verlauf\nende\n")
execute_process(
    COMMAND "${RECHNER}" --verlauf "${TEST_DIR}/verlauf.tsv"
    INPUT_FILE "${TEST_DIR}/eingabe.txt"
    OUTPUT_VARIABLE ausgabe
    ERROR_VARIABLE fehler
    RESULT_VARIABLE status
    ENCODING UTF-8
)

if(NOT status STREQUAL "0" OR NOT fehler STREQUAL "")
    message(FATAL_ERROR "Der Neustart ist fehlgeschlagen. ${status} ${fehler}")
endif()

foreach(erwartet "[DEG] 2 + 3 * (4 - 1) = 11" "[DEG] MR * 2 = 22" "[RAD] sin(pi/2) = 1" "[RAD] Ans+2 = 3")
    string(FIND "${ausgabe}" "${erwartet}" position)
    if(position EQUAL -1)
        message(FATAL_ERROR "Fehlender Verlaufseintrag: ${erwartet}\n${ausgabe}")
    endif()
endforeach()

string(FIND "${ausgabe}" "1/0" position)
if(NOT position EQUAL -1)
    message(FATAL_ERROR "Der Verlauf enthält eine fehlgeschlagene Berechnung.")
endif()
