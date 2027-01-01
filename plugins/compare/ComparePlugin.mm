// "Compare" plugin for the macOS port: compares two or more files and
// shows a colored, scrollable unified diff in its own window.
//
// Menu commands:
//   Compare Files...   - pick two or more files in a file dialog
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
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

NppData g_data = {};

std::vector<std::string> ReadLines(const std::string &path, bool *ok) {
  *ok = false;
  FILE *f = std::fopen(path.c_str(), "rb");
  if (!f) return {};
  std::string data;
  char chunk[8192];
  size_t got;
  while ((got = std::fread(chunk, 1, sizeof(chunk), f)) > 0) data.append(chunk, got);
  std::fclose(f);
  *ok = true;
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

struct Op {
  int kind;  // 0 = equal, 1 = deleted (only in A), 2 = inserted (only in B)
  const std::string *text;
  int aIndex;
  int bIndex;
};

std::vector<Op> ComputeOps(const std::vector<std::string> &a,
                           const std::vector<std::string> &b) {
  std::vector<Op> ops;
  int ai = 0, bi = 0;
  auto emitEq = [&](const std::string *t) { ops.push_back({0, t, ai, bi}); ai++; bi++; };
  auto emitDel = [&](const std::string *t) { ops.push_back({1, t, ai, bi}); ai++; };
  auto emitIns = [&](const std::string *t) { ops.push_back({2, t, ai, bi}); bi++; };

  const size_t na = a.size(), nb = b.size();
  size_t pre = 0;
  while (pre < na && pre < nb && a[pre] == b[pre]) pre++;
  size_t suf = 0;
  while (suf < na - pre && suf < nb - pre && a[na - 1 - suf] == b[nb - 1 - suf]) suf++;
  for (size_t i = 0; i < pre; i++) emitEq(&a[i]);

  const size_t ma = na - pre - suf, mb = nb - pre - suf;
  const std::string *midA = ma ? &a[pre] : nullptr;
  const std::string *midB = mb ? &b[pre] : nullptr;
  const long long cells = (long long)ma * (long long)mb;
  if (cells <= 4000000) {
    // LCS length table over the differing middle section, then backtrack.
    std::vector<int> dp((ma + 1) * (mb + 1), 0);
    auto cell = [&](size_t i, size_t j) -> int & { return dp[i * (mb + 1) + j]; };
    for (size_t i = ma; i-- > 0;) {
      for (size_t j = mb; j-- > 0;) {
        cell(i, j) = (midA[i] == midB[j]) ? cell(i + 1, j + 1) + 1
                                          : std::max(cell(i + 1, j), cell(i, j + 1));
      }
    }
    size_t i = 0, j = 0;
    while (i < ma && j < mb) {
      if (midA[i] == midB[j]) {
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
        if (midA[k] == midB[k]) {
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

std::string FormatTwo(const std::string &pathA, const std::string &pathB) {
  std::string out = "--- " + pathA + "\n+++ " + pathB + "\n";
  bool okA = false, okB = false;
  std::vector<std::string> a = ReadLines(pathA, &okA);
  std::vector<std::string> b = ReadLines(pathB, &okB);
  if (!okA || !okB) return out + "(could not read file)\n";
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

NSPanel *g_panel = nil;
NSTextView *g_textView = nil;

void ShowDiff(const std::vector<std::string> &paths) {
  std::string plain = FormatFiles(paths);
  if (plain.empty()) return;
  NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] init];
  NSFont *font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
  NSFont *bold = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightBold];
  NSColor *redBg = [NSColor colorWithSRGBRed:0.96 green:0.82 blue:0.82 alpha:1];
  NSColor *greenBg = [NSColor colorWithSRGBRed:0.82 green:0.96 blue:0.82 alpha:1];
  NSColor *hunkBg = [NSColor colorWithSRGBRed:0.98 green:0.93 blue:0.78 alpha:1];
  NSString *text = [NSString stringWithUTF8String:plain.c_str()];
  for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
    NSFont *f = font;
    NSColor *bg = nil;
    if ([line hasPrefix:@"@@"]) {
      f = bold;
      bg = hunkBg;
    } else if ([line hasPrefix:@"---"] || [line hasPrefix:@"+++"] || [line hasPrefix:@"==="]) {
      f = bold;
    } else if ([line hasPrefix:@"-"]) {
      bg = redBg;
    } else if ([line hasPrefix:@"+"]) {
      bg = greenBg;
    }
    NSMutableDictionary *attrs = [@{NSFontAttributeName : f} mutableCopy];
    if (bg) attrs[NSBackgroundColorAttributeName] = bg;
    [attr appendAttributedString:[[NSAttributedString alloc]
                                    initWithString:[line stringByAppendingString:@"\n"]
                                        attributes:attrs]];
  }
  if (!g_panel) {
    NSRect rect = NSMakeRect(0, 0, 960, 620);
    g_panel = [[NSPanel alloc] initWithContentRect:rect
                                         styleMask:(NSWindowStyleMaskTitled |
                                                    NSWindowStyleMaskClosable |
                                                    NSWindowStyleMaskResizable)
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
    g_panel.releasedWhenClosed = NO;
    g_panel.title = @"Compare";
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:rect];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.borderType = NSNoBorder;
    g_textView = [[NSTextView alloc] initWithFrame:scroll.bounds];
    g_textView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_textView.editable = NO;
    g_textView.richText = YES;
    scroll.documentView = g_textView;
    [g_panel.contentView addSubview:scroll];
  }
  g_panel.title = [NSString stringWithFormat:@"Compare — %lu files",
                                             (unsigned long)paths.size()];
  [g_textView.textStorage setAttributedString:attr];
  [g_panel makeKeyAndOrderFront:nil];
  [NSApp activateIgnoringOtherApps:YES];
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

void CompareFilesCmd(void *) {
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  panel.canChooseFiles = YES;
  panel.canChooseDirectories = NO;
  panel.allowsMultipleSelection = YES;
  panel.title = @"Choose files to compare";
  panel.message = @"Select two or more files (Cmd-click for multiple). "
                  @"A single file is compared against the current file.";
  if ([panel runModal] != NSModalResponseOK) return;
  std::vector<std::string> paths;
  for (NSURL *url in panel.URLs) paths.push_back(url.path.UTF8String ?: "");
  if (paths.size() == 1) {
    // One selected file: compare it against the file in the active editor.
    std::string current = CurrentFilePath();
    if (!current.empty()) {
      std::vector<std::string> pair{current, paths[0]};
      ShowDiff(pair);
      return;
    }
    ShowMessage(@"Compare Files",
                @"Select at least two files (Cmd-click for multiple), or open "
                @"a file in the editor and select one file to compare it "
                @"against the current file.");
    return;
  }
  if (paths.size() < 2) {
    ShowMessage(@"Compare Files",
                @"Select at least two files (Cmd-click for multiple), or open "
                @"a file in the editor and select one file to compare it "
                @"against the current file.");
    return;
  }
  ShowDiff(paths);
}

void CompareOpenFilesCmd(void *) {
  if (!g_data.sendMessage) return;
  char *arr[128] = {};
  intptr_t n = g_data.sendMessage(g_data.nppHandle, NPPM_GETOPENFILENAMES, 128,
                                  reinterpret_cast<intptr_t>(arr));
  std::vector<std::string> paths;
  for (intptr_t i = 0; i < n && i < 128; i++) {
    if (arr[i]) paths.emplace_back(arr[i]);
    std::free(arr[i]);
  }
  if (paths.size() < 2) {
    ShowMessage(@"Compare Open Files",
                @"Open at least two files in the editor first (saved files "
                @"are compared), or use Compare Files... to pick files.");
    return;
  }
  ShowDiff(paths);
}

NppFuncItem g_funcs[] = {
    {"Compare Files...", 0, nullptr, CompareFilesCmd},
    {"Compare Open Files", 0, nullptr, CompareOpenFilesCmd},
    {"", 0, nullptr, nullptr},
};

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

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
