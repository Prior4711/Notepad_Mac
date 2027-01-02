// "Regex Tester" plugin for the macOS port: try a regular expression
// against text (by default the focused editor's selection/document,
// live-followed while the window is open) and list every match with its
// capture groups. Matching uses NSRegularExpression (ICU syntax).
//
// Menu command (Plugins > RegexTester):
//   Toggle Regex Tester - show/hide the tester window
//
// The matching core is exported for the host test:
//   RegexTestMatches(pattern, text, options) -> malloc'd lines
//     "<start>-<end>\t<group0>\x1f<group1>\x1f...\n" per match, or NULL
//     when the pattern is invalid. options bits: 1 = case-insensitive,
//     2 = multiline ^$, 4 = dot matches newline.
//   RegexLastError() -> malloc'd description of the last pattern error,
//     or an empty string when the last call succeeded.
// (Returned strings are caller-freed with free().)
//
// Build: compiled by scripts/build.sh into
// Contents/PlugIns/RegexTester.dylib (or build manually as a .dylib and
// drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface RegexTesterTarget : NSObject <NSTextFieldDelegate>
- (void)patternChanged:(id)sender;
- (void)optionChanged:(id)sender;
- (void)loadFromEditor:(id)sender;
- (void)followChanged:(id)sender;
@end

@interface RegexDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

NSRegularExpressionOptions IcuOptions(long long options) {
  NSRegularExpressionOptions opts = 0;
  if (options & 1) opts |= NSRegularExpressionCaseInsensitive;
  if (options & 2) opts |= NSRegularExpressionAnchorsMatchLines;
  if (options & 4) opts |= NSRegularExpressionDotMatchesLineSeparators;
  return opts;
}

std::string g_lastError;

std::string EscapeForOutput(const std::string &s) {
  std::string out;
  for (char c : s) {
    if (c == '\n') out += "\\n";
    else if (c == '\t') out += "\\t";
    else if (c == '\r') out += "\\r";
    else if (c == '\x1f') out += ' ';
    else out += c;
  }
  return out;
}

// Returns false when the pattern is invalid (error in g_lastError).
bool RunMatches(const std::string &pattern, const std::string &text,
                long long options, std::string &out) {
  g_lastError.clear();
  out.clear();
  NSString *patternStr = [NSString stringWithUTF8String:pattern.c_str()];
  NSString *textStr = [NSString stringWithUTF8String:text.c_str()];
  if (!patternStr || !textStr) {
    g_lastError = "invalid UTF-8 input";
    return false;
  }
  NSError *error = nil;
  NSRegularExpression *regex = [NSRegularExpression
      regularExpressionWithPattern:patternStr
                           options:IcuOptions(options)
                             error:&error];
  if (!regex) {
    g_lastError = error.localizedDescription.UTF8String ?: "invalid pattern";
    return false;
  }
  NSArray<NSTextCheckingResult *> *matches =
      [regex matchesInString:textStr
                     options:0
                       range:NSMakeRange(0, textStr.length)];
  for (NSTextCheckingResult *m in matches) {
    out += std::to_string(m.range.location);
    out += "-";
    out += std::to_string(m.range.location + m.range.length);
    out += "\t";
    std::string line;
    for (NSUInteger g = 0; g < m.numberOfRanges; g++) {
      if (g) line += "\x1f";
      NSRange r = [m rangeAtIndex:g];
      if (r.location != NSNotFound && r.length > 0) {
        NSString *part = [textStr substringWithRange:r];
        line += EscapeForOutput(part.UTF8String ?: "");
      }
    }
    out += line;
    out += "\n";
  }
  return true;
}

intptr_t SendTo(intptr_t handle, unsigned int msg, uintptr_t w, intptr_t l) {
  return g_data.sendMessage((void *)handle, msg, w, l);
}

std::string FocusedEditorText() {
  if (!g_data.sendMessage) return "";
  intptr_t handle =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTSCINTILLA, 0, 0);
  if (!handle && g_data.scintillaMainHandle)
    handle = (intptr_t)g_data.scintillaMainHandle;
  if (!handle) return "";
  intptr_t len = SendTo(handle, kSciGetLength, 0, 0);
  if (len <= 0) return "";
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = SendTo(handle, kSciGetText, (uintptr_t)len + 1,
                        (intptr_t)buffer.data());
  if (got < 0) got = 0;
  if (got > len) got = len;
  std::string doc = buffer.substr(0, (size_t)got);
  intptr_t selStart = SendTo(handle, kSciGetSelectionStart, 0, 0);
  intptr_t selEnd = SendTo(handle, kSciGetSelectionEnd, 0, 0);
  if (selEnd > selStart && selStart >= 0 && selEnd <= (intptr_t)doc.size())
    return doc.substr((size_t)selStart, (size_t)(selEnd - selStart));
  return doc;
}

NSWindow *g_window = nil;
NSTextField *g_patternField = nil;
NSButton *g_caseCheck = nil;
NSButton *g_multiCheck = nil;
NSButton *g_dotAllCheck = nil;
NSButton *g_followCheck = nil;
NSTextField *g_errorLabel = nil;
NSTextView *g_testView = nil;
NSTextView *g_resultView = nil;
NSTextField *g_statusLabel = nil;
RegexTesterTarget *g_target = nil;
RegexTesterTarget *g_debouncer = nil;

long long CurrentOptions() {
  long long opts = 0;
  if (g_caseCheck.state == NSControlStateValueOn) opts |= 1;
  if (g_multiCheck.state == NSControlStateValueOn) opts |= 2;
  if (g_dotAllCheck.state == NSControlStateValueOn) opts |= 4;
  return opts;
}

void Retest() {
  if (!g_window || !g_patternField || !g_testView || !g_resultView) return;
  std::string pattern = g_patternField.stringValue.UTF8String ?: "";
  std::string text = g_testView.string.UTF8String ?: "";
  if (pattern.empty()) {
    g_errorLabel.stringValue = @"";
    g_resultView.string = @"";
    g_statusLabel.stringValue = @"Enter a pattern above.";
    return;
  }
  std::string out;
  if (!RunMatches(pattern, text, CurrentOptions(), out)) {
    g_errorLabel.stringValue =
        [NSString stringWithFormat:@"Invalid pattern: %s",
                                   g_lastError.c_str()];
    g_resultView.string = @"";
    g_statusLabel.stringValue = @"";
    return;
  }
  g_errorLabel.stringValue = @"";
  g_resultView.string = [NSString stringWithUTF8String:out.c_str()] ?: @"";
  long count = 0;
  for (char c : out)
    if (c == '\n') count++;
  g_statusLabel.stringValue =
      [NSString stringWithFormat:@"%ld match(es)", count];
}

void LoadFromEditor() {
  if (!g_testView) return;
  std::string text = FocusedEditorText();
  NSString *nsText = [NSString stringWithUTF8String:text.c_str()];
  if (![g_testView.string isEqualToString:nsText ?: @""])
    g_testView.string = nsText ?: @"";
}

void ToggleRegexTester(void *) {
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    if (!g_target) g_target = [[RegexTesterTarget alloc] init];
    NSRect rect = NSMakeRect(0, 0, 780, 540);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Regex Tester";

    NSTextField *patLabel = [NSTextField labelWithString:@"Pattern:"];
    patLabel.frame = NSMakeRect(16, 496, 70, 20);
    [g_window.contentView addSubview:patLabel];
    g_patternField = [[NSTextField alloc] initWithFrame:NSMakeRect(90, 492, 674, 28)];
    g_patternField.font = [NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightRegular];
    g_patternField.placeholderString = @"e.g. (\\w+)@(\\w+)";
    g_patternField.target = g_target;
    g_patternField.action = @selector(patternChanged:);
    g_patternField.delegate = g_target;
    [g_window.contentView addSubview:g_patternField];

    auto optionCheckbox = [&](NSString *title, CGFloat x) {
      NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x, 464, 180, 22)];
      b.title = title;
      b.buttonType = NSButtonTypeSwitch;
      b.state = NSControlStateValueOff;
      b.target = g_target;
      b.action = @selector(optionChanged:);
      [g_window.contentView addSubview:b];
      return b;
    };
    g_caseCheck = optionCheckbox(@"Case insensitive (i)", 16);
    g_multiCheck = optionCheckbox(@"Multiline ^$ (m)", 210);
    g_dotAllCheck = optionCheckbox(@"Dot matches newline (s)", 420);

    g_followCheck = [[NSButton alloc] initWithFrame:NSMakeRect(610, 464, 154, 22)];
    g_followCheck.title = @"Follow focused editor";
    g_followCheck.buttonType = NSButtonTypeSwitch;
    g_followCheck.state = NSControlStateValueOn;
    g_followCheck.target = g_target;
    g_followCheck.action = @selector(followChanged:);
    [g_window.contentView addSubview:g_followCheck];

    g_errorLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 440, 748, 20)];
    g_errorLabel.editable = NO;
    g_errorLabel.selectable = NO;
    g_errorLabel.drawsBackground = NO;
    g_errorLabel.textColor = [NSColor systemRedColor];
    [g_window.contentView addSubview:g_errorLabel];

    NSTextField *testLabel = [NSTextField labelWithString:@"Test text:"];
    testLabel.frame = NSMakeRect(16, 414, 120, 20);
    [g_window.contentView addSubview:testLabel];
    NSScrollView *testScroll = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(16, 300, 748, 108)];
    testScroll.hasVerticalScroller = YES;
    testScroll.borderType = NSBezelBorder;
    g_testView = [[NSTextView alloc] initWithFrame:testScroll.bounds];
    g_testView.font = [NSFont monospacedSystemFontOfSize:12.5 weight:NSFontWeightRegular];
    testScroll.documentView = g_testView;
    [g_window.contentView addSubview:testScroll];

    NSTextField *resLabel = [NSTextField labelWithString:@"Matches (range, groups separated by ␟):"];
    resLabel.frame = NSMakeRect(16, 272, 420, 20);
    [g_window.contentView addSubview:resLabel];
    g_statusLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(540, 272, 224, 20)];
    g_statusLabel.alignment = NSTextAlignmentRight;
    g_statusLabel.editable = NO;
    g_statusLabel.drawsBackground = NO;
    [g_window.contentView addSubview:g_statusLabel];

    NSScrollView *resScroll = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(16, 16, 748, 246)];
    resScroll.hasVerticalScroller = YES;
    resScroll.borderType = NSBezelBorder;
    g_resultView = [[NSTextView alloc] initWithFrame:resScroll.bounds];
    g_resultView.editable = NO;
    g_resultView.font = [NSFont monospacedSystemFontOfSize:12.5 weight:NSFontWeightRegular];
    resScroll.documentView = g_resultView;
    [g_window.contentView addSubview:resScroll];

    NSButton *loadButton = [[NSButton alloc] initWithFrame:NSMakeRect(150, 414, 170, 24)];
    loadButton.title = @"Use Editor Text";
    loadButton.bezelStyle = NSBezelStyleRounded;
    loadButton.target = g_target;
    loadButton.action = @selector(loadFromEditor:);
    [g_window.contentView addSubview:loadButton];

    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  LoadFromEditor();
  Retest();
}

NppFuncItem g_funcs[] = {
    {"Toggle Regex Tester", 0, nullptr, ToggleRegexTester},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation RegexTesterTarget

- (void)controlTextDidChange:(NSNotification *)notification {
  Retest();
}

- (void)patternChanged:(id)sender {
  Retest();
}

- (void)optionChanged:(id)sender {
  Retest();
}

- (void)loadFromEditor:(id)sender {
  LoadFromEditor();
  Retest();
}

- (void)followChanged:(id)sender {
  if (g_followCheck.state == NSControlStateValueOn) {
    LoadFromEditor();
    Retest();
  }
}

@end

@implementation RegexDebouncer
- (void)refresh:(id)sender {
  if (g_followCheck.state == NSControlStateValueOn) LoadFromEditor();
  Retest();
}
@end

namespace {
void ScheduleRefresh() {
  static RegexDebouncer *debouncer = nil;
  if (!debouncer) debouncer = [[RegexDebouncer alloc] init];
  [NSObject cancelPreviousPerformRequestsWithTarget:debouncer
                                           selector:@selector(refresh:)
                                             object:nil];
  [debouncer performSelector:@selector(refresh:)
                  withObject:nil
                  afterDelay:0.25];
}
}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

namespace {
char *CopyOut(const std::string &s) {
  char *out = (char *)std::malloc(s.size() + 1);
  if (out) std::memcpy(out, s.c_str(), s.size() + 1);
  return out;
}
}  // namespace

// Exported matching core for the host test (caller frees with free();
// RegexTestMatches returns NULL for an invalid pattern).
extern "C" char *RegexTestMatches(const char *pattern, const char *text,
                                  long long options) {
  std::string out;
  if (!RunMatches(pattern ? pattern : "", text ? text : "", options, out))
    return nullptr;
  return CopyOut(out);
}

extern "C" char *RegexLastError(void) { return CopyOut(g_lastError); }

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == NPPN_FILECLOSED ||
      code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
