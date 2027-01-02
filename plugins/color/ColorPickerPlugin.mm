// "Color Picker" plugin for the macOS port:
//   Insert Color…        - opens the macOS color panel; picking a color
//                          inserts it into the focused editor as hex
//                          (#RRGGBB, or #RRGGBBAA when alpha < 1), live
//                          replacing the previously inserted value while
//                          the panel is dragged.
//   Toggle Color Preview - lists every color in the focused editor
//                          (hex, rgb()/rgba(), hsl()/hsla()) with a swatch,
//                          normalized hex, source token and line; clicking
//                          a row jumps to and selects the occurrence.
//
// The scanner core is exported for the host test:
//   ColorParseToken(s, rgba)  -> 1 when s is a supported color token
//   ColorScanText(text)       -> malloc'd "line:col\toffset\ttoken\t#HEX\n"
//                                per match (caller frees)
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/ColorPicker.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface ColorPreviewDataSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic, strong) NSArray<NSDictionary *> *matches;
@end

@interface ColorPickerTarget : NSObject
- (void)changeColor:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kSciSetSel = 2160;
constexpr unsigned int kSciReplaceSel = 2170;
constexpr unsigned int kSciGoToPos = 2025;

NppData g_data = {};

bool IsHexDigit(char c) { return std::isxdigit((unsigned char)c) != 0; }

int HexValue(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

void HslToRgb(double h, double s, double l, unsigned char rgba[4]) {
  h = std::fmod(h, 360.0);
  if (h < 0) h += 360.0;
  double c = (1.0 - std::fabs(2.0 * l - 1.0)) * s;
  double x = c * (1.0 - std::fabs(std::fmod(h / 60.0, 2.0) - 1.0));
  double m = l - c / 2.0;
  double r = 0, g = 0, b = 0;
  if (h < 60) { r = c; g = x; }
  else if (h < 120) { r = x; g = c; }
  else if (h < 180) { g = c; b = x; }
  else if (h < 240) { g = x; b = c; }
  else if (h < 300) { r = x; b = c; }
  else { r = c; b = x; }
  rgba[0] = (unsigned char)std::lround((r + m) * 255.0);
  rgba[1] = (unsigned char)std::lround((g + m) * 255.0);
  rgba[2] = (unsigned char)std::lround((b + m) * 255.0);
}

// Parses a number (integer or decimal) at s[pos]; advances pos past it.
bool ParseCssNumber(const std::string &s, size_t &pos, double &value) {
  size_t start = pos;
  bool anyDigit = false;
  bool seenDot = false;
  while (pos < s.size()) {
    char c = s[pos];
    if (std::isdigit((unsigned char)c)) {
      anyDigit = true;
      pos++;
    } else if (c == '.' && !seenDot) {
      seenDot = true;
      pos++;
    } else {
      break;
    }
  }
  if (!anyDigit) {
    pos = start;
    return false;
  }
  value = std::strtod(s.substr(start, pos - start).c_str(), nullptr);
  return true;
}

void SkipSpaces(const std::string &s, size_t &pos) {
  while (pos < s.size() && (s[pos] == ' ' || s[pos] == '\t')) pos++;
}

bool ParseComponent255(const std::string &s, size_t &pos, unsigned char &out) {
  SkipSpaces(s, pos);
  double v;
  if (!ParseCssNumber(s, pos, v)) return false;
  if (pos < s.size() && s[pos] == '%') {
    pos++;
    if (v < 0 || v > 100) return false;
    out = (unsigned char)std::lround(v * 255.0 / 100.0);
    return true;
  }
  if (v < 0 || v > 255 || std::floor(v) != v) return false;
  out = (unsigned char)v;
  return true;
}

bool ParseAlpha(const std::string &s, size_t &pos, unsigned char &out) {
  SkipSpaces(s, pos);
  double v;
  if (!ParseCssNumber(s, pos, v)) return false;
  if (pos < s.size() && s[pos] == '%') {
    pos++;
    if (v < 0 || v > 100) return false;
    out = (unsigned char)std::lround(v * 255.0 / 100.0);
    return true;
  }
  if (v < 0 || v > 1) return false;
  out = (unsigned char)std::lround(v * 255.0);
  return true;
}

bool ParsePercent(const std::string &s, size_t &pos, double &out01) {
  SkipSpaces(s, pos);
  double v;
  if (!ParseCssNumber(s, pos, v)) return false;
  if (pos >= s.size() || s[pos] != '%') return false;
  pos++;
  if (v < 0 || v > 100) return false;
  out01 = v / 100.0;
  return true;
}

bool Consume(const std::string &s, size_t &pos, char c) {
  SkipSpaces(s, pos);
  if (pos < s.size() && s[pos] == c) {
    pos++;
    return true;
  }
  return false;
}

// Parses an entire token: #RGB, #RGBA, #RRGGBB, #RRGGBBAA, rgb()/rgba(),
// hsl()/hsla(). Returns false for anything else (token must be consumed
// completely, apart from surrounding whitespace).
bool ParseColorToken(const std::string &raw, unsigned char rgba[4]) {
  std::string s = raw;
  size_t b = s.find_first_not_of(" \t\r\n");
  size_t e = s.find_last_not_of(" \t\r\n");
  if (b == std::string::npos) return false;
  s = s.substr(b, e - b + 1);

  rgba[0] = rgba[1] = rgba[2] = 0;
  rgba[3] = 255;

  if (!s.empty() && s[0] == '#') {
    size_t digits = s.size() - 1;
    if (digits != 3 && digits != 4 && digits != 6 && digits != 8) return false;
    int nib[8] = {0};
    for (size_t i = 0; i < digits; i++) {
      int v = HexValue(s[1 + i]);
      if (v < 0) return false;
      nib[i] = v;
    }
    auto byteAt = [&](size_t idx) -> unsigned char {
      if (digits <= 4) return (unsigned char)(nib[idx] * 17);
      return (unsigned char)(nib[idx * 2] * 16 + nib[idx * 2 + 1]);
    };
    rgba[0] = byteAt(0);
    rgba[1] = byteAt(1);
    rgba[2] = byteAt(2);
    if (digits == 4 || digits == 8) rgba[3] = byteAt(3);
    return true;
  }

  std::string lower = s;
  for (char &c : lower) c = (char)std::tolower((unsigned char)c);
  bool isRgb = lower.rfind("rgb(", 0) == 0;
  bool isRgba = lower.rfind("rgba(", 0) == 0;
  bool isHsl = lower.rfind("hsl(", 0) == 0;
  bool isHsla = lower.rfind("hsla(", 0) == 0;
  if (!isRgb && !isRgba && !isHsl && !isHsla) return false;

  size_t pos = lower.find('(') + 1;
  if (isRgb || isRgba) {
    if (!ParseComponent255(s, pos, rgba[0])) return false;
    if (!Consume(s, pos, ',')) return false;
    if (!ParseComponent255(s, pos, rgba[1])) return false;
    if (!Consume(s, pos, ',')) return false;
    if (!ParseComponent255(s, pos, rgba[2])) return false;
    if (isRgba) {
      if (!Consume(s, pos, ',')) return false;
      if (!ParseAlpha(s, pos, rgba[3])) return false;
    }
  } else {
    SkipSpaces(s, pos);
    double h;
    if (!ParseCssNumber(s, pos, h)) return false;
    if (pos < s.size() && (s[pos] == 'd' || s[pos] == 'D')) {
      // deg suffix (only 'deg' supported, case-insensitive via lower copy)
      if (lower.compare(pos, 3, "deg") != 0) return false;
      pos += 3;
    }
    double sat = 0, lig = 0;
    if (!Consume(s, pos, ',')) return false;
    if (!ParsePercent(s, pos, sat)) return false;
    if (!Consume(s, pos, ',')) return false;
    if (!ParsePercent(s, pos, lig)) return false;
    HslToRgb(h, sat, lig, rgba);
    if (isHsla) {
      if (!Consume(s, pos, ',')) return false;
      if (!ParseAlpha(s, pos, rgba[3])) return false;
    }
  }
  if (!Consume(s, pos, ')')) return false;
  SkipSpaces(s, pos);
  return pos == s.size();
}

std::string HexString(const unsigned char rgba[4]) {
  char buf[16];
  if (rgba[3] == 255) {
    std::snprintf(buf, sizeof(buf), "#%02X%02X%02X", rgba[0], rgba[1], rgba[2]);
  } else {
    std::snprintf(buf, sizeof(buf), "#%02X%02X%02X%02X", rgba[0], rgba[1],
                  rgba[2], rgba[3]);
  }
  return buf;
}

struct ColorMatch {
  size_t offset = 0;
  size_t length = 0;
  int line = 1;
  int col = 1;
  std::string token;
  unsigned char rgba[4] = {0, 0, 0, 255};
};

std::vector<ColorMatch> ScanColors(const std::string &text) {
  std::vector<ColorMatch> matches;
  size_t n = text.size();
  int line = 1;
  size_t lineStart = 0;
  size_t i = 0;
  auto advanceLine = [&](size_t to) {
    while (i < to && i < n) {
      if (text[i] == '\n') {
        line++;
        lineStart = i + 1;
      }
      i++;
    }
  };

  while (i < n) {
    advanceLine(i);
    char c = text[i];
    // Hex colors.
    if (c == '#' && i + 1 < n && IsHexDigit(text[i + 1])) {
      size_t j = i + 1;
      while (j < n && IsHexDigit(text[j])) j++;
      size_t digits = j - (i + 1);
      if (digits == 3 || digits == 4 || digits == 6 || digits == 8) {
        unsigned char rgba[4];
        std::string token = text.substr(i, j - i);
        if (ParseColorToken(token, rgba)) {
          matches.push_back({i, j - i, line, (int)(i - lineStart) + 1, token,
                             {rgba[0], rgba[1], rgba[2], rgba[3]}});
        }
      }
      i = j;
      continue;
    }
    // Functional colors: rgb( rgba( hsl( hsla(
    if ((c == 'r' || c == 'R' || c == 'h' || c == 'H') &&
        (i == 0 || !(std::isalnum((unsigned char)text[i - 1]) ||
                     text[i - 1] == '_' || text[i - 1] == '-'))) {
      size_t open = text.find('(', i);
      if (open != std::string::npos && open - i <= 5 && open > i) {
        std::string fname = text.substr(i, open - i);
        for (char &ch : fname) ch = (char)std::tolower((unsigned char)ch);
        if (fname == "rgb" || fname == "rgba" || fname == "hsl" ||
            fname == "hsla") {
          size_t close = text.find(')', open);
          if (close != std::string::npos && close - open <= 64) {
            std::string token = text.substr(i, close - i + 1);
            unsigned char rgba[4];
            if (ParseColorToken(token, rgba)) {
              matches.push_back({i, close - i + 1, line,
                                 (int)(i - lineStart) + 1, token,
                                 {rgba[0], rgba[1], rgba[2], rgba[3]}});
              i = close + 1;
              continue;
            }
          }
        }
      }
    }
    i++;
  }
  return matches;
}

intptr_t SendTo(intptr_t handle, unsigned int msg, uintptr_t w, intptr_t l) {
  return g_data.sendMessage((void *)handle, msg, w, l);
}

intptr_t FocusedHandle() {
  if (!g_data.sendMessage) return 0;
  intptr_t handle =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTSCINTILLA, 0, 0);
  if (!handle && g_data.scintillaMainHandle)
    handle = (intptr_t)g_data.scintillaMainHandle;
  return handle;
}

std::string FocusedText(size_t &outLen) {
  intptr_t handle = FocusedHandle();
  outLen = 0;
  if (!handle) return "";
  intptr_t len = SendTo(handle, kSciGetLength, 0, 0);
  if (len <= 0) return "";
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = SendTo(handle, kSciGetText, (uintptr_t)len + 1,
                        (intptr_t)buffer.data());
  if (got < 0) got = 0;
  if (got > len) got = len;
  outLen = (size_t)got;
  return buffer.substr(0, (size_t)got);
}

bool g_suppressJump = false;

NSWindow *g_window = nil;
NSTableView *g_table = nil;
ColorPreviewDataSource *g_dataSource = nil;
ColorPickerTarget *g_pickerTarget = nil;
intptr_t g_insertStart = -1;  // range of the last inserted color, or -1
intptr_t g_insertLen = 0;

void InsertColorHex(const std::string &hex) {
  intptr_t handle = FocusedHandle();
  if (!handle) return;
  if (g_insertStart >= 0) {
    // Replace the previously inserted value (panel drags fire repeatedly).
    SendTo(handle, kSciSetSel, (uintptr_t)g_insertStart,
           g_insertStart + g_insertLen);
  }
  SendTo(handle, kSciReplaceSel, 0, (intptr_t)hex.c_str());
  intptr_t start = SendTo(handle, kSciGetSelectionStart, 0, 0);
  intptr_t end = SendTo(handle, kSciGetSelectionEnd, 0, 0);
  if (end > start) {
    g_insertStart = start;
    g_insertLen = end - start;
  } else {
    // After REPLACESEL the caret sits after the inserted text.
    g_insertStart = end - (intptr_t)hex.size();
    g_insertLen = (intptr_t)hex.size();
    if (g_insertStart < 0) g_insertStart = -1;
  }
}

void InsertColorCmd(void *) {
  if (!g_data.sendMessage) return;
  if (!g_pickerTarget) g_pickerTarget = [[ColorPickerTarget alloc] init];
  NSColorPanel *panel = [NSColorPanel sharedColorPanel];
  panel.target = g_pickerTarget;
  panel.action = @selector(changeColor:);
  panel.continuous = YES;
  [panel makeKeyAndOrderFront:nil];
}

void RefreshPreview() {
  if (!g_window || !g_table || !g_dataSource) return;
  size_t len = 0;
  std::string text = FocusedText(len);
  std::vector<ColorMatch> matches = ScanColors(text);
  NSMutableArray *rows = [NSMutableArray array];
  for (const ColorMatch &m : matches) {
    [rows addObject:@{
      @"offset" : @(m.offset),
      @"length" : @(m.length),
      @"line" : @(m.line),
      @"col" : @(m.col),
      @"token" : [NSString stringWithUTF8String:m.token.c_str()],
      @"hex" : [NSString stringWithUTF8String:HexString(m.rgba).c_str()],
      @"r" : @(m.rgba[0]),
      @"g" : @(m.rgba[1]),
      @"b" : @(m.rgba[2]),
      @"a" : @(m.rgba[3]),
    }];
  }
  g_dataSource.matches = rows;
  g_suppressJump = YES;
  [g_table reloadData];
  g_suppressJump = NO;
}

void ToggleColorPreview(void *) {
  if (!g_data.sendMessage) return;
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 680, 440);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Color Preview";
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:rect];
    scroll.hasVerticalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    g_table.target = nil;
    g_dataSource = [[ColorPreviewDataSource alloc] init];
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
    addColumn(@"swatch", @"", 64);
    addColumn(@"hex", @"Color", 130);
    addColumn(@"token", @"Source", 230);
    addColumn(@"line", @"Line", 90);
    addColumn(@"col", @"Column", 80);
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  RefreshPreview();
}

NppFuncItem g_funcs[] = {
    {"Insert Color...", 0, nullptr, InsertColorCmd},
    {"Toggle Color Preview", 0, nullptr, ToggleColorPreview},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation ColorPickerTarget

- (void)changeColor:(id)sender {
  NSColor *color = [(NSColorPanel *)sender color];
  NSColor *srgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
  if (!srgb) return;
  CGFloat r = 0, g = 0, b = 0, a = 1;
  [srgb getRed:&r green:&g blue:&b alpha:&a];
  unsigned char rgba[4] = {(unsigned char)std::lround(r * 255.0),
                           (unsigned char)std::lround(g * 255.0),
                           (unsigned char)std::lround(b * 255.0),
                           (unsigned char)std::lround(a * 255.0)};
  InsertColorHex(HexString(rgba));
}

@end

@implementation ColorPreviewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  return (NSInteger)self.matches.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  NSDictionary *m = self.matches[(NSUInteger)row];
  NSString *ident = tableColumn.identifier;
  if ([ident isEqualToString:@"swatch"]) {
    NSColor *color = [NSColor colorWithDeviceRed:[m[@"r"] floatValue] / 255.0
                                           green:[m[@"g"] floatValue] / 255.0
                                            blue:[m[@"b"] floatValue] / 255.0
                                           alpha:[m[@"a"] floatValue] / 255.0];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(52, 14)];
    [image lockFocus];
    [color setFill];
    NSRectFill(NSMakeRect(0, 0, 52, 14));
    [[NSColor controlColor] setStroke];
    NSFrameRect(NSMakeRect(0, 0, 52, 14));
    [image unlockFocus];
    return image;
  }
  if ([ident isEqualToString:@"hex"]) return m[@"hex"];
  if ([ident isEqualToString:@"token"]) return m[@"token"];
  if ([ident isEqualToString:@"line"])
    return [NSString stringWithFormat:@"%@", m[@"line"]];
  if ([ident isEqualToString:@"col"])
    return [NSString stringWithFormat:@"%@", m[@"col"]];
  return @"";
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
  if (g_suppressJump) return;
  NSInteger row = g_table.selectedRow;
  if (row < 0 || row >= (NSInteger)self.matches.count) return;
  NSDictionary *m = self.matches[(NSUInteger)row];
  intptr_t handle = FocusedHandle();
  if (!handle) return;
  intptr_t offset = [m[@"offset"] longLongValue];
  intptr_t length = [m[@"length"] longLongValue];
  SendTo(handle, kSciGoToPos, (uintptr_t)offset, 0);
  SendTo(handle, kSciSetSel, (uintptr_t)offset, offset + length);
}

@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported scanner core for the host test (caller frees with free()).
extern "C" int ColorParseToken(const char *s, unsigned char rgba[4]) {
  if (!s || !rgba) return 0;
  return ParseColorToken(s, rgba) ? 1 : 0;
}

extern "C" char *ColorScanText(const char *text) {
  std::vector<ColorMatch> matches = ScanColors(text ? text : "");
  std::string out;
  for (const ColorMatch &m : matches) {
    char head[64];
    std::snprintf(head, sizeof(head), "%d:%d\t%zu\t", m.line, m.col, m.offset);
    out += head;
    out += m.token;
    out += "\t";
    out += HexString(m.rgba);
    out += "\n";
  }
  char *result = (char *)std::malloc(out.size() + 1);
  if (result) std::memcpy(result, out.c_str(), out.size() + 1);
  return result;
}
