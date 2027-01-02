// "Image Preview" plugin for the macOS port: shows the focused editor's
// image file (PNG/JPEG/GIF/TIFF/WebP/SVG/…) in its own window with zoom
// controls, and live-updates when the current file changes or is edited
// (debounced via beNotified). An explicit Open… choice previews any file
// until “Follow Editor” picks the editor's file up again.
//
// Menu command (Plugins > ImagePreview):
//   Toggle Image Preview - show/hide the preview window
//
// The format helpers are exported for the host test:
//   ImageProbe(data, len, path)  -> 0 unknown, 1 PNG, 2 JPEG, 3 GIF,
//                                   4 TIFF, 5 WebP, 6 SVG (magic bytes
//                                   first, then the file extension)
//   ImageDimensions(data, len, &w, &h) -> 1 when PNG/GIF/JPEG dimensions
//                                   could be read
//
// Build: compiled by scripts/build.sh into
// Contents/PlugIns/ImagePreview.dylib (or build manually as a .dylib and
// drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>

@interface ImagePreviewTarget : NSObject
- (void)openImage:(id)sender;
- (void)zoomChanged:(id)sender;
- (void)followChanged:(id)sender;
@end

@interface ImageDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

bool IsSpace(char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

std::string LowerAscii(std::string s) {
  for (char &c : s) c = (char)std::tolower((unsigned char)c);
  return s;
}

std::string Trimmed(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && IsSpace(s[b])) b++;
  while (e > b && IsSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

int ProbeFormat(const unsigned char *data, size_t len, const char *path) {
  auto startsWith = [&](const char *magic, size_t magicLen) {
    return len >= magicLen && std::memcmp(data, magic, magicLen) == 0;
  };
  static const unsigned char kPng[] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n'};
  if (len >= sizeof(kPng) && std::memcmp(data, kPng, sizeof(kPng)) == 0) return 1;
  if (len >= 3 && data[0] == 0xFF && data[1] == 0xD8 && data[2] == 0xFF) return 2;
  if (startsWith("GIF87a", 6) || startsWith("GIF89a", 6)) return 3;
  if (startsWith("II*\0", 4) || startsWith("MM\0*", 4)) return 4;
  if (len >= 12 && std::memcmp(data, "RIFF", 4) == 0 &&
      std::memcmp(data + 8, "WEBP", 4) == 0)
    return 5;
  // SVG: look for "<svg" near the start (after an optional XML prolog).
  if (len > 0) {
    std::string head((const char *)data, std::min(len, (size_t)1024));
    std::string lower = LowerAscii(head);
    if (lower.find("<svg") != std::string::npos) return 6;
  }
  // Fall back to the file extension.
  if (path) {
    std::string p = LowerAscii(path);
    auto endsWith = [&](const char *ext) {
      size_t n = std::strlen(ext);
      return p.size() >= n && p.compare(p.size() - n, n, ext) == 0;
    };
    if (endsWith(".png")) return 1;
    if (endsWith(".jpg") || endsWith(".jpeg")) return 2;
    if (endsWith(".gif")) return 3;
    if (endsWith(".tif") || endsWith(".tiff") || endsWith(".bmp")) return 4;
    if (endsWith(".webp")) return 5;
    if (endsWith(".svg")) return 6;
  }
  return 0;
}

bool ReadDimensions(const unsigned char *data, size_t len, int &w, int &h) {
  w = h = 0;
  auto be32 = [&](size_t at) -> unsigned {
    return ((unsigned)data[at] << 24) | ((unsigned)data[at + 1] << 16) |
           ((unsigned)data[at + 2] << 8) | (unsigned)data[at + 3];
  };
  // PNG: IHDR width/height are big-endian at offsets 16/20.
  static const unsigned char kPng[] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n'};
  if (len >= 24 && std::memcmp(data, kPng, sizeof(kPng)) == 0 &&
      std::memcmp(data + 12, "IHDR", 4) == 0) {
    w = (int)be32(16);
    h = (int)be32(20);
    return w > 0 && h > 0;
  }
  // GIF: little-endian logical screen size at 6/8.
  if (len >= 10 && (std::memcmp(data, "GIF87a", 6) == 0 ||
                    std::memcmp(data, "GIF89a", 6) == 0)) {
    w = data[6] | (data[7] << 8);
    h = data[8] | (data[9] << 8);
    return w > 0 && h > 0;
  }
  // JPEG: walk segments looking for SOF0/1/2 (C0/C1/C2).
  if (len >= 4 && data[0] == 0xFF && data[1] == 0xD8) {
    size_t i = 2;
    while (i + 4 <= len) {
      if (data[i] != 0xFF) return false;
      unsigned char marker = data[i + 1];
      if (marker == 0xD8 || marker == 0x01 ||
          (marker >= 0xD0 && marker <= 0xD9)) {
        i += 2;
        continue;
      }
      if (i + 4 > len) return false;
      unsigned segLen = (data[i + 2] << 8) | data[i + 3];
      if (segLen < 2) return false;
      if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
        if (i + 9 > len) return false;
        h = (data[i + 5] << 8) | data[i + 6];
        w = (data[i + 7] << 8) | data[i + 8];
        return w > 0 && h > 0;
      }
      i += 2 + segLen;
    }
  }
  return false;
}

std::string CurrentFilePath() {
  if (!g_data.sendMessage) return "";
  char buffer[4096] = {};
  g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTFILE, 0,
                     reinterpret_cast<intptr_t>(buffer));
  return buffer;
}

NSWindow *g_window = nil;
NSImageView *g_imageView = nil;
NSTextField *g_statusLabel = nil;
NSPopUpButton *g_zoomPopup = nil;
NSButton *g_followCheck = nil;
ImagePreviewTarget *g_target = nil;
std::string g_manualPath;
std::string g_lastShownPath;

enum ZoomMode { kZoomFit = 0, kZoom50 = 1, kZoom100 = 2, kZoom200 = 3 };

void ApplyZoom(NSImage *image) {
  if (!g_imageView || !image) return;
  ZoomMode mode = (ZoomMode)g_zoomPopup.indexOfSelectedItem;
  if (mode == kZoomFit) {
    g_imageView.imageScaling = NSImageScaleProportionallyDown;
    g_imageView.frame = g_imageView.superview.bounds;
  } else {
    g_imageView.imageScaling = NSImageScaleNone;
    double scale = mode == kZoom50 ? 0.5 : mode == kZoom200 ? 2.0 : 1.0;
    NSSize size = image.size;
    g_imageView.frame = NSMakeRect(0, 0, size.width * scale, size.height * scale);
  }
}

void RefreshPreview() {
  if (!g_window || !g_imageView) return;
  bool follow = g_followCheck.state == NSControlStateValueOn;
  std::string path;
  if (!follow && !g_manualPath.empty()) {
    path = g_manualPath;
  } else {
    path = CurrentFilePath();
    if (follow) g_manualPath.clear();
  }
  NSString *nsPath = path.empty() ? nil
                                  : [NSString stringWithUTF8String:path.c_str()];
  NSImage *image = nsPath ? [[NSImage alloc] initWithContentsOfFile:nsPath] : nil;
  g_imageView.image = image;
  if (image) {
    ApplyZoom(image);
    int w = 0, h = 0;
    NSData *data = [NSData dataWithContentsOfFile:nsPath];
    BOOL haveDims = data &&
        ReadDimensions((const unsigned char *)data.bytes, data.length, w, h);
    NSString *name = [nsPath lastPathComponent];
    g_window.title =
        [NSString stringWithFormat:@"%@ — Image Preview", name.length ? name : @"Untitled"];
    g_statusLabel.stringValue = haveDims
        ? [NSString stringWithFormat:@"%@ · %d × %d px", name, w, h]
        : [NSString stringWithFormat:@"%@", name];
  } else {
    g_window.title = @"Image Preview";
    g_statusLabel.stringValue = nsPath
        ? [NSString stringWithFormat:@"Not an image (or missing): %@",
                                     [nsPath lastPathComponent]]
        : @"No file in the focused editor";
  }
  g_lastShownPath = path;
}

void ScheduleRefresh();

void ToggleImagePreview(void *) {
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    if (!g_target) g_target = [[ImagePreviewTarget alloc] init];
    NSRect rect = NSMakeRect(0, 0, 820, 600);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Image Preview";

    NSView *content = g_window.contentView;
    NSScrollView *scroll = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(0, 36, rect.size.width, rect.size.height - 36)];
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.borderType = NSBezelBorder;
    g_imageView = [[NSImageView alloc] initWithFrame:scroll.bounds];
    g_imageView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.documentView = g_imageView;
    [content addSubview:scroll];

    NSButton *openButton = [[NSButton alloc] initWithFrame:NSMakeRect(12, 6, 110, 24)];
    openButton.title = @"Open Image…";
    openButton.bezelStyle = NSBezelStyleRounded;
    openButton.target = g_target;
    openButton.action = @selector(openImage:);
    [content addSubview:openButton];

    g_followCheck = [[NSButton alloc] initWithFrame:NSMakeRect(132, 6, 170, 24)];
    g_followCheck.title = @"Follow focused editor";
    g_followCheck.buttonType = NSButtonTypeSwitch;
    g_followCheck.state = NSControlStateValueOn;
    g_followCheck.target = g_target;
    g_followCheck.action = @selector(followChanged:);
    [content addSubview:g_followCheck];

    NSTextField *zoomLabel = [NSTextField labelWithString:@"Zoom:"];
    zoomLabel.frame = NSMakeRect(660, 8, 44, 20);
    [content addSubview:zoomLabel];
    g_zoomPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(708, 4, 100, 28)];
    [g_zoomPopup addItemsWithTitles:@[ @"Fit", @"50 %", @"100 %", @"200 %" ]];
    g_zoomPopup.target = g_target;
    g_zoomPopup.action = @selector(zoomChanged:);
    [content addSubview:g_zoomPopup];

    g_statusLabel = [[NSTextField alloc] initWithFrame:NSMakeRect(320, 8, 330, 20)];
    g_statusLabel.editable = NO;
    g_statusLabel.drawsBackground = NO;
    g_statusLabel.alignment = NSTextAlignmentRight;
    [content addSubview:g_statusLabel];

    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  RefreshPreview();
}

NppFuncItem g_funcs[] = {
    {"Toggle Image Preview", 0, nullptr, ToggleImagePreview},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation ImagePreviewTarget

- (void)openImage:(id)sender {
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  panel.allowedContentTypes = @[ UTTypeImage ];
  if ([panel runModal] != NSModalResponseOK) return;
  NSURL *url = panel.URLs.firstObject;
  if (!url) return;
  g_manualPath = url.path.UTF8String ?: "";
  if (g_followCheck.state == NSControlStateValueOn)
    g_followCheck.state = NSControlStateValueOff;
  RefreshPreview();
}

- (void)zoomChanged:(id)sender {
  if (g_imageView.image) ApplyZoom(g_imageView.image);
}

- (void)followChanged:(id)sender {
  if (g_followCheck.state == NSControlStateValueOn) g_manualPath.clear();
  RefreshPreview();
}

@end

@implementation ImageDebouncer
- (void)refresh:(id)sender {
  RefreshPreview();
}
@end

namespace {
void ScheduleRefresh() {
  static ImageDebouncer *debouncer = nil;
  if (!debouncer) debouncer = [[ImageDebouncer alloc] init];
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

// Exported format/size helpers for the host test.
extern "C" int ImageProbe(const unsigned char *data, long long len,
                          const char *path) {
  return ProbeFormat(data, len > 0 ? (size_t)len : 0, path);
}

extern "C" int ImageDimensions(const unsigned char *data, long long len,
                               int *w, int *h) {
  if (!w || !h) return 0;
  return ReadDimensions(data, len > 0 ? (size_t)len : 0, *w, *h) ? 1 : 0;
}

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == NPPN_FILECLOSED ||
      code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
