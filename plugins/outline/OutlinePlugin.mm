// "Outline" plugin for the macOS port: lists the headings of the focused
// editor (Markdown ATX `#` and Setext headings outside fenced code
// blocks, plus HTML <h1>…<h6>) in a window; clicking a row jumps to the
// heading via the host's NPPM_GOTOEDITOR call. While the window is open
// it rescans live on editor changes (debounced, via beNotified).
//
// Menu command (Plugins > Outline):
//   Toggle Outline - show/hide the outline window
//
// The scan core is exported for the host test:
//   OutlineScanText(text) -> malloc'd "line\tlevel\theading text\n" lines
// (caller frees with free()).
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/Outline.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface OutlineTableDataSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, strong) NSArray<NSDictionary *> *rows;
@end

@interface OutlineDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  auto isSpace = [](char c) { return c == ' ' || c == '\t' || c == '\r'; };
  while (b < e && isSpace(s[b])) b++;
  while (e > b && isSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

std::string LowerAscii(std::string s) {
  for (char &c : s) c = (char)std::tolower((unsigned char)c);
  return s;
}

// Strips HTML tags from a fragment like "A <em>b</em> C" -> "A b C".
std::string StripTags(const std::string &s) {
  std::string out;
  bool inTag = false;
  for (char c : s) {
    if (c == '<') inTag = true;
    if (inTag) {
      if (c == '>') inTag = false;
      continue;
    }
    out += c;
  }
  return Trim(out);
}

struct Heading {
  int line = 0;
  int level = 0;
  std::string text;
};

std::vector<Heading> ScanHeadings(const std::string &text) {
  std::vector<Heading> headings;
  std::vector<std::string> lines;
  size_t start = 0;
  while (start <= text.size()) {
    size_t nl = text.find('\n', start);
    std::string line = text.substr(start, nl == std::string::npos
                                              ? std::string::npos
                                              : nl - start);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    lines.push_back(line);
    if (nl == std::string::npos) break;
    start = nl + 1;
  }

  bool inFence = false;
  for (size_t i = 0; i < lines.size(); i++) {
    const std::string &line = lines[i];
    int lineNo = (int)i + 1;
    std::string trimmed = Trim(line);

    // Fenced code blocks hide headings.
    if (trimmed.rfind("```", 0) == 0) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;

    // HTML headings (single-line): <h1..h6 ...>text</hN>
    {
      std::string lower = LowerAscii(trimmed);
      if (lower.rfind("<h", 0) == 0 && trimmed.size() > 2 &&
          trimmed[2] >= '1' && trimmed[2] <= '6') {
        int level = trimmed[2] - '0';
        size_t openEnd = trimmed.find('>');
        if (openEnd != std::string::npos) {
          std::string rest = trimmed.substr(openEnd + 1);
          std::string closeTag = "</h" + std::to_string(level) + ">";
          size_t closePos = LowerAscii(rest).find(closeTag);
          std::string inner =
              closePos == std::string::npos ? rest : rest.substr(0, closePos);
          std::string plain = StripTags(inner);
          if (!plain.empty()) headings.push_back({lineNo, level, plain});
          continue;
        }
      }
    }

    // Markdown ATX headings: up to 3 leading spaces, 1-6 '#', then space.
    {
      size_t p = 0;
      int spaces = 0;
      while (p < line.size() && line[p] == ' ' && spaces < 4) {
        p++;
        spaces++;
      }
      if (spaces <= 3) {
        size_t hashes = 0;
        while (p + hashes < line.size() && line[p + hashes] == '#') hashes++;
        if (hashes >= 1 && hashes <= 6 &&
            (p + hashes >= line.size() || line[p + hashes] == ' ' ||
             line[p + hashes] == '\t')) {
          std::string rest = Trim(line.substr(p + hashes));
          while (!rest.empty() && rest.back() == '#') rest.pop_back();
          rest = Trim(rest);
          if (!rest.empty())
            headings.push_back({lineNo, (int)hashes, rest});
          continue;
        }
      }
    }

    // Setext headings: text line underlined by === (level 1) or --- (2).
    if (!trimmed.empty() && i + 1 < lines.size()) {
      std::string next = Trim(lines[i + 1]);
      auto allSame = [&](char c) {
        if (next.empty()) return false;
        for (char ch : next)
          if (ch != c) return false;
        return true;
      };
      int level = allSame('=') ? 1 : allSame('-') ? 2 : 0;
      if (level > 0) {
        // Skip if the "text" line is itself a list item or quote.
        char first = trimmed[0];
        if (first != '-' && first != '*' && first != '+' && first != '>' &&
            !std::isdigit((unsigned char)first))
          headings.push_back({lineNo, level, trimmed});
        i++;  // consume the underline
        continue;
      }
    }
  }
  return headings;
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
  return buffer.substr(0, (size_t)got);
}

NSWindow *g_window = nil;
NSTableView *g_table = nil;
OutlineTableDataSource *g_dataSource = nil;
OutlineDebouncer *g_debouncer = nil;
bool g_suppressJump = false;

void Rescan() {
  if (!g_window || !g_table || !g_dataSource) return;
  NSMutableArray *rows = [NSMutableArray array];
  for (const Heading &h : ScanHeadings(FocusedEditorText())) {
    std::string indent((size_t)(h.level - 1) * 2, ' ');
    std::string shown = indent + h.text;
    [rows addObject:@{
      @"line" : @(h.line),
      @"level" : @(h.level),
      @"text" : [NSString stringWithUTF8String:shown.c_str()],
    }];
  }
  g_dataSource.rows = rows;
  g_suppressJump = YES;
  [g_table reloadData];
  g_suppressJump = NO;
}

void ScheduleRefresh() {
  if (!g_debouncer) g_debouncer = [[OutlineDebouncer alloc] init];
  [NSObject cancelPreviousPerformRequestsWithTarget:g_debouncer
                                           selector:@selector(refresh:)
                                             object:nil];
  [g_debouncer performSelector:@selector(refresh:)
                    withObject:nil
                    afterDelay:0.25];
}

void ToggleOutline(void *) {
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 620, 460);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Outline";
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:rect];
    scroll.hasVerticalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    g_dataSource = [[OutlineTableDataSource alloc] init];
    g_table.dataSource = g_dataSource;
    g_table.delegate = g_dataSource;
    scroll.documentView = g_table;
    [g_window.contentView addSubview:scroll];
    auto addColumn = [&](NSString *ident, NSString *title, CGFloat width) {
      NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:ident];
      col.title = title;
      col.width = width;
      [g_table addTableColumn:col];
    };
    addColumn(@"level", @"Level", 64);
    addColumn(@"text", @"Heading", 460);
    addColumn(@"line", @"Line", 70);
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  Rescan();
}

NppFuncItem g_funcs[] = {
    {"Toggle Outline", 0, nullptr, ToggleOutline},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation OutlineDebouncer
- (void)refresh:(id)sender {
  Rescan();
}
@end

@implementation OutlineTableDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return (NSInteger)self.rows.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  NSDictionary *m = self.rows[(NSUInteger)row];
  NSString *ident = tableColumn.identifier;
  if ([ident isEqualToString:@"level"])
    return [NSString stringWithFormat:@"H%@", m[@"level"]];
  if ([ident isEqualToString:@"text"]) return m[@"text"];
  if ([ident isEqualToString:@"line"])
    return [NSString stringWithFormat:@"%@", m[@"line"]];
  return @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
  if (g_suppressJump) return;
  NSInteger row = g_table.selectedRow;
  if (row < 0 || row >= (NSInteger)self.rows.count) return;
  if (!g_data.sendMessage) return;
  intptr_t index =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTEDITORINDEX, 0, 0);
  if (index < 0) return;
  NSDictionary *m = self.rows[(NSUInteger)row];
  g_data.sendMessage(g_data.nppHandle, NPPM_GOTOEDITOR, (uintptr_t)index,
                     [m[@"line"] longLongValue]);
}

@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported scan core for the host test (caller frees with free()).
extern "C" char *OutlineScanText(const char *text) {
  std::string out;
  for (const Heading &h : ScanHeadings(text ? text : "")) {
    out += std::to_string(h.line);
    out += "\t";
    out += std::to_string(h.level);
    out += "\t";
    out += h.text;
    out += "\n";
  }
  char *result = (char *)std::malloc(out.size() + 1);
  if (result) std::memcpy(result, out.c_str(), out.size() + 1);
  return result;
}

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == NPPN_FILECLOSED ||
      code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
