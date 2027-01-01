// "Compare" plugin for the macOS port: compares two or more files and
// shows a colored, scrollable unified diff in its own window.
//
// Menu commands:
//   Compare Files...   - pick two or more files in the compare dialog
//                        (explicit file list with Add Files.../Remove)
//   Compare Open Files - compare all files currently open in the editor
//
// For more than two files, each additional file is diffed against the
// first one and shown as its own section in the same scrollable view.
// Deletions are highlighted red, additions green, hunk headers yellow.
// The pure formatting core is also exported (CompareFormatTwoFiles /
// CompareFormatFiles) so the host test can drive it without a GUI.

#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

// Modal dialog listing the files to compare. Unlike a bare NSOpenPanel
// multi-select (Cmd-click), the selection is explicit and visible:
// files are added with "Add Files...", removed row by row, and Compare
// only enables once at least two files are listed. Listing exactly one
// file compares it against the active editor's buffer (handled by the
// caller); cancelling returns nil.
@interface NppCompareDialog : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, strong) NSPanel *panel;
@property(nonatomic, strong) NSTableView *table;
@property(nonatomic, strong) NSButton *removeButton;
@property(nonatomic, strong) NSButton *compareButton;
@property(nonatomic, strong) NSMutableArray<NSString *> *paths;
- (NSArray<NSString *> *)run;
@end

@implementation NppCompareDialog

- (instancetype)init {
  self = [super init];
  if (!self) return nil;
  _paths = [NSMutableArray array];
  NSRect rect = NSMakeRect(0, 0, 560, 380);
  _panel = [[NSPanel alloc] initWithContentRect:rect
                                      styleMask:(NSWindowStyleMaskTitled |
                                                 NSWindowStyleMaskClosable |
                                                 NSWindowStyleMaskResizable)
                                        backing:NSBackingStoreBuffered
                                          defer:NO];
  _panel.title = @"Compare Files";
  _panel.releasedWhenClosed = NO;
  NSTextField *label = [NSTextField labelWithString:@"Files to compare (at least two):"];
  label.frame = NSMakeRect(16, 348, 528, 17);
  label.autoresizingMask = NSViewMinYMargin | NSViewWidthSizable;
  [_panel.contentView addSubview:label];

  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(16, 64, 528, 272)];
  scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  scroll.hasVerticalScroller = YES;
  scroll.borderType = NSBezelBorder;
  _table = [[NSTableView alloc] initWithFrame:scroll.bounds];
  _table.headerView = nil;
  _table.rowHeight = 22;
  _table.allowsMultipleSelection = YES;
  _table.dataSource = self;
  _table.delegate = self;
  NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"File"];
  column.width = 500;
  NSTextFieldCell *cell = [[NSTextFieldCell alloc] init];
  cell.lineBreakMode = NSLineBreakByTruncatingMiddle;
  column.dataCell = cell;
  [_table addTableColumn:column];
  scroll.documentView = _table;
  [_panel.contentView addSubview:scroll];

  auto makeButton = [&](NSString *title, SEL action, NSRect frame, NSUInteger mask) {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.frame = frame;
    button.autoresizingMask = mask;
    button.bezelStyle = NSBezelStyleRounded;
    [_panel.contentView addSubview:button];
    return button;
  };
  makeButton(@"Add Files...", @selector(addFiles:), NSMakeRect(16, 20, 110, 28),
             NSViewMinYMargin);
  _removeButton = makeButton(@"Remove", @selector(removeSelected:), NSMakeRect(134, 20, 90, 28),
                             NSViewMinYMargin);
  makeButton(@"Cancel", @selector(cancel:), NSMakeRect(336, 20, 100, 28),
             NSViewMinYMargin | NSViewMinXMargin);
  _compareButton = makeButton(@"Compare", @selector(compare:), NSMakeRect(444, 20, 100, 28),
                              NSViewMinYMargin | NSViewMinXMargin);
  _compareButton.keyEquivalent = @"\r";
  [self updateButtons];
  return self;
}

- (void)updateButtons {
  _compareButton.enabled = _paths.count >= 2;
  _removeButton.enabled = _table.selectedRowIndexes.count > 0;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return (NSInteger)_paths.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  return _paths[(NSUInteger)row];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
  [self updateButtons];
}

- (void)addFiles:(id)sender {
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  panel.canChooseFiles = YES;
  panel.canChooseDirectories = NO;
  panel.allowsMultipleSelection = YES;
  panel.title = @"Add files to compare";
  panel.message = @"Cmd-click to select several files at once.";
  if ([panel runModal] != NSModalResponseOK) return;
  for (NSURL *url in panel.URLs) {
    if (url.path.length && ![_paths containsObject:url.path])
      [_paths addObject:url.path];
  }
  [_table reloadData];
  [self updateButtons];
}

- (void)removeSelected:(id)sender {
  NSIndexSet *selected = _table.selectedRowIndexes;
  if (!selected.count) return;
  [_paths removeObjectsAtIndexes:selected];
  [_table reloadData];
  [self updateButtons];
}

- (void)compare:(id)sender {
  if (_paths.count >= 2) [NSApp stopModalWithCode:1];
}

- (void)cancel:(id)sender {
  [NSApp stopModalWithCode:0];
}

- (NSArray<NSString *> *)run {
  NSInteger code = [NSApp runModalForWindow:_panel];
  NSArray<NSString *> *result = (code == 1) ? [_paths copy] : nil;
  [_panel close];
  return result;
}

@end

// Keeps the three panes of the diff window scrolled to the same vertical
// offset (Meld-style synchronized scrolling).
@interface NppScrollSync : NSObject
@property(nonatomic, weak) NSScrollView *leftScroll;
@property(nonatomic, weak) NSScrollView *gutterScroll;
@property(nonatomic, weak) NSScrollView *rightScroll;
@property(nonatomic, assign) BOOL syncing;
- (void)startObserving;
- (void)boundsChanged:(NSNotification *)notification;
@end

@implementation NppScrollSync

- (void)startObserving {
  NSMutableArray<NSScrollView *> *scrolls = [NSMutableArray array];
  if (_leftScroll) [scrolls addObject:_leftScroll];
  if (_gutterScroll) [scrolls addObject:_gutterScroll];
  if (_rightScroll) [scrolls addObject:_rightScroll];
  for (NSScrollView *scroll in scrolls) {
    scroll.contentView.postsBoundsChangedNotifications = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(boundsChanged:)
                                                 name:NSViewBoundsDidChangeNotification
                                               object:scroll.contentView];
  }
}

- (void)boundsChanged:(NSNotification *)notification {
  if (_syncing) return;
  NSClipView *source = (NSClipView *)notification.object;
  CGFloat y = source.bounds.origin.y;
  _syncing = YES;
  for (NSScrollView *scroll in @[ _leftScroll ?: (id)NSNull.null,
                                  _gutterScroll ?: (id)NSNull.null,
                                  _rightScroll ?: (id)NSNull.null ]) {
    if (![scroll isKindOfClass:[NSScrollView class]] || scroll.contentView == source)
      continue;
    [scroll.contentView scrollToPoint:NSMakePoint(0, y)];
    [scroll reflectScrolledClipView:scroll.contentView];
  }
  _syncing = NO;
}

@end

namespace {

NppData g_data = {};

std::vector<std::string> SplitLinesText(const std::string &data) {
  std::vector<std::string> lines;
  size_t start = 0;
  while (start < data.size()) {
    size_t nl = data.find('\n', start);
    if (nl == std::string::npos) nl = data.size();
    std::string line = data.substr(start, nl - start);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    lines.push_back(std::move(line));
    start = nl + 1;
  }
  return lines;
}

std::vector<std::string> ReadLines(const std::string &path, std::string *error) {
  *error = "";
  FILE *f = std::fopen(path.c_str(), "rb");
  if (!f) {
    *error = std::strerror(errno);
    return {};
  }
  std::string data;
  char chunk[8192];
  size_t got;
  while ((got = std::fread(chunk, 1, sizeof(chunk), f)) > 0) data.append(chunk, got);
  std::fclose(f);
  return SplitLinesText(data);
}

struct Op {
  int kind;  // 0 = equal, 1 = deleted (only in A), 2 = inserted (only in B)
  const std::string *text;
  int aIndex;
  int bIndex;
};

std::vector<Op> ComputeOpsKeyed(const std::vector<std::string> &a,
                                const std::vector<std::string> &b,
                                const std::vector<std::string> &ka,
                                const std::vector<std::string> &kb) {
  std::vector<Op> ops;
  int ai = 0, bi = 0;
  auto emitEq = [&](const std::string *t) { ops.push_back({0, t, ai, bi}); ai++; bi++; };
  auto emitDel = [&](const std::string *t) { ops.push_back({1, t, ai, bi}); ai++; };
  auto emitIns = [&](const std::string *t) { ops.push_back({2, t, ai, bi}); bi++; };

  const size_t na = a.size(), nb = b.size();
  size_t pre = 0;
  while (pre < na && pre < nb && ka[pre] == kb[pre]) pre++;
  size_t suf = 0;
  while (suf < na - pre && suf < nb - pre && ka[na - 1 - suf] == kb[nb - 1 - suf]) suf++;
  for (size_t i = 0; i < pre; i++) emitEq(&a[i]);

  const size_t ma = na - pre - suf, mb = nb - pre - suf;
  const std::string *midA = ma ? &a[pre] : nullptr;
  const std::string *midB = mb ? &b[pre] : nullptr;
  const std::string *midKeyA = ma ? &ka[pre] : nullptr;
  const std::string *midKeyB = mb ? &kb[pre] : nullptr;
  const long long cells = (long long)ma * (long long)mb;
  if (cells <= 4000000) {
    // LCS length table over the differing middle section, then backtrack.
    std::vector<int> dp((ma + 1) * (mb + 1), 0);
    auto cell = [&](size_t i, size_t j) -> int & { return dp[i * (mb + 1) + j]; };
    for (size_t i = ma; i-- > 0;) {
      for (size_t j = mb; j-- > 0;) {
        cell(i, j) = (midKeyA[i] == midKeyB[j]) ? cell(i + 1, j + 1) + 1
                                                : std::max(cell(i + 1, j), cell(i, j + 1));
      }
    }
    size_t i = 0, j = 0;
    while (i < ma && j < mb) {
      if (midKeyA[i] == midKeyB[j]) {
        emitEq(&midA[i]);
        i++;
        j++;
      } else if (cell(i + 1, j) >= cell(i, j + 1)) {
        emitDel(&midA[i]);
        i++;
      } else {
        emitIns(&midB[j]);
        j++;
      }
    }
    while (i < ma) emitDel(&midA[i++]);
    while (j < mb) emitIns(&midB[j++]);
  } else {
    // Very large differing section: fall back to positional comparison.
    size_t m = std::max(ma, mb);
    for (size_t k = 0; k < m; k++) {
      if (k < ma && k < mb) {
        if (midKeyA[k] == midKeyB[k]) {
          emitEq(&midA[k]);
        } else {
          emitDel(&midA[k]);
          emitIns(&midB[k]);
        }
      } else if (k < ma) {
        emitDel(&midA[k]);
      } else {
        emitIns(&midB[k]);
      }
    }
  }
  for (size_t i = 0; i < suf; i++) emitEq(&a[na - suf + i]);
  return ops;
}

std::vector<Op> ComputeOps(const std::vector<std::string> &a,
                           const std::vector<std::string> &b) {
  return ComputeOpsKeyed(a, b, a, b);
}

std::string FormatTwoTexts(const std::string &labelA, const std::vector<std::string> &a,
                           const std::string &labelB, const std::vector<std::string> &b,
                           const std::string &errA, const std::string &errB) {
  std::string out = "--- " + labelA + "\n+++ " + labelB + "\n";
  if (!errA.empty()) out += "(could not read " + labelA + ": " + errA + ")\n";
  if (!errB.empty()) out += "(could not read " + labelB + ": " + errB + ")\n";
  if (!errA.empty() || !errB.empty()) return out;
  std::vector<Op> ops = ComputeOps(a, b);
  std::vector<int> changes;
  for (int i = 0; i < (int)ops.size(); i++)
    if (ops[(size_t)i].kind != 0) changes.push_back(i);
  if (changes.empty()) return out + "(no differences)\n";

  const int ctx = 3;
  int groupStart = changes[0], prevChange = changes[0];
  auto emitHunk = [&](int firstChange, int lastChange) {
    int hs = std::max(0, firstChange - ctx);
    int he = std::min((int)ops.size() - 1, lastChange + ctx);
    int aCount = 0, bCount = 0;
    for (int i = hs; i <= he; i++) {
      if (ops[(size_t)i].kind != 2) aCount++;
      if (ops[(size_t)i].kind != 1) bCount++;
    }
    int aStart = aCount ? ops[(size_t)hs].aIndex + 1 : ops[(size_t)hs].aIndex;
    int bStart = bCount ? ops[(size_t)hs].bIndex + 1 : ops[(size_t)hs].bIndex;
    if (aCount == 0) aStart = ops[(size_t)hs].aIndex;
    if (bCount == 0) bStart = ops[(size_t)hs].bIndex;
    out += "@@ -" + std::to_string(aStart) + "," + std::to_string(aCount) + " +" +
           std::to_string(bStart) + "," + std::to_string(bCount) + " @@\n";
    for (int i = hs; i <= he; i++) {
      const Op &op = ops[(size_t)i];
      out += (op.kind == 0 ? ' ' : op.kind == 1 ? '-' : '+');
      out += *op.text + "\n";
    }
  };
  for (size_t c = 1; c < changes.size(); c++) {
    int gap = changes[c] - prevChange - 1;  // equal ops between changes
    if (gap > 2 * ctx) {
      emitHunk(groupStart, prevChange);
      groupStart = changes[c];
    }
    prevChange = changes[c];
  }
  emitHunk(groupStart, prevChange);
  return out;
}

std::string FormatTwo(const std::string &pathA, const std::string &pathB) {
  std::string errA, errB;
  std::vector<std::string> a = ReadLines(pathA, &errA);
  std::vector<std::string> b = ReadLines(pathB, &errB);
  return FormatTwoTexts(pathA, a, pathB, b, errA, errB);
}

std::string FormatFiles(const std::vector<std::string> &paths) {
  if (paths.size() < 2) return "";
  std::string out = FormatTwo(paths[0], paths[1]);
  for (size_t i = 2; i < paths.size(); i++) {
    out += "\n=== " + paths[0] + "  vs  " + paths[i] + " ===\n";
    out += FormatTwo(paths[0], paths[i]);
  }
  return out;
}

int CopyOut(const std::string &result, char *buf, int cap) {
  int need = (int)result.size();
  if (buf && cap > 0) {
    int n = std::min(cap - 1, need);
    std::memcpy(buf, result.data(), (size_t)n);
    buf[n] = '\0';
  }
  return need;
}

// One aligned display row of the three-pane (Meld-style) diff view:
// left = file 1 line, right = file 2 line, gutter = change marker.
// kind: 0 equal, 1 changed pair, 2 deleted only, 3 inserted only,
//       4 header, 5 blank separator, 6 error message.
struct DiffRow {
  std::string left;
  std::string right;
  std::string gutter;
  int kind;
};

// Compare options migrated from the former built-in Tools > Compare menu;
// toggled from the Plugins menu (checkmarked entries there).
bool g_ignoreCase = false;
bool g_ignoreWhitespace = false;
bool g_ignoreEmptyLines = false;

std::string NormalizeKey(const std::string &line) {
  std::string key = line;
  if (g_ignoreWhitespace) {
    std::string collapsed;
    bool inWs = true;  // also trims leading whitespace
    for (char c : key) {
      if (c == ' ' || c == '\t' || c == '\r') {
        inWs = true;
      } else {
        if (inWs && !collapsed.empty()) collapsed += ' ';
        collapsed += c;
        inWs = false;
      }
    }
    key = collapsed;
  }
  if (g_ignoreCase) {
    for (char &c : key) c = (char)std::tolower((unsigned char)c);
  }
  return key;
}

std::vector<DiffRow> BuildRows(const std::vector<std::string> &aIn,
                               const std::vector<std::string> &bIn) {
  std::vector<std::string> a = aIn, b = bIn;
  if (g_ignoreEmptyLines) {
    auto nonBlank = [](const std::vector<std::string> &in) {
      std::vector<std::string> out;
      for (const std::string &line : in) {
        bool blank = true;
        for (char c : line)
          if (c != ' ' && c != '\t' && c != '\r') blank = false;
        if (!blank) out.push_back(line);
      }
      return out;
    };
    a = nonBlank(a);
    b = nonBlank(b);
  }
  std::vector<std::string> ka, kb;
  ka.reserve(a.size());
  kb.reserve(b.size());
  for (const std::string &line : a) ka.push_back(NormalizeKey(line));
  for (const std::string &line : b) kb.push_back(NormalizeKey(line));
  std::vector<DiffRow> rows;
  std::vector<Op> ops = ComputeOpsKeyed(a, b, ka, kb);
  std::vector<const std::string *> dels, ins;
  auto flush = [&]() {
    size_t m = std::max(dels.size(), ins.size());
    for (size_t k = 0; k < m; k++) {
      bool hasDel = k < dels.size(), hasIns = k < ins.size();
      int kind = (hasDel && hasIns) ? 1 : (hasDel ? 2 : 3);
      rows.push_back({hasDel ? *dels[k] : "", hasIns ? *ins[k] : "",
                      kind == 1 ? "◆" : kind == 2 ? "-" : "+", kind});
    }
    dels.clear();
    ins.clear();
  };
  for (const Op &op : ops) {
    if (op.kind == 0) {
      flush();
      rows.push_back({*op.text, *op.text, " ", 0});
    } else if (op.kind == 1) {
      dels.push_back(op.text);
    } else {
      ins.push_back(op.text);
    }
  }
  flush();
  return rows;
}

std::vector<DiffRow> BuildPairRows(const std::string &labelA,
                                   const std::vector<std::string> &a,
                                   const std::string &labelB,
                                   const std::vector<std::string> &b,
                                   const std::string &errA,
                                   const std::string &errB) {
  std::vector<DiffRow> rows;
  rows.push_back({labelA, labelB, "=", 4});
  if (!errA.empty())
    rows.push_back({"(could not read " + labelA + ": " + errA + ")", "", "!", 6});
  if (!errB.empty())
    rows.push_back({"(could not read " + labelB + ": " + errB + ")", "", "!", 6});
  if (!errA.empty() || !errB.empty()) return rows;
  std::vector<DiffRow> body = BuildRows(a, b);
  rows.insert(rows.end(), body.begin(), body.end());
  return rows;
}

NSPanel *g_panel = nil;
NSTextView *g_leftText = nil;
NSTextView *g_gutterText = nil;
NSTextView *g_rightText = nil;
NppScrollSync *g_scrollSync = nil;

void DiffRanges(NSString *a, NSString *b, NSRange *rangeA, NSRange *rangeB) {
  NSUInteger n = MIN(a.length, b.length), p = 0;
  while (p < n && [a characterAtIndex:p] == [b characterAtIndex:p]) p++;
  NSUInteger sa = a.length, sb = b.length;
  while (sa > p && sb > p && [a characterAtIndex:sa - 1] == [b characterAtIndex:sb - 1]) {
    sa--;
    sb--;
  }
  *rangeA = NSMakeRange(p, sa - p);
  *rangeB = NSMakeRange(p, sb - p);
}

void ShowDiffRows(const std::vector<DiffRow> &rows, NSString *title) {
  if (rows.empty()) return;
  NSFont *font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
  NSFont *bold = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightBold];
  NSColor *redBg = [NSColor colorWithSRGBRed:0.97 green:0.86 blue:0.86 alpha:1];
  NSColor *greenBg = [NSColor colorWithSRGBRed:0.86 green:0.97 blue:0.86 alpha:1];
  NSColor *redStrong = [NSColor colorWithSRGBRed:0.93 green:0.64 blue:0.64 alpha:1];
  NSColor *greenStrong = [NSColor colorWithSRGBRed:0.64 green:0.89 blue:0.64 alpha:1];
  NSColor *headerBg = [NSColor colorWithSRGBRed:0.88 green:0.90 blue:0.95 alpha:1];
  NSMutableParagraphStyle *centerStyle = [[NSMutableParagraphStyle alloc] init];
  centerStyle.alignment = NSTextAlignmentCenter;

  NSMutableAttributedString *leftAttr = [[NSMutableAttributedString alloc] init];
  NSMutableAttributedString *gutterAttr = [[NSMutableAttributedString alloc] init];
  NSMutableAttributedString *rightAttr = [[NSMutableAttributedString alloc] init];
  for (const DiffRow &row : rows) {
    NSString *l = [NSString stringWithUTF8String:row.left.c_str()] ?: @"";
    NSString *r = [NSString stringWithUTF8String:row.right.c_str()] ?: @"";
    NSUInteger leftBase = leftAttr.length, rightBase = rightAttr.length;
    auto lineAttrs = [&](NSColor *bg, NSFont *f) {
      NSMutableDictionary *attrs = [@{NSFontAttributeName : f} mutableCopy];
      if (bg) attrs[NSBackgroundColorAttributeName] = bg;
      return attrs;
    };
    NSColor *leftBg = nil, *rightBg = nil;
    NSFont *lineFont = font;
    NSColor *gutterFg = [NSColor tertiaryLabelColor];
    switch (row.kind) {
      case 1: leftBg = redBg; rightBg = greenBg; gutterFg = [NSColor systemOrangeColor]; break;
      case 2: leftBg = redBg; gutterFg = [NSColor systemRedColor]; break;
      case 3: rightBg = greenBg; gutterFg = [NSColor systemGreenColor]; break;
      case 4: leftBg = headerBg; rightBg = headerBg; lineFont = bold;
              gutterFg = [NSColor secondaryLabelColor]; break;
      case 6: leftBg = redStrong; lineFont = bold; gutterFg = [NSColor systemRedColor]; break;
      default: break;
    }
    [leftAttr appendAttributedString:[[NSAttributedString alloc]
                                       initWithString:[l stringByAppendingString:@"\n"]
                                           attributes:lineAttrs(leftBg, lineFont)]];
    [rightAttr appendAttributedString:[[NSAttributedString alloc]
                                        initWithString:[r stringByAppendingString:@"\n"]
                                            attributes:lineAttrs(rightBg, lineFont)]];
    NSString *gutter = [NSString stringWithUTF8String:row.gutter.c_str()] ?: @" ";
    NSMutableDictionary *gutterAttrs = lineAttrs(nil, bold);
    gutterAttrs[NSForegroundColorAttributeName] = gutterFg;
    gutterAttrs[NSParagraphStyleAttributeName] = centerStyle;
    [gutterAttr appendAttributedString:[[NSAttributedString alloc]
                                         initWithString:[gutter stringByAppendingString:@"\n"]
                                             attributes:gutterAttrs]];
    if (row.kind == 1) {
      NSRange rangeL, rangeR;
      DiffRanges(l, r, &rangeL, &rangeR);
      if (rangeL.length)
        [leftAttr addAttributes:@{NSBackgroundColorAttributeName : redStrong,
                                  NSFontAttributeName : bold}
                          range:NSMakeRange(leftBase + rangeL.location, rangeL.length)];
      if (rangeR.length)
        [rightAttr addAttributes:@{NSBackgroundColorAttributeName : greenStrong,
                                   NSFontAttributeName : bold}
                           range:NSMakeRange(rightBase + rangeR.location, rangeR.length)];
    }
  }

  if (!g_panel) {
    NSRect rect = NSMakeRect(0, 0, 1120, 640);
    g_panel = [[NSPanel alloc] initWithContentRect:rect
                                         styleMask:(NSWindowStyleMaskTitled |
                                                    NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskResizable)
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
    g_panel.releasedWhenClosed = NO;
    g_panel.title = @"Compare";
    const CGFloat width = rect.size.width, gutterW = 44;
    const CGFloat paneW = (width - gutterW) / 2;
    auto makePane = [&](CGFloat x, CGFloat w, NSUInteger mask) -> NSScrollView * {
      NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(x, 0, w, rect.size.height)];
      scroll.autoresizingMask = mask | NSViewHeightSizable;
      scroll.hasVerticalScroller = YES;
      scroll.hasHorizontalScroller = YES;
      scroll.borderType = NSNoBorder;
      scroll.drawsBackground = YES;
      NSTextView *tv = [[NSTextView alloc] initWithFrame:scroll.contentView.bounds];
      tv.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
      tv.editable = NO;
      tv.richText = YES;
      tv.textContainer.lineBreakMode = NSLineBreakByClipping;
      tv.textContainer.widthTracksTextView = NO;
      tv.textContainer.lineFragmentPadding = 0;
      tv.textContainerInset = NSZeroSize;
      tv.horizontallyResizable = YES;
      tv.verticallyResizable = YES;
      tv.minSize = NSMakeSize(0, scroll.contentView.bounds.size.height);
      tv.maxSize = NSMakeSize(100000, CGFLOAT_MAX);
      tv.textContainer.containerSize = NSMakeSize(100000, CGFLOAT_MAX);
      scroll.documentView = tv;
      [g_panel.contentView addSubview:scroll];
      return scroll;
    };
    NSScrollView *leftScroll = makePane(0, paneW, NSViewWidthSizable);
    NSScrollView *gutterScroll = makePane(paneW, gutterW, NSViewMinXMargin);
    NSScrollView *rightScroll =
        makePane(paneW + gutterW, paneW, NSViewMinXMargin | NSViewWidthSizable);
    g_leftText = (NSTextView *)leftScroll.documentView;
    g_gutterText = (NSTextView *)gutterScroll.documentView;
    g_rightText = (NSTextView *)rightScroll.documentView;
    g_scrollSync = [[NppScrollSync alloc] init];
    g_scrollSync.leftScroll = leftScroll;
    g_scrollSync.gutterScroll = gutterScroll;
    g_scrollSync.rightScroll = rightScroll;
    [g_scrollSync startObserving];
  }
  g_panel.title = title;
  [g_leftText.textStorage setAttributedString:leftAttr];
  [g_gutterText.textStorage setAttributedString:gutterAttr];
  [g_rightText.textStorage setAttributedString:rightAttr];
  for (NSTextView *tv in @[ g_leftText, g_gutterText, g_rightText ]) {
    NSScrollView *scroll = (NSScrollView *)tv.enclosingScrollView;
    [scroll.contentView scrollToPoint:NSMakePoint(0, 0)];
    [scroll reflectScrolledClipView:scroll.contentView];
  }
  [g_panel makeKeyAndOrderFront:nil];
  [NSApp activateIgnoringOtherApps:YES];
}

void ShowDiff(const std::vector<std::string> &paths) {
  if (paths.size() < 2) return;
  std::string errA;
  std::vector<std::string> first = ReadLines(paths[0], &errA);
  std::vector<DiffRow> rows;
  for (size_t i = 1; i < paths.size(); i++) {
    if (!rows.empty()) rows.push_back({"", "", "", 5});
    std::string errB;
    std::vector<std::string> other = ReadLines(paths[i], &errB);
    std::vector<DiffRow> pair = BuildPairRows(paths[0], first, paths[i], other, errA, errB);
    rows.insert(rows.end(), pair.begin(), pair.end());
  }
  ShowDiffRows(rows, [NSString stringWithFormat:@"Compare — %lu files",
                                                (unsigned long)paths.size()]);
}

void ShowMessage(NSString *title, NSString *info) {
  NSAlert *alert = [[NSAlert alloc] init];
  alert.messageText = title;
  alert.informativeText = info;
  [alert addButtonWithTitle:@"OK"];
  [alert runModal];
}

std::string CurrentFilePath() {
  if (!g_data.sendMessage) return "";
  char buffer[4096] = {};
  g_data.sendMessage(g_data.nppHandle, NPPM_GETFILENAME, 0,
                     reinterpret_cast<intptr_t>(buffer));
  return buffer;
}

// Lines of the main editor buffer itself (SCI_GETLENGTH=2006, SCI_GETTEXT=2182),
// so a single-file comparison also works for untitled, modified, or
// already-deleted backing files.
std::vector<std::string> CurrentEditorLines() {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return {};
  intptr_t len = g_data.sendMessage(g_data.scintillaMainHandle, 2006, 0, 0);
  if (len <= 0) return {};
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = g_data.sendMessage(g_data.scintillaMainHandle, 2182,
                                    (uintptr_t)len + 1,
                                    reinterpret_cast<intptr_t>(buffer.data()));
  if (got < 0) got = 0;
  if (got > len) got = len;
  return SplitLinesText(buffer.substr(0, (size_t)got));
}

void CompareFilesCmd(void *) {
  NppCompareDialog *dialog = [[NppCompareDialog alloc] init];
  NSArray<NSString *> *chosen = [dialog run];
  if (!chosen.count) return;
  std::vector<std::string> paths;
  for (NSString *p in chosen) paths.push_back(p.UTF8String ?: "");
  if (paths.size() == 1) {
    // One selected file: compare it against the active editor's buffer
    // (works even if its backing file was moved/deleted or is unsaved).
    std::string currentPath = CurrentFilePath();
    std::vector<std::string> currentLines = CurrentEditorLines();
    if (!currentLines.empty() || !currentPath.empty()) {
      std::string errB;
      std::vector<std::string> selected = ReadLines(paths[0], &errB);
      std::vector<DiffRow> rows = BuildPairRows(
          currentPath.empty() ? "current editor" : currentPath, currentLines,
          paths[0], selected, "", errB);
      ShowDiffRows(rows, @"Compare — 2 files");
      return;
    }
    ShowMessage(@"Compare Files",
                @"Add at least two files with \"Add Files...\", or add "
                @"exactly one file to compare it against the current "
                @"editor file. Open a file in the editor first if needed.");
    return;
  }
  ShowDiff(paths);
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

// Compares the live editor buffers (not the files on disk), so unsaved
// changes and untitled documents are included. With exactly two files
// open this is the same Meld-style result as Compare Files...
void CompareOpenFilesCmd(void *) {
  if (!g_data.sendMessage) return;
  intptr_t count = g_data.sendMessage(g_data.nppHandle, NPPM_GETNBOPENFILES, 0, 0);
  if (count < 2) {
    ShowMessage(@"Compare Open Files",
                @"Open at least two files in the editor first, or use "
                @"Compare Files... to pick files.");
    return;
  }
  std::vector<DiffRow> rows;
  std::string firstLabel;
  std::vector<std::string> firstLines;
  for (intptr_t i = 0; i < count; i++) {
    std::string label = QueryEditorText(NPPM_GETEDITORNAME, i);
    if (label.empty()) label = "File " + std::to_string(i + 1);
    std::vector<std::string> lines =
        SplitLinesText(QueryEditorText(NPPM_GETEDITORTEXT, i));
    if (i == 0) {
      firstLabel = label;
      firstLines = lines;
      continue;
    }
    if (!rows.empty()) rows.push_back({"", "", "", 5});
    std::vector<DiffRow> pair =
        BuildPairRows(firstLabel, firstLines, label, lines, "", "");
    rows.insert(rows.end(), pair.begin(), pair.end());
  }
  ShowDiffRows(rows, [NSString stringWithFormat:@"Compare — %lld files",
                                                (long long)count]);
}

void NoopFunc(void *);
void ToggleIgnoreCase(void *);
void ToggleIgnoreWhitespace(void *);
void ToggleIgnoreEmptyLines(void *);

NppFuncItem g_funcs[] = {
    {"Compare Files...", 0, nullptr, CompareFilesCmd},
    {"Compare Open Files", 0, nullptr, CompareOpenFilesCmd},
    {"", 0, nullptr, NoopFunc},
    {"Ignore Case", 0, nullptr, ToggleIgnoreCase},
    {"Ignore Whitespace", 0, nullptr, ToggleIgnoreWhitespace},
    {"Ignore Empty Lines", 0, nullptr, ToggleIgnoreEmptyLines},
    {"", 0, nullptr, nullptr},
};

void NoopFunc(void *) {}

void RefreshToggleName(int idx, bool on, const char *name) {
  std::snprintf(g_funcs[idx]._funcName, sizeof(g_funcs[idx]._funcName), "%s%s",
                on ? "✓ " : "", name);
}

void ToggleIgnoreCase(void *) {
  g_ignoreCase = !g_ignoreCase;
  RefreshToggleName(3, g_ignoreCase, "Ignore Case");
}
void ToggleIgnoreWhitespace(void *) {
  g_ignoreWhitespace = !g_ignoreWhitespace;
  RefreshToggleName(4, g_ignoreWhitespace, "Ignore Whitespace");
}
void ToggleIgnoreEmptyLines(void *) {
  g_ignoreEmptyLines = !g_ignoreEmptyLines;
  RefreshToggleName(5, g_ignoreEmptyLines, "Ignore Empty Lines");
}

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Shows two texts (typically current buffer vs. git HEAD blob) in the
// Meld-style window; used by the host's Git > Diff vs. HEAD action.
extern "C" void CompareShowTexts(const char *labelA, const char *textA,
                                 const char *labelB, const char *textB) {
  if (!labelA || !textA || !labelB || !textB) return;
  std::vector<DiffRow> rows = BuildPairRows(
      labelA, SplitLinesText(textA), labelB, SplitLinesText(textB), "", "");
  ShowDiffRows(rows, @"Compare — 2 files");
}

// Buffer-filling entry points for the host test (plain unified diff text).
extern "C" int CompareFormatTwoFiles(const char *a, const char *b, char *buf, int cap) {
  if (!a || !b) return 0;
  return CopyOut(FormatTwo(a, b), buf, cap);
}

extern "C" int CompareFormatFiles(const char *const *paths, int count, char *buf, int cap) {
  if (!paths || count < 2) return 0;
  std::vector<std::string> list;
  for (int i = 0; i < count; i++) list.emplace_back(paths[i] ?: "");
  return CopyOut(FormatFiles(list), buf, cap);
}
