// "Hex Viewer" plugin for the macOS port: a small binary editor in its
// own window. Open bytes with offset | 16 hex bytes | ASCII rows; the hex
// cells are editable (type a two-digit byte value), and Save / Save As
// write the buffer back to disk. This works on files independently of the
// text editor (Scintilla itself is text-only here), up to 64 MiB.
//
// Menu command (Plugins > HexViewer):
//   Toggle Hex Viewer - show/hide the hex editor window
//
// The byte helpers are exported for the host test:
//   HexParseByte(const char *)            -> 0..255 or -1 when invalid
//   HexDumpRow(data, len, offset)         -> malloc'd "offset  hex  |ascii|"
//   HexApplyEdit(data, len, pos, hex)     -> 1 when the edit was applied
// (returned strings are caller-freed with free()).
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/HexViewer.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface HexTableDataSource : NSObject <NSTableViewDataSource, NSTableViewDelegate>
@property(nonatomic) NSInteger bytesPerRow;
@property(nonatomic, strong) NSMutableData *data;
@property(nonatomic, assign) BOOL dirty;
@end

@interface HexToolbarTarget : NSObject
- (void)open:(id)sender;
- (void)save:(id)sender;
- (void)saveAs:(id)sender;
@end

static HexToolbarTarget *g_toolbarTarget = nil;

namespace {

NppData g_data = {};
constexpr size_t kMaxFileSize = 64ull * 1024 * 1024;
constexpr NSInteger kBytesPerRow = 16;

int HexValue(char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

int ParseHexByte(const char *s) {
  if (!s) return -1;
  while (*s == ' ' || *s == '\t') s++;
  int hi = HexValue(s[0]);
  int lo = hi >= 0 ? HexValue(s[1]) : -1;
  if (hi < 0 || lo < 0) return -1;
  // Trailing content other than whitespace invalidates the edit.
  const char *rest = s + 2;
  while (*rest == ' ' || *rest == '\t') rest++;
  if (*rest != '\0') return -1;
  return hi * 16 + lo;
}

std::string AsciiColumn(const unsigned char *data, size_t len, size_t offset) {
  std::string out;
  size_t avail = offset < len ? std::min(len - offset, (size_t)kBytesPerRow) : 0;
  for (size_t i = 0; i < avail; i++) {
    unsigned char c = data[offset + i];
    out += (c >= 0x20 && c < 0x7F) ? (char)c : '.';
  }
  return out;
}

std::string DumpRow(const unsigned char *data, size_t len, size_t offset) {
  char head[32];
  std::snprintf(head, sizeof(head), "%08zX  ", offset);
  std::string out = head;
  size_t avail = offset < len ? std::min(len - offset, (size_t)kBytesPerRow) : 0;
  for (size_t i = 0; i < (size_t)kBytesPerRow; i++) {
    if (i < avail) {
      char byteText[8];
      std::snprintf(byteText, sizeof(byteText), "%02X ", data[offset + i]);
      out += byteText;
    } else {
      out += "   ";
    }
    if (i == 7) out += " ";
  }
  out += " |";
  out += AsciiColumn(data, len, offset);
  out += "|";
  return out;
}

NSWindow *g_window = nil;
NSTableView *g_table = nil;
NSTextField *g_status = nil;
HexTableDataSource *g_dataSource = nil;
NSString *g_path = nil;

void UpdateTitle() {
  if (!g_window) return;
  NSString *name = g_path ? [g_path lastPathComponent] : @"Untitled";
  g_window.title = [NSString stringWithFormat:@"%@%@ — Hex Viewer", name,
                                              g_dataSource.dirty ? @" *" : @""];
}

void UpdateStatus() {
  NSUInteger len = g_dataSource.data.length;
  NSInteger rows = (NSInteger)((len + kBytesPerRow - 1) / kBytesPerRow);
  g_status.stringValue = [NSString
      stringWithFormat:@"%lu bytes · %ld rows · 16 bytes/row%s", (unsigned long)len,
                       (long)rows, g_dataSource.dirty ? " · modified" : ""];
}

void SaveToPath(NSString *path) {
  if (!path) return;
  NSError *error = nil;
  if (![g_dataSource.data writeToFile:path options:0 error:&error]) {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Save failed";
    alert.informativeText = error.localizedDescription ?: @"";
    [alert runModal];
    return;
  }
  g_path = path;
  g_dataSource.dirty = NO;
  UpdateTitle();
  UpdateStatus();
}

void OpenHexViewerWindow(void) {
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 980, 560);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Hex Viewer";
    NSView *content = g_window.contentView;
    NSScrollView *scroll = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(0, 40, rect.size.width, rect.size.height - 40)];
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    g_table = [[NSTableView alloc] initWithFrame:NSZeroRect];
    g_table.allowsColumnReordering = NO;
    g_table.rowHeight = 20;
    g_dataSource = [[HexTableDataSource alloc] init];
    g_dataSource.bytesPerRow = kBytesPerRow;
    g_dataSource.data = [NSMutableData data];
    g_table.dataSource = g_dataSource;
    g_table.delegate = g_dataSource;
    scroll.documentView = g_table;
    [content addSubview:scroll];

    NSTableColumn *offsetCol = [[NSTableColumn alloc]
        initWithIdentifier:@"offset"];
    offsetCol.title = @"Offset";
    offsetCol.width = 92;
    [g_table addTableColumn:offsetCol];
    for (NSInteger c = 0; c < kBytesPerRow; c++) {
      NSTableColumn *col = [[NSTableColumn alloc]
          initWithIdentifier:[NSString stringWithFormat:@"b%ld", (long)c]];
      col.title = [NSString stringWithFormat:@"%02lX", (long)c];
      col.width = 30;
      [g_table addTableColumn:col];
    }
    NSTableColumn *asciiCol = [[NSTableColumn alloc]
        initWithIdentifier:@"ascii"];
    asciiCol.title = @"ASCII";
    asciiCol.width = 190;
    [g_table addTableColumn:asciiCol];

    if (!g_toolbarTarget) g_toolbarTarget = [[HexToolbarTarget alloc] init];
    NSArray *buttonTitles = @[ @"Open…", @"Save", @"Save As…" ];
    NSArray *buttonActions = @[ @"open:", @"save:", @"saveAs:" ];
    for (NSUInteger i = 0; i < buttonTitles.count; i++) {
      NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 84, 28)];
      b.title = buttonTitles[i];
      b.bezelStyle = NSBezelStyleRounded;
      b.target = g_toolbarTarget;
      b.action = NSSelectorFromString(buttonActions[i]);
      b.autoresizingMask = NSViewMinYMargin | NSViewMaxXMargin;
      CGFloat x = rect.size.width - 12 - (CGFloat)(buttonTitles.count - i) * 92;
      b.frame = NSMakeRect(x, 6, 84, 28);
      [content addSubview:b];
    }

    g_status = [[NSTextField alloc] initWithFrame:NSMakeRect(12, 10, 560, 20)];
    g_status.editable = NO;
    g_status.selectable = NO;
    g_status.drawsBackground = NO;
    g_status.autoresizingMask = NSViewMinYMargin;
    g_status.stringValue = @"No file open — use Open…";
    [content addSubview:g_status];
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  UpdateTitle();
  UpdateStatus();
}

void ToggleHexViewer(void *) {
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  OpenHexViewerWindow();
}

NppFuncItem g_funcs[] = {
    {"Toggle Hex Viewer", 0, nullptr, ToggleHexViewer},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation HexToolbarTarget

- (void)open:(id)sender {
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  panel.canChooseFiles = YES;
  panel.canChooseDirectories = NO;
  panel.allowsMultipleSelection = NO;
  if ([panel runModal] != NSModalResponseOK) return;
  NSURL *url = panel.URLs.firstObject;
  if (!url) return;
  NSError *error = nil;
  NSData *data = [NSData dataWithContentsOfURL:url
                                       options:0
                                         error:&error];
  if (!data) {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Open failed";
    alert.informativeText = error.localizedDescription ?: @"";
    [alert runModal];
    return;
  }
  if (data.length > kMaxFileSize) {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"File too large";
    alert.informativeText =
        @"The Hex Viewer supports files up to 64 MiB.";
    [alert runModal];
    return;
  }
  g_dataSource.data = [data mutableCopy];
  g_dataSource.dirty = NO;
  g_path = url.path;
  [g_table reloadData];
  UpdateTitle();
  UpdateStatus();
}

- (void)save:(id)sender {
  if (g_path) {
    SaveToPath(g_path);
    return;
  }
  [self saveAs:sender];
}

- (void)saveAs:(id)sender {
  NSSavePanel *panel = [NSSavePanel savePanel];
  if (g_path) panel.nameFieldStringValue = [g_path lastPathComponent];
  if ([panel runModal] != NSModalResponseOK) return;
  SaveToPath(panel.URL.path);
}

@end

@implementation HexTableDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
  NSUInteger len = self.data.length;
  if (len == 0) return 0;
  return (NSInteger)((len + self.bytesPerRow - 1) / self.bytesPerRow);
}

- (BOOL)tableView:(NSTableView *)tableView
    shouldEditTableColumn:(NSTableColumn *)tableColumn
                      row:(NSInteger)row {
  NSString *ident = tableColumn.identifier;
  return ident.length > 1 && [ident characterAtIndex:0] == 'b';
}

- (void)markDirtyAndRefreshRow:(NSInteger)row {
  self.dirty = YES;
  UpdateTitle();
  UpdateStatus();
  [g_table reloadData];
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(NSTableColumn *)tableColumn
                          row:(NSInteger)row {
  const unsigned char *bytes = (const unsigned char *)self.data.bytes;
  NSUInteger len = self.data.length;
  NSUInteger base = (NSUInteger)row * (NSUInteger)self.bytesPerRow;
  NSString *ident = tableColumn.identifier;
  if ([ident isEqualToString:@"offset"])
    return [NSString stringWithFormat:@"%08lX", (unsigned long)base];
  if ([ident isEqualToString:@"ascii"]) {
    std::string ascii = AsciiColumn(bytes, len, base);
    return [NSString stringWithUTF8String:ascii.c_str()] ?: @"";
  }
  if (ident.length > 1 && [ident characterAtIndex:0] == 'b') {
    NSUInteger col = (NSUInteger)[ident substringFromIndex:1].integerValue;
    NSUInteger pos = base + col;
    if (pos >= len) return @"";
    return [NSString stringWithFormat:@"%02X", bytes[pos]];
  }
  return @"";
}

- (void)tableView:(NSTableView *)tableView
   setObjectValue:(id)objectValue
   forTableColumn:(NSTableColumn *)tableColumn
              row:(NSInteger)row {
  NSString *ident = tableColumn.identifier;
  if (ident.length < 2 || [ident characterAtIndex:0] != 'b') return;
  int value = ParseHexByte([objectValue UTF8String]);
  if (value < 0) {
    [tableView reloadData];
    return;
  }
  NSUInteger col = (NSUInteger)[ident substringFromIndex:1].integerValue;
  NSUInteger pos = (NSUInteger)row * (NSUInteger)self.bytesPerRow + col;
  if (pos >= self.data.length) return;
  unsigned char byte = (unsigned char)value;
  [(NSMutableData *)self.data replaceBytesInRange:NSMakeRange(pos, 1)
                                        withBytes:&byte];
  [self markDirtyAndRefreshRow:row];
}

@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported helpers for the host test (strings caller-freed with free()).
extern "C" int HexParseByte(const char *s) { return ParseHexByte(s); }

extern "C" char *HexDumpRow(const unsigned char *data, long long len,
                             long long offset) {
  std::string row = DumpRow(data ? data : (const unsigned char *)"",
                            len > 0 ? (size_t)len : 0,
                            offset > 0 ? (size_t)offset : 0);
  char *out = (char *)std::malloc(row.size() + 1);
  if (out) std::memcpy(out, row.c_str(), row.size() + 1);
  return out;
}

extern "C" int HexApplyEdit(unsigned char *data, long long len, long long pos,
                            const char *hex) {
  if (!data || pos < 0 || pos >= len) return 0;
  int value = ParseHexByte(hex);
  if (value < 0) return 0;
  data[pos] = (unsigned char)value;
  return 1;
}
