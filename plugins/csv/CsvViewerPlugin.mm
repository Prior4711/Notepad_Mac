// "CSV Viewer" plugin for the macOS port: shows the focused editor's
// CSV/TSV data as a grid in its own window (first row = column headers),
// live-updated while the window is open, and can align the columns as
// plain text in the editor. The parser handles quoted fields with doubled
// quotes (RFC 4180 style); the delimiter (comma, semicolon, tab, pipe) is
// auto-detected from the first lines.
//
// Menu commands (Plugins > CsvViewer):
//   Toggle Table View - show/hide the grid window
//   Align Columns     - pad cells in the document (or selection) to a
//                       text table with two-space column separators
//
// The parse core is exported as CsvPreviewText(const char *) returning a
// malloc'd TSV-normalized rendering (rows separated by '\n', cells by
// '\t', caller frees) so the host test can drive it without a GUI.
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/CsvViewer.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface CsvTableDataSource : NSObject <NSTableViewDataSource>
@property(nonatomic, strong) NSArray<NSArray<NSString *> *> *rows;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetCurrentPos = 2008;
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kSciReplaceSel = 2170;
constexpr unsigned int kSciGoToPos = 2025;
constexpr unsigned int kSciSetText = 2181;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

bool IsSpace(char c) { return c == ' ' || c == '\t' || c == '\r'; }

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && IsSpace(s[b])) b++;
  while (e > b && IsSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

// Delimiter with the most occurrences outside quotes in the first few
// non-empty lines (ties prefer comma, semicolon, tab, pipe).
char DetectDelimiter(const std::string &text) {
  const char candidates[] = {',', ';', '\t', '|'};
  long counts[4] = {0, 0, 0, 0};
  int linesSeen = 0;
  bool inQuotes = false;
  bool lineHasContent = false;
  for (size_t i = 0; i < text.size() && linesSeen < 5; i++) {
    char c = text[i];
    if (c == '\n') {
      if (lineHasContent) linesSeen++;
      lineHasContent = false;
      continue;
    }
    if (c != '\r') lineHasContent = true;
    if (c == '"') {
      inQuotes = !inQuotes;
      continue;
    }
    if (!inQuotes) {
      for (int k = 0; k < 4; k++)
        if (c == candidates[k]) counts[k]++;
    }
  }
  int best = 0;
  for (int k = 1; k < 4; k++)
    if (counts[k] > counts[best]) best = k;
  return candidates[best];
}

// Parses delimited text into rows of cells. Quoted cells keep their
// content verbatim (doubled quotes unescaped); unquoted cells are trimmed.
std::vector<std::vector<std::string>> ParseDelimited(const std::string &text,
                                                     char delim) {
  std::vector<std::vector<std::string>> rows;
  std::string s = text;
  // Skip a single UTF-8 BOM.
  if (s.size() >= 3 && (unsigned char)s[0] == 0xEF &&
      (unsigned char)s[1] == 0xBB && (unsigned char)s[2] == 0xBF)
    s.erase(0, 3);

  std::vector<std::string> row;
  std::string field;
  bool inQuotes = false;
  bool fieldQuoted = false;
  bool fieldHasContent = false;  // any char (incl. quote) in current field

  auto endField = [&]() {
    row.push_back(fieldQuoted ? field : Trim(field));
    field.clear();
    fieldQuoted = false;
    fieldHasContent = false;
  };
  auto endRow = [&]() {
    endField();
    rows.push_back(row);
    row.clear();
  };

  for (size_t i = 0; i < s.size(); i++) {
    char c = s[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < s.size() && s[i + 1] == '"') {
          field += '"';
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field += c;
      }
      continue;
    }
    if (c == '"' && field.empty() && !fieldHasContent) {
      inQuotes = true;
      fieldQuoted = true;
      fieldHasContent = true;
      continue;
    }
    if (c == delim) {
      endField();
      continue;
    }
    if (c == '\n') {
      endRow();
      continue;
    }
    if (c == '\r') {
      if (i + 1 >= s.size() || s[i + 1] != '\n') endRow();
      continue;
    }
    field += c;
    fieldHasContent = true;
  }
  if (fieldHasContent || !row.empty()) endRow();

  // Drop trailing fully-empty rows (e.g. from a final newline).
  while (!rows.empty()) {
    bool allEmpty = true;
    for (const std::string &cell : rows.back())
      if (!cell.empty()) allEmpty = false;
    if (allEmpty)
      rows.pop_back();
    else
      break;
  }
  return rows;
}

size_t ColumnCount(const std::vector<std::vector<std::string>> &rows) {
  size_t n = 0;
  for (const auto &r : rows) n = std::max(n, r.size());
  return n;
}

// TSV-normalized rendering used by the exported test core: cells joined by
// '\t', rows by '\n' (no trailing newline).
std::string RowsToTsv(const std::vector<std::vector<std::string>> &rows) {
  std::string out;
  for (size_t r = 0; r < rows.size(); r++) {
    if (r) out += "\n";
    for (size_t c = 0; c < rows[r].size(); c++) {
      if (c) out += "\t";
      std::string cell = rows[r][c];
      for (char &ch : cell)
        if (ch == '\n' || ch == '\r' || ch == '\t') ch = ' ';
      out += cell;
    }
  }
  return out;
}

// Plain-text alignment: pad each column (except the last) to its widest
// cell, join columns with two spaces. Ends with a newline.
std::string AlignRows(const std::vector<std::vector<std::string>> &rows) {
  size_t cols = ColumnCount(rows);
  std::vector<size_t> widths(cols, 0);
  for (const auto &r : rows) {
    for (size_t c = 0; c < r.size() && c < cols; c++) {
      std::string cell = r[c];
      for (char &ch : cell)
        if (ch == '\n' || ch == '\r' || ch == '\t') ch = ' ';
      widths[c] = std::max(widths[c], cell.size());
    }
  }
  std::string out;
  for (const auto &r : rows) {
    for (size_t c = 0; c < cols; c++) {
      if (c) out += "  ";
      std::string cell = c < r.size() ? r[c] : "";
      for (char &ch : cell)
        if (ch == '\n' || ch == '\r' || ch == '\t') ch = ' ';
      out += cell;
      if (c + 1 < cols) out += std::string(widths[c] - cell.size(), ' ');
    }
    out += "\n";
  }
  return out;
}

intptr_t SendTo(intptr_t handle, unsigned int msg, uintptr_t w, intptr_t l) {
  return g_data.sendMessage((void *)handle, msg, w, l);
}

bool FetchDocumentOrSelection(std::string &text, intptr_t &selStart,
                              intptr_t &selEnd) {
  if (!g_data.sendMessage) return false;
  intptr_t handle =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTSCINTILLA, 0, 0);
  if (!handle && g_data.scintillaMainHandle)
    handle = (intptr_t)g_data.scintillaMainHandle;
  if (!handle) return false;
  intptr_t len = SendTo(handle, kSciGetLength, 0, 0);
  if (len <= 0) return false;
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = SendTo(handle, kSciGetText, (uintptr_t)len + 1,
                        (intptr_t)buffer.data());
  if (got < 0) got = 0;
  if (got > len) got = len;
  std::string doc = buffer.substr(0, (size_t)got);
  selStart = SendTo(handle, kSciGetSelectionStart, 0, 0);
  selEnd = SendTo(handle, kSciGetSelectionEnd, 0, 0);
  if (selEnd > selStart && selStart >= 0 && selEnd <= (intptr_t)doc.size()) {
    text = doc.substr((size_t)selStart, (size_t)(selEnd - selStart));
    return !text.empty();
  }
  selStart = selEnd = -1;
  text = doc;
  return !text.empty();
}

std::string CurrentFilePath() {
  if (!g_data.sendMessage) return "";
  char buffer[4096] = {};
  g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTFILE, 0,
                     reinterpret_cast<intptr_t>(buffer));
  return buffer;
}

NSWindow *g_window = nil;
NSTableView *g_table = nil;
CsvTableDataSource *g_dataSource = nil;
std::string g_lastPath;

void RefreshViewer() {
  if (!g_window || !g_table || !g_dataSource) return;
  std::string text;
  intptr_t selStart = -1, selEnd = -1;
  std::vector<std::vector<std::string>> rows;
  if (FetchDocumentOrSelection(text, selStart, selEnd) && !text.empty())
    rows = ParseDelimited(text, DetectDelimiter(text));

  NSMutableArray<NSArray<NSString *> *> *nsRows = [NSMutableArray array];
  size_t cols = ColumnCount(rows);
  // Rebuild columns for the current header row.
  while (g_table.numberOfColumns > 0)
    [g_table removeTableColumn:g_table.tableColumns.firstObject];
  if (!rows.empty()) {
    for (size_t c = 0; c < cols; c++) {
      NSString *title = c < rows[0].size()
          ? [NSString stringWithUTF8String:rows[0][c].c_str()]
          : [NSString stringWithFormat:@"%zu", c + 1];
      if (!title.length) title = [NSString stringWithFormat:@"%zu", c + 1];
      NSTableColumn *col =
          [[NSTableColumn alloc] initWithIdentifier:[NSString stringWithFormat:@"c%zu", c]];
      col.title = title;
      col.width = 140;
      [g_table addTableColumn:col];
    }
    for (size_t r = 1; r < rows.size(); r++) {
      NSMutableArray<NSString *> *cells = [NSMutableArray array];
      for (size_t c = 0; c < cols; c++) {
        std::string cell = c < rows[r].size() ? rows[r][c] : "";
        for (char &ch : cell)
          if (ch == '\n' || ch == '\r' || ch == '\t') ch = ' ';
        [cells addObject:[NSString stringWithUTF8String:cell.c_str()] ?: @""];
      }
      [nsRows addObject:cells];
    }
  }
  g_dataSource.rows = nsRows;
  [g_table reloadData];

  std::string path = CurrentFilePath();
  if (path != g_lastPath) {
    g_lastPath = path;
    NSString *name = path.empty()
        ? @"CSV Viewer"
        : [[NSString stringWithUTF8String:path.c_str()] lastPathComponent];
    g_window.title =
        [NSString stringWithFormat:@"%@ — CSV Viewer",
                                   name.length ? name : @"Untitled"];
  }
}

void ScheduleRefresh();

void ToggleTableView(void *) {
  if (!g_data.sendMessage) return;
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 840, 520);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"CSV Viewer";
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:rect];
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    g_table.allowsColumnReordering = YES;
    g_table.usesAlternatingRowBackgroundColors = YES;
    g_dataSource = [[CsvTableDataSource alloc] init];
    g_table.dataSource = g_dataSource;
    scroll.documentView = g_table;
    [g_window.contentView addSubview:scroll];
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  RefreshViewer();
}

void AlignColumns(void *) {
  if (!g_data.sendMessage) return;
  std::string text;
  intptr_t selStart = -1, selEnd = -1;
  if (!FetchDocumentOrSelection(text, selStart, selEnd)) return;
  auto rows = ParseDelimited(text, DetectDelimiter(text));
  if (rows.size() < 2) return;
  std::string aligned = AlignRows(rows);
  if (aligned == text) return;
  intptr_t handle =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTSCINTILLA, 0, 0);
  if (!handle && g_data.scintillaMainHandle)
    handle = (intptr_t)g_data.scintillaMainHandle;
  if (!handle) return;
  if (selEnd > selStart) {
    SendTo(handle, kSciReplaceSel, 0, (intptr_t)aligned.c_str());
  } else {
    intptr_t caret = SendTo(handle, kSciGetCurrentPos, 0, 0);
    SendTo(handle, kSciSetText, 0, (intptr_t)aligned.c_str());
    if (caret < 0) caret = 0;
    if (caret > (intptr_t)aligned.size()) caret = (intptr_t)aligned.size();
    SendTo(handle, kSciGoToPos, (uintptr_t)caret, 0);
  }
}

NppFuncItem g_funcs[] = {
    {"Toggle Table View", 0, nullptr, ToggleTableView},
    {"Align Columns", 0, nullptr, AlignColumns},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation CsvTableDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return (NSInteger)self.rows.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  NSArray<NSString *> *cells = self.rows[(NSUInteger)row];
  NSString *ident = tableColumn.identifier;
  // Identifiers are "c<index>".
  if (ident.length < 2 || [ident characterAtIndex:0] != 'c') return @"";
  NSInteger col = (NSInteger)[ident substringFromIndex:1].integerValue;
  if (col < 0 || col >= (NSInteger)cells.count) return @"";
  return cells[(NSUInteger)col];
}

@end

@interface CsvPreviewDebouncer : NSObject
- (void)refresh:(id)sender;
@end

@implementation CsvPreviewDebouncer
- (void)refresh:(id)sender {
  RefreshViewer();
}
@end

namespace {
CsvPreviewDebouncer *g_debouncer = nil;

void ScheduleRefresh() {
  if (!g_debouncer) g_debouncer = [[CsvPreviewDebouncer alloc] init];
  [NSObject cancelPreviousPerformRequestsWithTarget:g_debouncer
                                           selector:@selector(refresh:)
                                             object:nil];
  [g_debouncer performSelector:@selector(refresh:)
                    withObject:nil
                    afterDelay:0.25];
}
}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported parse core for the host test (caller frees with free()).
extern "C" char *CsvPreviewText(const char *text) {
  std::string input = text ? text : "";
  std::string out = RowsToTsv(ParseDelimited(input, DetectDelimiter(input)));
  char *result = (char *)std::malloc(out.size() + 1);
  if (result) std::memcpy(result, out.c_str(), out.size() + 1);
  return result;
}

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
