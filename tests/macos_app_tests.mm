#define RECHNER_UI_TEST
#import "../macos/main.mm"

#include <cstdio>

@interface CalculatorController (AppTests)
- (void)buildWindow;
- (NSString*)formulaText;
- (void)setFormulaText:(NSString*)value;
@end

namespace {

void require(BOOL condition, const char* message) {
    if (!condition) {
        throw std::runtime_error(message);
    }
}

NSView* findView(NSView* parent, NSString* name) {
    if ([[parent accessibilityLabel] isEqualToString:name]) {
        return parent;
    }
    for (NSView* child in parent.subviews) {
        NSView* found = findView(child, name);
        if (found) {
            return found;
        }
    }
    return nil;
}

void click(NSView* window, NSString* name) {
    NSView* candidate = findView(window, name);
    require([candidate isKindOfClass:NSButton.class], "Taste fehlt im Fenster");
    [(NSButton*)candidate performClick:nil];
}

void runTests(const std::filesystem::path& historyPath, NSString* screenshot) {
    NSApplication* app = NSApplication.sharedApplication;
    [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
    menuBar();

    CalculatorController* controller = [[CalculatorController alloc]
        initWithHistory:std::make_unique<rechner::History>(historyPath)];
    [controller buildWindow];
    NSWindow* window = app.windows.firstObject;
    NSView* root = window.contentView;
    [root layoutSubtreeIfNeeded];
    require(window && root, "Fenster fehlt");
    NSTextField* result = (NSTextField*)findView(root, @"Ergebnis");
    NSTextField* status = (NSTextField*)findView(root, @"Hinweise");
    NSTextField* formula = (NSTextField*)findView(root, @"Ausdruck");
    NSSegmentedControl* mode = (NSSegmentedControl*)findView(root, @"Winkelmodus");
    NSTableView* table = (NSTableView*)findView(root, @"Berechnungsverlauf");
    require(result && status && formula && mode && table, "Bedienelement fehlt");
    require(table.numberOfRows == 0, "Verlauf startet leer");
    require(NSWidth(formula.frame) > 400 && NSWidth(table.frame) > 200, "Fensteraufteilung fehlerhaft");

    click(root, @"Zwei");
    click(root, @"Addieren");
    click(root, @"Drei");
    click(root, @"Multiplizieren");
    click(root, @"Klammer öffnen");
    click(root, @"Vier");
    click(root, @"Subtrahieren");
    click(root, @"Eins");
    click(root, @"Klammer schließen");
    click(root, @"Berechnen");
    require([result.stringValue isEqualToString:@"11"], "Berechnung über Tasten fehlgeschlagen");
    require(table.numberOfRows == 1, "Berechnung fehlt im Verlauf");

    click(root, @"Ergebnis zum Speicher addieren");
    click(root, @"Ausdruck löschen");
    click(root, @"Speicherwert einsetzen");
    click(root, @"Multiplizieren");
    click(root, @"Zwei");
    click(root, @"Berechnen");
    require([result.stringValue isEqualToString:@"22"], "Speicherwert falsch");

    click(root, @"Addieren");
    click(root, @"Acht");
    click(root, @"Berechnen");
    require([result.stringValue isEqualToString:@"30"], "Weiterrechnen fehlgeschlagen");

    mode.selectedSegment = 1;
    [mode sendAction:mode.action to:mode.target];
    [controller setFormulaText:@"sin(π/2)"];
    require([controller control:formula textView:(NSTextView*)formula.currentEditor
                   doCommandBySelector:@selector(insertNewline:)], "Eingabetaste wird nicht verarbeitet");
    require([result.stringValue isEqualToString:@"1"], "RAD oder Tastatureingabe fehlgeschlagen");

    [controller setFormulaText:@"1÷0"];
    click(root, @"Berechnen");
    require([status.stringValue containsString:@"Division durch null"], "Deutsche Fehlermeldung fehlt");
    require(table.numberOfRows == 4, "Fehlgeschlagene Berechnung im Verlauf");

    const auto persisted = rechner::History(historyPath).entries();
    require(persisted.size() == 4, "Verlauf wurde nicht gespeichert");
    require(persisted.front().result == 11.0, "Erste Berechnung falsch gespeichert");
    require(persisted.back().mode == rechner::AngleMode::radians, "Winkelmodus fehlt im Verlauf");
    if (screenshot) {
        NSBitmapImageRep* image = [root bitmapImageRepForCachingDisplayInRect:root.bounds];
        [root cacheDisplayInRect:root.bounds toBitmapImageRep:image];
        NSData* png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        require([png writeToFile:screenshot atomically:YES], "Fensterbild konnte nicht gespeichert werden");
    }
    [window close];
}

}  // namespace

int main(int argc, char* argv[]) {
    @autoreleasepool {
        if (argc < 2 || argc > 3) {
            return 2;
        }
        try {
            runTests(argv[1], argc == 3 ? [NSString stringWithUTF8String:argv[2]] : nil);
            std::puts("Alle Tests für das macOS-Fenster, die Tasten und den Verlauf bestanden.");
            return 0;
        } catch (const std::exception& error) {
            std::fprintf(stderr, "App-Test fehlgeschlagen: %s\n", error.what());
            return 1;
        }
    }
}
