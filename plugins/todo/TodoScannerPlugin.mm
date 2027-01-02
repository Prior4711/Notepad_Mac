// "TODO Scanner" plugin for the macOS port: scans all open editors for
// TODO/FIXME/HACK/XXX markers and lists them in a window (tag, file,
// line, text). Clicking a row jumps to the occurrence (via the host's
// NPPM_GOTOEDITOR call). While the window is open it rescans live on
// editor changes (debounced, via beNotified).
//
// Menu command (Plugins > TodoScanner):
//   Scan for TODOs - open the scanner window and rescan
//
// The scan core is exported for the host test:
//   TodoScanText(text) -> malloc'd "line\tTAG\ttrimmed line\n" per match
// (caller frees with free()).
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/TodoScanner.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface TodoTableDataSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, strong) NSArray<NSDictionary *> *rows;
@end

@interface TodoDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

const char *kTags[] = {"TODO", "FIXME", "HACK", "XXX"};

std::string UpperAscii(const std::string &s) {
  std::string out = s;
  for (char &c : out) c = (char)std::toupper((unsigned char)c);
  return out;
}

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && (s[b] == ' ' || s[b] == '\t' || s[b] == '\r')) b++;
  while (e > b && (s[e - 1] == ' ' || s[e - 1] == '\t' || s[e - 1] == '\r')) e--;
  return s.substr(b, e - b);
}

// First marker tag on a line (case-insensitive, bounded by non-letters),
// returned in canonical uppercase; empty when the line has none.
std::string TagOnLine(const std::string &line) {
  std::string up = UpperAscii(line);
  for (const char *tag : kTags) {
    std::string needle = tag;
    size_t pos = 0;
    while ((pos = up.find(needle, pos)) != std::string::npos) {
      bool beforeOk = pos == 0 ||
                      !(std::isalpha((unsigned char)up[pos - 1]) ||
                        up[pos - 1] == '_');
      size_t after = pos + needle.size();
      bool afterOk = after >= up.size() ||
                     !(std::isalpha((unsigned char)up[after]) ||
                       up[after] == '_');
      if (beforeOk && afterOk) return needle;
      pos++;
    }
  }
  return "";
}

struct TodoHit {
  int line = 0;
  std::string tag;
  std::string text;  // trimmed line, capped
};

std::vector<TodoHit> ScanText(const std::string &text) {
  std::vector<TodoHit> hits;
  size_t start = 0;
  int lineNo = 1;
  while (start <= text.size()) {
    size_t nl = text.find('\n', start);
    std::string line = text.substr(start, nl == std::string::npos
                                              ? std::string::npos
                                              : nl - start);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    std::string tag = TagOnLine(line);
    if (!tag.empty()) {
      std::string snippet = Trim(line);
      if (snippet.size() > 200) snippet = snippet.substr(0, 200);
      hits.push_back({lineNo, tag, snippet});
    }
    if (nl == std::string::npos) break;
    start = nl + 1;
    lineNo++;
  }
  return hits;
}

std::string QueryEditorText(unsigned int msg, intptr_t index) {
  if (!g_data.sendMessage) return "";
  intptr_t need = g_data.sendMessage(g_data.nppHandle, msg, (uintptr_t)index, 0);
  if (need <= 0) return "";
  std::string buffer((size_t)need + 1, '\0');
  intptr_t got = g_data.sendMessage(g_data.nppHandle, msg, (uintptr_t)index,
                                    reinterpret_cast<intptr_t>(buffer.data()));
  if (got < 0) got = 0;
  if (got > need) got = need;
  return buffer.substr(0, (size_t)got);
}

NSWindow *g_window = nil;
NSTableView *g_table = nil;
TodoTableDataSource *g_dataSource = nil;
TodoDebouncer *g_debouncer = nil;
bool g_suppressJump = false;

void Rescan() {
  if (!g_window || !g_table || !g_dataSource) return;
  NSMutableArray *rows = [NSMutableArray array];
  if (g_data.sendMessage) {
    intptr_t count = g_data.sendMessage(g_data.nppHandle, NPPM_GETNBOPENFILES, 0, 0);
    for (intptr_t i = 0; i < count; i++) {
      std::string name = QueryEditorText(NPPM_GETEDITORNAME, i);
      if (name.empty()) name = "Untitled " + std::to_string(i + 1);
      std::string text = QueryEditorText(NPPM_GETEDITORTEXT, i);
      for (const TodoHit &hit : ScanText(text)) {
        [rows addObject:@{
          @"index" : @(i),
          @"file" : [NSString stringWithUTF8String:name.c_str()],
          @"line" : @(hit.line),
          @"tag" : [NSString stringWithUTF8String:hit.tag.c_str()],
          @"text" : [NSString stringWithUTF8String:hit.text.c_str()],
        }];
      }
    }
  }
  g_dataSource.rows = rows;
  g_suppressJump = YES;
  [g_table reloadData];
  g_suppressJump = NO;
}

void ScheduleRefresh() {
  if (!g_debouncer) g_debouncer = [[TodoDebouncer alloc] init];
  [NSObject cancelPreviousPerformRequestsWithTarget:g_debouncer
                                           selector:@selector(refresh:)
                                             object:nil];
  [g_debouncer performSelector:@selector(refresh:)
                    withObject:nil
                    afterDelay:0.25];
}

void ScanForTodos(void *) {
  if (!g_data.sendMessage) return;
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 880, 480);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"TODO Scanner";
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:rect];
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    g_dataSource = [[TodoTableDataSource alloc] init];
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
    addColumn(@"tag", @"Tag", 80);
    addColumn(@"file", @"File", 220);
    addColumn(@"line", @"Line", 70);
    addColumn(@"text", @"Text", 480);
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  Rescan();
}

NppFuncItem g_funcs[] = {
    {"Scan for TODOs", 0, nullptr, ScanForTodos},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation TodoDebouncer
- (void)refresh:(id)sender {
  Rescan();
}
@end

@implementation TodoTableDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return (NSInteger)self.rows.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  NSDictionary *m = self.rows[(NSUInteger)row];
  NSString *ident = tableColumn.identifier;
  if ([ident isEqualToString:@"tag"]) return m[@"tag"];
  if ([ident isEqualToString:@"file"]) return m[@"file"];
  if ([ident isEqualToString:@"line"])
    return [NSString stringWithFormat:@"%@", m[@"line"]];
  if ([ident isEqualToString:@"text"]) return m[@"text"];
  return @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
  if (g_suppressJump) return;
  NSInteger row = g_table.selectedRow;
  if (row < 0 || row >= (NSInteger)self.rows.count) return;
  if (!g_data.sendMessage) return;
  NSDictionary *m = self.rows[(NSUInteger)row];
  g_data.sendMessage(g_data.nppHandle, NPPM_GOTOEDITOR,
                     (uintptr_t)[m[@"index"] longLongValue],
                     [m[@"line"] longLongValue]);
}

@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported scan core for the host test (caller frees with free()).
extern "C" char *TodoScanText(const char *text) {
  std::vector<TodoHit> hits = ScanText(text ? text : "");
  std::string out;
  for (const TodoHit &hit : hits) {
    out += std::to_string(hit.line);
    out += "\t";
    out += hit.tag;
    out += "\t";
    out += hit.text;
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
