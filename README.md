# Wissenschaftlicher Taschenrechner

Ein wissenschaftlicher Taschenrechner mit **deutscher Mac-Oberfläche** und einem Rechenkern in **C++20**. Er wertet vollständige Formeln aus und speichert die letzten 100 erfolgreichen Berechnungen lokal. Der Rechenkern wird auch von der Terminalversion verwendet.

## Schnellstart in VS Code

Für den Start aus dem Quellcode brauchst du **macOS 12 oder neuer**, die **Apple Command Line Tools**, **VS Code** und die Erweiterung **Code Runner**.

1. Öffne [Taschenrechner.code-workspace](Taschenrechner.code-workspace) per Doppelklick im Finder.
2. Öffne [`src/calculator.cpp`](src/calculator.cpp) im Editor.
3. Klicke oben rechts auf **▶ Run Code** oder drücke **⌃⌥N**.

VS Code speichert geänderte Dateien, baut die Mac-App beim ersten Start und nach Änderungen am Quellcode und öffnet die deutsche Oberfläche. Verwende beim nächsten Öffnen wieder die Datei **Taschenrechner.code-workspace**. Die Startkonfiguration ist darin gespeichert.

Hast du bereits die fertige **Taschenrechner.app**? Öffne sie im Finder per Doppelklick.

## Mac-App bedienen

Gib eine Formel in das Feld **Ausdruck** ein oder verwende die Tasten im Fenster. Drücke **Enter** oder **=**, um zu rechnen. Probiere zum Einstieg `2 + 3 * (4 - 1)`. Das Ergebnis ist `11`.

| Bedienelement | Funktion |
|---|---|
| **DEG** / **RAD** | Winkel in Grad oder Bogenmaß eingeben. Beim Start ist **DEG** aktiv. |
| **Ans** | Das letzte erfolgreiche Ergebnis in eine Formel einsetzen. |
| **M+** / **M−** | Das letzte Ergebnis zum Speicher addieren oder davon abziehen. |
| **MR** / **MC** | Den Speicherwert in die Formel einsetzen oder den Speichereintrag auf null setzen. |
| **C** / **⌫** | Das Eingabefeld leeren oder ein Zeichen löschen. |
| **x²** / **±** / **1/x** | Den Ausdruck quadrieren, sein Vorzeichen wechseln oder den Kehrwert bilden. |
| **Verlauf** | Frühere Berechnungen anzeigen. Ein Doppelklick übernimmt den gespeicherten Wert ins Eingabefeld. |
| **Ergebnis kopieren** | Das angezeigte Ergebnis in die Zwischenablage kopieren. |

### Beispielformeln

| Formel | Ergebnis |
|---|---:|
| `2^3^2` | `512` |
| `sqrt(81) + log(100)` | `11` |
| `ln(e)` | `1` |
| `1,5 + 2.5e0` | `4` |
| `sin(30)` im Gradmodus | `0,5` |
| `cos(pi)` im Bogenmaß | `-1` |

Verwende einen Stern für die Multiplikation, etwa `2*pi`. Potenzen werden von rechts gruppiert. Deshalb ergibt `2^3^2` den Wert `512`. Bei `-2^2` wird die Potenz vor dem Vorzeichen ausgewertet und das Ergebnis ist `-4`. Mit `(-2)^2` erhältst du `4`. `log` ist der Zehnerlogarithmus und `ln` der natürliche Logarithmus.

## Verlauf und Genauigkeit

| Version | Standardort für den Verlauf |
|---|---|
| Mac-App | `~/Library/Application Support/Wissenschaftlicher Taschenrechner/verlauf.tsv` |
| Terminalversion | `rechner-verlauf.tsv` im aktuellen Arbeitsverzeichnis |

Der Verlauf bleibt nach dem Beenden erhalten. `Ans` und der Speicher gelten für die laufende Sitzung. Der Rechenkern verwendet `double`. Die Anzeige rundet auf bis zu zwölf signifikante Stellen. Verlauf, `Ans` und der Speicher behalten den intern berechneten Wert.

## Mac-App selbst bauen

Führe die folgenden Befehle im Projektordner aus.

```sh
./build-macos-app.sh
open build/macos/Taschenrechner.app
```

Das Skript erstellt und signiert die Mac-App lokal für **Apple Silicon** und **Intel**. Die Oberfläche verwendet AppKit über Objective-C++. Mit `./run-macos-app.sh` kannst du die App bei Bedarf bauen und mit einem Befehl öffnen.

## Terminalversion bauen und starten

Verwende einen C++20-Compiler und CMake ab Version 3.20.

```sh
cmake -S . -B build
cmake --build build --config Release
```

Auf macOS und Linux startest du den Rechner mit `./build/taschenrechner`. Wenn du unter Windows den Visual-Studio-Generator verwendest, liegt das Programm unter `build\Release\taschenrechner.exe`. Bei einem Windows-Generator mit nur einer Konfiguration liegt es direkt im Ordner `build`.

Auf macOS und Linux kannst du den Rechner auch direkt mit Clang oder GCC bauen.

```sh
c++ -std=c++20 -Wall -Wextra -Wpedantic -Iinclude src/*.cpp -o taschenrechner
./taschenrechner
```

Gib `hilfe` für die Befehlsübersicht, `verlauf` für den Rechenverlauf oder `ende` zum Schließen ein. Im Terminal zeigt der Befehl `MR` den Speicherwert an. Verwende `MR` in einer Formel wie `MR * 2`, um damit weiterzurechnen. Den Speicherort für den Verlauf kannst du beim Start ändern.

```sh
./build/taschenrechner --verlauf mein-verlauf.tsv
```

## Tests ausführen

Nach dem CMake-Build prüft CTest den Rechenkern sowie die Terminalbedienung und den Verlauf nach einem Neustart.

```sh
ctest --test-dir build -C Release --output-on-failure
```

Den Test für den Rechenkern kannst du mit Clang oder GCC direkt ausführen.

```sh
c++ -std=c++20 -Wall -Wextra -Wpedantic -Iinclude \
  src/calculator.cpp src/history.cpp src/lexer.cpp src/parser.cpp \
  tests/rechner_tests.cpp -o rechner_tests
./rechner_tests
```

Auf dem Mac prüft ein separater Test das App-Fenster, die Tasten, die Winkeleinstellung und das Speichern des Verlaufs.

```sh
testordner="$(mktemp -d)"
xcrun clang++ -std=c++20 -fobjc-arc -framework Cocoa -Iinclude \
  tests/macos_app_tests.mm src/calculator.cpp src/history.cpp src/lexer.cpp src/parser.cpp \
  -o "$testordner/macos_app_tests"
"$testordner/macos_app_tests" "$testordner/verlauf.tsv"
```

## Hilfe beim Start

Wenn VS Code nur `calculator.cpp` mit `-std=c++11` kompiliert oder `rechner/calculator.hpp` nicht findet, öffne **Taschenrechner.code-workspace** und verwende im Editor **Code Runner → Run Code**. Die Projektkonfiguration baut das vollständige Programm mit C++20.

## Projektstruktur

| Datei oder Ordner | Aufgabe |
|---|---|
| [`include/rechner/`](include/rechner/) | Schnittstellen für den Rechenkern und den Verlauf |
| [`src/lexer.cpp`](src/lexer.cpp), [`src/parser.cpp`](src/parser.cpp) | Formeln zerlegen und Rechenreihenfolge auswerten |
| [`src/calculator.cpp`](src/calculator.cpp) | Wissenschaftliche Funktionen und Zahlenformatierung |
| [`src/history.cpp`](src/history.cpp) | Verlauf laden und speichern |
| [`src/main.cpp`](src/main.cpp) | Deutsches Terminalmenü |
| [`macos/`](macos/) | AppKit-Oberfläche, App-Informationen und Programmsymbol |
| [`tests/`](tests/) | Tests für Rechenkern, Terminal und Mac-Oberfläche |
| [`build-macos-app.sh`](build-macos-app.sh), [`run-macos-app.sh`](run-macos-app.sh) | Mac-App bauen und starten |
| [`CMakeLists.txt`](CMakeLists.txt) | Terminalversion und CTest-Tests konfigurieren |
