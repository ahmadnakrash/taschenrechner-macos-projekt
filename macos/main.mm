#import <Cocoa/Cocoa.h>

#include "rechner/calculator.hpp"
#include "rechner/history.hpp"

#include <cmath>
#include <iomanip>
#include <limits>
#include <locale>
#include <memory>
#include <sstream>
#include <utility>
#include <vector>

namespace {

enum class Tone { number, function, operation, primary };

enum class Action : NSInteger {
    insert, operation, calculate, clear, backspace, square, negate, reciprocal,
    memory_clear, memory_read, memory_add, memory_subtract
};

NSColor* adaptive(NSString* name, unsigned light, unsigned dark) {
    return [NSColor colorWithName:name dynamicProvider:^NSColor* (NSAppearance* appearance) {
        const auto best = [appearance bestMatchFromAppearancesWithNames:
                                       @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        const unsigned color = [best isEqualToString:NSAppearanceNameDarkAqua] ? dark : light;
        return [NSColor colorWithSRGBRed:((color >> 16) & 255) / 255.0
                                 green:((color >> 8) & 255) / 255.0
                                  blue:(color & 255) / 255.0 alpha:1.0];
    }];
}

NSString* text(std::string_view value) {
    return [[NSString alloc] initWithBytes:value.data() length:value.size() encoding:NSUTF8StringEncoding];
}

std::string utf8(NSString* value) {
    return {value.UTF8String, [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding]};
}

NSString* exactNumber(double value) {
    std::ostringstream stream;
    stream.imbue(std::locale::classic());
    stream << std::setprecision(std::numeric_limits<double>::max_digits10) << value;
    return text(stream.str());
}

NSTextField* label(NSString* value, NSFont* font, NSColor* color) {
    NSTextField* field = [NSTextField labelWithString:value];
    field.font = font;
    field.textColor = color;
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    return field;
}

NSStackView* stack(NSArray<NSView*>* views, NSUserInterfaceLayoutOrientation orientation, CGFloat spacing) {
    NSStackView* result = [NSStackView stackViewWithViews:views];
    result.orientation = orientation;
    result.distribution = NSStackViewDistributionFill;
    result.alignment = orientation == NSUserInterfaceLayoutOrientationVertical
        ? NSLayoutAttributeLeading : NSLayoutAttributeCenterY;
    result.spacing = spacing;
    result.translatesAutoresizingMaskIntoConstraints = NO;
    return result;
}

void pin(NSView* child, NSView* parent, CGFloat inset) {
    child.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:inset],
        [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-inset],
        [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:inset],
        [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-inset],
    ]];
}

void fillWidth(NSView* view, NSStackView* parent) {
    [view.widthAnchor constraintEqualToAnchor:parent.widthAnchor].active = YES;
}

NSBox* card(NSColor* background, NSColor* border) {
    NSBox* box = [[NSBox alloc] initWithFrame:NSZeroRect];
    box.boxType = NSBoxCustom;
    box.titlePosition = NSNoTitle;
    box.borderWidth = 1;
    box.cornerRadius = 16;
    box.borderColor = border;
    box.fillColor = background;
    box.contentViewMargins = NSZeroSize;
    return box;
}

struct Key {
    NSString* title;
    NSString* value;
    NSString* hint;
    Action action;
    Tone tone;
};

}  // namespace

@interface CalculatorKeyCell : NSButtonCell
@property(nonatomic) Tone tone;
@end

@implementation CalculatorKeyCell

- (void)drawBezelWithFrame:(NSRect)frame inView:(NSView*)view {
    NSColor* color;
    switch (self.tone) {
        case Tone::primary: color = adaptive(@"Ergebnistaste", 0x116958, 0x80DFBD); break;
        case Tone::operation: color = adaptive(@"Operatorflächen", 0xDFEDE8, 0x2A403B); break;
        case Tone::function: color = adaptive(@"Funktionsflächen", 0xE9EEEA, 0x2D3632); break;
        default: color = adaptive(@"Zahlenflächen", 0xFFFFFF, 0x353E39); break;
    }
    if (self.isHighlighted) {
        color = [color blendedColorWithFraction:0.18 ofColor:NSColor.labelColor];
    }
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame, 0.5, 0.5) xRadius:9 yRadius:9] fill];
}

@end

@interface CalculatorBackground : NSView
@end

@implementation CalculatorBackground

- (BOOL)isOpaque {
    return YES;
}

- (void)drawRect:(NSRect)dirty {
    [adaptive(@"Fensterfläche", 0xF5F7F3, 0x202723) setFill];
    NSRectFill(dirty);
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    self.needsDisplay = YES;
}

@end

@interface CalculatorController : NSObject <NSApplicationDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate>
- (instancetype)initWithHistory:(std::unique_ptr<rechner::History>)history;
@end

@implementation CalculatorController {
    NSWindow* _window;
    NSTextField* _formula;
    NSTextField* _result;
    NSTextField* _status;
    NSTextField* _memory;
    NSSegmentedControl* _mode;
    NSButton* _copy;
    NSTableView* _table;
    NSTextField* _empty;
    std::unique_ptr<rechner::History> _history;
    std::vector<rechner::HistoryEntry> _entries;
    rechner::CalculationContext _context;
    bool _nextEntry;
}

- (instancetype)initWithHistory:(std::unique_ptr<rechner::History>)history {
    self = [super init];
    if (self) {
        _history = std::move(history);
    }
    return self;
}

- (void)applicationDidFinishLaunching:(NSNotification*)notification {
    (void)notification;
    [self buildWindow];
    [_window center];
    [_window makeKeyAndOrderFront:nil];
    [_window makeFirstResponder:_formula];
    if (@available(macOS 14.0, *)) {
        [NSApp activate];
    } else {
        [NSApp activateIgnoringOtherApps:YES];
    }
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)application {
    (void)application;
    return YES;
}

- (void)buildWindow {
    _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 930, 600)
                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                          backing:NSBackingStoreBuffered defer:NO];
    _window.title = @"Taschenrechner";
    _window.releasedWhenClosed = NO;
    _window.contentMinSize = NSMakeSize(865, 580);
    _window.backgroundColor = adaptive(@"Fensterfläche", 0xF5F7F3, 0x202723);
    _window.titlebarAppearsTransparent = YES;
    _window.contentView = [[CalculatorBackground alloc] initWithFrame:_window.contentView.bounds];

    NSView* left = [self calculatorPanel];
    NSView* right = [self historyPanel];
    NSStackView* columns = stack(@[left, right], NSUserInterfaceLayoutOrientationHorizontal, 22);
    columns.alignment = NSLayoutAttributeTop;
    [columns setHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSView* body = _window.contentView;
    [body addSubview:columns];
    pin(columns, body, 23);
    [NSLayoutConstraint activateConstraints:@[
        [right.widthAnchor constraintEqualToConstant:267],
        [right.heightAnchor constraintEqualToAnchor:columns.heightAnchor],
    ]];

    if (_history) {
        [self reloadHistory];
    } else {
        [self setStatus:@"Das Verzeichnis für den Verlauf konnte nicht geöffnet werden." error:YES];
    }
}

- (NSView*)calculatorPanel {
    NSTextField* title = label(@"Wissenschaftlicher Taschenrechner",
                              [NSFont systemFontOfSize:24 weight:NSFontWeightSemibold], NSColor.labelColor);
    NSView* space = [NSView new];
    [space setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    _mode = [NSSegmentedControl segmentedControlWithLabels:@[@"DEG", @"RAD"]
                                             trackingMode:NSSegmentSwitchTrackingSelectOne
                                                     target:self action:@selector(changeMode:)];
    _mode.selectedSegment = 0;
    [_mode setWidth:46 forSegment:0];
    [_mode setWidth:46 forSegment:1];
    [_mode setToolTip:@"Winkelmodus wählen: Grad oder Bogenmaß"];
    [_mode setAccessibilityLabel:@"Winkelmodus"];
    NSStackView* header = stack(@[title, space, _mode], NSUserInterfaceLayoutOrientationHorizontal, 9);
    [header.heightAnchor constraintEqualToConstant:36].active = YES;

    NSView* screen = [self screen];
    NSView* keypad = [self keypad];
    _status = [NSTextField wrappingLabelWithString:@""];
    _status.font = [NSFont systemFontOfSize:13];
    _status.maximumNumberOfLines = 2;
    [_status setAccessibilityLabel:@"Hinweise"];
    [_status.heightAnchor constraintGreaterThanOrEqualToConstant:34].active = YES;

    NSStackView* left = stack(@[header, screen, keypad, _status], NSUserInterfaceLayoutOrientationVertical, 10);
    for (NSView* view in left.arrangedSubviews) {
        fillWidth(view, left);
    }
    return left;
}

- (NSView*)screen {
    NSBox* box = card(adaptive(@"Anzeigefläche", 0xFFFFFF, 0x181F1B),
                      adaptive(@"Anzeigerahmen", 0xDCE5DD, 0x36443D));
    NSTextField* caption = label(@"Ausdruck", [NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
                                NSColor.secondaryLabelColor);
    _memory = label(@"", [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium],
                    NSColor.secondaryLabelColor);
    _memory.alignment = NSTextAlignmentRight;
    [caption setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    [_memory setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView* labels = stack(@[caption, _memory], NSUserInterfaceLayoutOrientationHorizontal, 12);

    _formula = [NSTextField textFieldWithString:@""];
    _formula.placeholderString = @"z. B. 2 + 3 * (4 - 1)";
    _formula.font = [NSFont monospacedSystemFontOfSize:19 weight:NSFontWeightRegular];
    _formula.delegate = self;
    _formula.bordered = NO;
    _formula.drawsBackground = NO;
    _formula.focusRingType = NSFocusRingTypeNone;
    _formula.cell.scrollable = YES;
    [_formula setAccessibilityLabel:@"Ausdruck"];
    [_formula.heightAnchor constraintEqualToConstant:30].active = YES;

    _result = label(@"0", [NSFont monospacedDigitSystemFontOfSize:40 weight:NSFontWeightMedium],
                    adaptive(@"Ergebnisfarbe", 0x15382C, 0xA6EACF));
    _result.alignment = NSTextAlignmentRight;
    _result.selectable = YES;
    [_result setAccessibilityLabel:@"Ergebnis"];
    [_result setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                      forOrientation:NSLayoutConstraintOrientationHorizontal];
    _copy = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"doc.on.doc"
                                               accessibilityDescription:@"Ergebnis kopieren"]
                                target:self action:@selector(copyResult:)];
    _copy.bezelStyle = NSBezelStyleTexturedRounded;
    _copy.toolTip = @"Ergebnis kopieren";
    _copy.enabled = NO;
    [_copy setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView* resultRow = stack(@[_result, _copy], NSUserInterfaceLayoutOrientationHorizontal, 12);
    [resultRow.heightAnchor constraintEqualToConstant:48].active = YES;

    NSStackView* layout = stack(@[labels, _formula, resultRow], NSUserInterfaceLayoutOrientationVertical, 3);
    NSView* body = box.contentView;
    [body addSubview:layout];
    pin(layout, body, 12);
    for (NSView* view in layout.arrangedSubviews) {
        fillWidth(view, layout);
    }
    return box;
}

- (NSButton*)buttonForKey:(const Key&)key {
    NSButton* button = [[NSButton alloc] initWithFrame:NSZeroRect];
    CalculatorKeyCell* cell = [[CalculatorKeyCell alloc] initTextCell:key.title];
    cell.tone = key.tone;
    button.cell = cell;
    button.bordered = YES;
    [button setButtonType:NSButtonTypeMomentaryPushIn];
    button.focusRingType = NSFocusRingTypeExterior;
    button.target = self;
    button.action = @selector(pressKey:);
    button.tag = static_cast<NSInteger>(key.action);
    button.identifier = key.value;
    button.toolTip = key.hint;
    [button setAccessibilityLabel:key.hint];

    NSColor* color = key.tone == Tone::primary ? adaptive(@"Ergebnistastentext", 0xFFFFFF, 0x123C2E)
                                               : NSColor.labelColor;
    const CGFloat size = key.tone == Tone::function ? 14 : 18;
    button.attributedTitle = [[NSAttributedString alloc] initWithString:key.title attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: color,
    }];
    return button;
}

- (NSView*)keypad {
    using enum Action;
    const Tone fn = Tone::function;
    const Tone op = Tone::operation;
    const Tone num = Tone::number;
    const Key keys[][6] = {
        {{@"MC", @"", @"Speicher löschen", memory_clear, fn}, {@"MR", @"MR", @"Speicherwert einsetzen", memory_read, fn},
         {@"M+", @"", @"Ergebnis zum Speicher addieren", memory_add, fn}, {@"M−", @"", @"Ergebnis vom Speicher abziehen", memory_subtract, fn},
         {@"Ans", @"Ans", @"Letztes Ergebnis einsetzen", insert, fn}, {@"C", @"", @"Ausdruck löschen", clear, op}},
        {{@"sin", @"sin(", @"Sinus", insert, fn}, {@"cos", @"cos(", @"Kosinus", insert, fn},
         {@"tan", @"tan(", @"Tangens", insert, fn}, {@"ln", @"ln(", @"Natürlicher Logarithmus", insert, fn},
         {@"log", @"log(", @"Zehnerlogarithmus", insert, fn}, {@"⌫", @"", @"Zeichen löschen", backspace, op}},
        {{@"√", @"sqrt(", @"Quadratwurzel", insert, fn}, {@"x²", @"", @"Quadrieren", square, fn},
         {@"7", @"7", @"Sieben", insert, num}, {@"8", @"8", @"Acht", insert, num},
         {@"9", @"9", @"Neun", insert, num}, {@"÷", @"/", @"Dividieren", operation, op}},
        {{@"π", @"pi", @"Pi einsetzen", insert, fn}, {@"^", @"^", @"Potenz", operation, fn},
         {@"4", @"4", @"Vier", insert, num}, {@"5", @"5", @"Fünf", insert, num},
         {@"6", @"6", @"Sechs", insert, num}, {@"×", @"*", @"Multiplizieren", operation, op}},
        {{@"e", @"e", @"Eulersche Zahl einsetzen", insert, fn}, {@"(", @"(", @"Klammer öffnen", insert, fn},
         {@"1", @"1", @"Eins", insert, num}, {@"2", @"2", @"Zwei", insert, num},
         {@"3", @"3", @"Drei", insert, num}, {@"−", @"-", @"Subtrahieren", operation, op}},
        {{@")", @")", @"Klammer schließen", insert, fn}, {@"±", @"", @"Vorzeichen wechseln", negate, fn},
         {@"0", @"0", @"Null", insert, num}, {@",", @",", @"Dezimalkomma", insert, num},
         {@"1/x", @"", @"Kehrwert", reciprocal, fn}, {@"+", @"+", @"Addieren", operation, op}},
    };

    NSMutableArray<NSView*>* rows = [NSMutableArray array];
    for (const auto& rowKeys : keys) {
        NSMutableArray<NSView*>* buttons = [NSMutableArray array];
        for (const auto& key : rowKeys) {
            NSButton* button = [self buttonForKey:key];
            [button.heightAnchor constraintEqualToConstant:37].active = YES;
            [buttons addObject:button];
        }
        NSStackView* row = stack(buttons, NSUserInterfaceLayoutOrientationHorizontal, 8);
        row.distribution = NSStackViewDistributionFillEqually;
        [rows addObject:row];
    }
    NSButton* equals = [self buttonForKey:{@"=", @"", @"Berechnen", calculate, Tone::primary}];
    [equals.heightAnchor constraintEqualToConstant:43].active = YES;
    [rows addObject:equals];
    NSStackView* result = stack(rows, NSUserInterfaceLayoutOrientationVertical, 7);
    for (NSView* row in rows) {
        fillWidth(row, result);
    }
    return result;
}

- (NSView*)historyPanel {
    NSBox* box = card(adaptive(@"Verlaufsfläche", 0xECF1EA, 0x29332D),
                      adaptive(@"Verlaufsrahmen", 0xDCE5DD, 0x36443D));
    NSTextField* title = label(@"Verlauf", [NSFont systemFontOfSize:19 weight:NSFontWeightSemibold], NSColor.labelColor);
    NSTextField* hint = label(@"Doppelklick übernimmt den Wert.", [NSFont systemFontOfSize:12], NSColor.secondaryLabelColor);

    _table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    _table.style = NSTableViewStylePlain;
    _table.headerView = nil;
    _table.rowHeight = 53;
    _table.intercellSpacing = NSMakeSize(0, 3);
    _table.backgroundColor = NSColor.clearColor;
    _table.dataSource = self;
    _table.delegate = self;
    _table.target = self;
    _table.doubleAction = @selector(reuseHistory:);
    [_table setAccessibilityLabel:@"Berechnungsverlauf"];
    NSTableColumn* column = [[NSTableColumn alloc] initWithIdentifier:@"Berechnungen"];
    column.resizingMask = NSTableColumnAutoresizingMask;
    [_table addTableColumn:column];
    _table.columnAutoresizingStyle = NSTableViewFirstColumnOnlyAutoresizingStyle;

    NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.documentView = _table;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    NSView* list = [NSView new];
    [list addSubview:scroll];
    pin(scroll, list, 0);
    _empty = label(@"Noch keine Berechnungen", [NSFont systemFontOfSize:14], NSColor.secondaryLabelColor);
    _empty.translatesAutoresizingMaskIntoConstraints = NO;
    [list addSubview:_empty];
    [NSLayoutConstraint activateConstraints:@[
        [_empty.centerXAnchor constraintEqualToAnchor:list.centerXAnchor],
        [_empty.centerYAnchor constraintEqualToAnchor:list.centerYAnchor],
        [list.heightAnchor constraintGreaterThanOrEqualToConstant:100],
    ]];

    NSStackView* content = stack(@[title, list, hint], NSUserInterfaceLayoutOrientationVertical, 11);
    [title setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationVertical];
    [hint setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationVertical];
    NSView* body = box.contentView;
    [body addSubview:content];
    pin(content, body, 14);
    for (NSView* row in content.arrangedSubviews) {
        fillWidth(row, content);
    }
    return box;
}

- (void)setStatus:(NSString*)value error:(BOOL)error {
    _status.stringValue = value;
    _status.textColor = error ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
}

- (NSString*)formulaText {
    NSText* editor = _formula.currentEditor;
    return editor ? editor.string : _formula.stringValue;
}

- (void)setFormulaText:(NSString*)value {
    NSText* editor = _formula.currentEditor;
    if (editor) {
        editor.string = value;
        editor.selectedRange = NSMakeRange(value.length, 0);
    } else {
        _formula.stringValue = value;
        [_window makeFirstResponder:_formula];
        _formula.currentEditor.selectedRange = NSMakeRange(value.length, 0);
    }
}

- (void)changeMode:(NSSegmentedControl*)sender {
    _context.mode = sender.selectedSegment == 0 ? rechner::AngleMode::degrees : rechner::AngleMode::radians;
    [_window makeFirstResponder:_formula];
}

- (void)insert:(NSString*)value extendingResult:(BOOL)extend {
    if (_nextEntry) {
        [self setFormulaText:extend ? [@"Ans" stringByAppendingString:value] : value];
    } else {
        NSString* current = [self formulaText];
        NSText* editor = _formula.currentEditor;
        const NSRange range = editor ? editor.selectedRange : NSMakeRange(current.length, 0);
        if (editor) {
            [(NSTextView*)editor insertText:value replacementRange:range];
        } else {
            [self setFormulaText:[current stringByReplacingCharactersInRange:range withString:value]];
        }
    }
    _nextEntry = false;
    [self setStatus:@"" error:NO];
}

- (void)wrap:(NSString*)prefix suffix:(NSString*)suffix {
    NSString* current = [self formulaText];
    NSText* editor = _formula.currentEditor;
    if (_nextEntry || !current.length) {
        [self setFormulaText:_nextEntry ? [NSString stringWithFormat:@"%@Ans%@", prefix, suffix] : prefix];
    } else if (editor && editor.selectedRange.length) {
        NSString* selection = [current substringWithRange:editor.selectedRange];
        [(NSTextView*)editor insertText:[NSString stringWithFormat:@"%@%@%@", prefix, selection, suffix]
                      replacementRange:editor.selectedRange];
    } else {
        [self setFormulaText:[NSString stringWithFormat:@"%@%@%@", prefix, current, suffix]];
    }
    _nextEntry = false;
    [self setStatus:@"" error:NO];
}

- (void)pressKey:(NSButton*)sender {
    using enum Action;
    switch (static_cast<Action>(sender.tag)) {
        case insert: [self insert:sender.identifier extendingResult:NO]; break;
        case operation: [self insert:sender.identifier extendingResult:YES]; break;
        case calculate: [self calculate]; break;
        case clear: [self clearFormula]; break;
        case backspace:
            if (!_formula.currentEditor) {
                [_window makeFirstResponder:_formula];
                _formula.currentEditor.selectedRange = NSMakeRange([self formulaText].length, 0);
            }
            [_formula.currentEditor deleteBackward:nil];
            _nextEntry = false;
            [self setStatus:@"" error:NO];
            break;
        case square: [self wrap:@"(" suffix:@")^2"]; break;
        case negate: [self wrap:@"-(" suffix:@")"]; break;
        case reciprocal: [self wrap:@"1/(" suffix:@")"]; break;
        case memory_clear: [self updateMemory:0.0]; break;
        case memory_read: [self insert:@"MR" extendingResult:NO]; break;
        case memory_add: [self adjustMemory:1.0]; break;
        case memory_subtract: [self adjustMemory:-1.0]; break;
    }
}

- (void)clearFormula {
    [self setFormulaText:@""];
    _nextEntry = false;
    [self setStatus:@"" error:NO];
}

- (void)adjustMemory:(double)direction {
    if (!_context.last_result) {
        [self setStatus:@"Berechne zuerst einen Wert für den Speicher." error:YES];
        return;
    }
    const double value = _context.memory + direction * *_context.last_result;
    if (std::isfinite(value)) {
        [self updateMemory:value];
    } else {
        [self setStatus:@"Der Speicherwert liegt außerhalb des darstellbaren Bereichs." error:YES];
    }
}

- (void)updateMemory:(double)value {
    _context.memory = value;
    _memory.stringValue = [NSString stringWithFormat:@"Speicher  %@", text(rechner::format_number(value))];
    [self setStatus:@"" error:NO];
}

- (void)calculate {
    NSArray<NSString*>* lines = [[self formulaText] componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSString* original = [[lines componentsJoinedByString:@" "]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!original.length) {
        [self setStatus:@"Gib zuerst einen Ausdruck ein." error:NO];
        return;
    }
    NSString* normalized = original;
    for (NSArray<NSString*>* pair in @[@[@"×", @"*"], @[@"÷", @"/"], @[@"−", @"-"], @[@"π", @"pi"]]) {
        normalized = [normalized stringByReplacingOccurrencesOfString:pair[0] withString:pair[1]];
    }
    const auto formula = utf8(normalized);
    try {
        const double value = rechner::evaluate(formula, _context);
        _context.last_result = value;
        _result.stringValue = text(rechner::format_number(value));
        _copy.enabled = YES;
        _nextEntry = true;
        [_window makeFirstResponder:_formula];
        _formula.currentEditor.selectedRange = NSMakeRange(0, [self formulaText].length);
        [self setStatus:@"" error:NO];
        if (_history) {
            try {
                _history->append({utf8(original), value, _context.mode});
                [self reloadHistory];
            } catch (const std::exception&) {
                [self setStatus:@"Der Verlauf konnte nicht gespeichert werden." error:YES];
            }
        } else {
            [self setStatus:@"Der Verlauf konnte nicht gespeichert werden." error:YES];
        }
    } catch (const rechner::CalculationError& error) {
        [self setStatus:text(error.what()) error:YES];
    }
}

- (void)copyResult:(id)sender {
    (void)sender;
    if (!_context.last_result) {
        return;
    }
    NSPasteboard* clipboard = NSPasteboard.generalPasteboard;
    [clipboard clearContents];
    if ([clipboard setString:_result.stringValue forType:NSPasteboardTypeString]) {
        [self setStatus:@"Ergebnis kopiert." error:NO];
    }
}

- (void)reloadHistory {
    try {
        _entries = _history->entries();
        [_table reloadData];
        _empty.hidden = !_entries.empty();
    } catch (const std::exception&) {
        [self setStatus:@"Der Verlauf konnte nicht geladen werden." error:YES];
    }
}

- (NSInteger)numberOfRowsInTableView:(NSTableView*)tableView {
    (void)tableView;
    return static_cast<NSInteger>(_entries.size());
}

- (NSView*)tableView:(NSTableView*)tableView viewForTableColumn:(NSTableColumn*)column row:(NSInteger)row {
    (void)tableView;
    (void)column;
    const auto& entry = _entries[_entries.size() - static_cast<std::size_t>(row) - 1];
    NSView* holder = [NSView new];
    NSTextField* expression = label(text(entry.expression), [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular],
                                    NSColor.secondaryLabelColor);
    expression.toolTip = text(entry.expression);
    NSTextField* result = label(text(rechner::format_number(entry.result)),
                                [NSFont monospacedDigitSystemFontOfSize:19 weight:NSFontWeightMedium], NSColor.labelColor);
    NSTextField* mode = label(text(rechner::mode_label(entry.mode)), [NSFont systemFontOfSize:11 weight:NSFontWeightMedium],
                              NSColor.secondaryLabelColor);
    [mode setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView* footer = stack(@[result, mode], NSUserInterfaceLayoutOrientationHorizontal, 8);
    NSStackView* content = stack(@[expression, footer], NSUserInterfaceLayoutOrientationVertical, 4);
    [holder addSubview:content];
    pin(content, holder, 6);
    fillWidth(expression, content);
    fillWidth(footer, content);
    return holder;
}

- (void)reuseHistory:(id)sender {
    (void)sender;
    const NSInteger row = _table.clickedRow;
    if (row < 0 || static_cast<std::size_t>(row) >= _entries.size()) {
        return;
    }
    [self insert:exactNumber(_entries[_entries.size() - static_cast<std::size_t>(row) - 1].result) extendingResult:NO];
}

- (void)controlTextDidChange:(NSNotification*)notification {
    (void)notification;
    _nextEntry = false;
    [self setStatus:@"" error:NO];
}

- (BOOL)control:(NSControl*)control textView:(NSTextView*)editor doCommandBySelector:(SEL)command {
    (void)control;
    (void)editor;
    if (command == @selector(insertNewline:)) {
        [self calculate];
        return YES;
    }
    if (command == @selector(cancelOperation:)) {
        [self clearFormula];
        return YES;
    }
    return NO;
}

@end

namespace {

void addMenuItem(NSMenu* menu, NSString* name, NSString* action, NSString* key) {
    [menu addItemWithTitle:name action:NSSelectorFromString(action) keyEquivalent:key];
}

void menuBar() {
    NSMenu* bar = [[NSMenu alloc] initWithTitle:@""];
    NSMenuItem* program = [bar addItemWithTitle:@"Taschenrechner" action:nil keyEquivalent:@""];
    program.submenu = [[NSMenu alloc] initWithTitle:@"Taschenrechner"];
    addMenuItem(program.submenu, @"Taschenrechner ausblenden", @"hide:", @"h");
    [program.submenu addItem:NSMenuItem.separatorItem];
    addMenuItem(program.submenu, @"Taschenrechner beenden", @"terminate:", @"q");

    NSMenuItem* edit = [bar addItemWithTitle:@"Bearbeiten" action:nil keyEquivalent:@""];
    edit.submenu = [[NSMenu alloc] initWithTitle:@"Bearbeiten"];
    addMenuItem(edit.submenu, @"Rückgängig", @"undo:", @"z");
    addMenuItem(edit.submenu, @"Ausschneiden", @"cut:", @"x");
    addMenuItem(edit.submenu, @"Kopieren", @"copy:", @"c");
    addMenuItem(edit.submenu, @"Einsetzen", @"paste:", @"v");
    addMenuItem(edit.submenu, @"Alles auswählen", @"selectAll:", @"a");
    NSApp.mainMenu = bar;
}

#ifndef RECHNER_UI_TEST
std::unique_ptr<rechner::History> localHistory() {
    NSFileManager* files = NSFileManager.defaultManager;
    NSURL* support = [files URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask
                          appropriateForURL:nil create:YES error:nil];
    NSURL* folder = [support URLByAppendingPathComponent:@"Wissenschaftlicher Taschenrechner" isDirectory:YES];
    if (!folder || ![files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil]) {
        return nullptr;
    }
    NSURL* path = [folder URLByAppendingPathComponent:@"verlauf.tsv" isDirectory:NO];
    return std::make_unique<rechner::History>(path.fileSystemRepresentation);
}
#endif

}  // namespace

#ifndef RECHNER_UI_TEST
int main() {
    @autoreleasepool {
        NSApplication* application = NSApplication.sharedApplication;
        [application setActivationPolicy:NSApplicationActivationPolicyRegular];
        menuBar();
        CalculatorController* controller = [[CalculatorController alloc] initWithHistory:localHistory()];
        application.delegate = controller;
        [application run];
    }
    return 0;
}
#endif
