// "HTML Preview" plugin for the macOS port: renders the focused editor's
// HTML in its own WKWebView window and live-updates it while the preview
// is open (editor events arrive via beNotified, debounced). Relative
// resources (CSS, images) resolve against the previewed file's folder.
// JavaScript is disabled in the preview web view.
//
// Menu command (Plugins > HtmlPreview):
//   Toggle Preview - show/hide the live preview window
//
// The page-wrapping core is exported as HtmlWrapPage(const char *) returning
// a malloc'd full HTML document (caller frees): complete documents are
// passed through unchanged, fragments get a minimal page shell. This lets
// the host test drive the core without a GUI.
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/HtmlPreview.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>

@interface HtmlPreviewDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

std::string LowerAscii(const std::string &s) {
  std::string out = s;
  for (char &c : out) c = (char)std::tolower((unsigned char)c);
  return out;
}

// Wraps an HTML fragment in a minimal page; complete documents (with an
// <html tag, case-insensitive) pass through unchanged.
std::string WrapPage(const std::string &html) {
  std::string lower = LowerAscii(html);
  if (lower.find("<html") != std::string::npos) return html;
  return "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\">"
         "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
         "</head><body>\n" +
         html + "\n</body></html>\n";
}

intptr_t SendTo(intptr_t handle, unsigned int msg, uintptr_t w, intptr_t l) {
  return g_data.sendMessage((void *)handle, msg, w, l);
}

// Text of the focused editor (via its current scintilla handle, refreshed
// through NPPM_GETCURRENTSCINTILLA so tab switches are picked up).
std::string CurrentEditorText() {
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

std::string CurrentFilePath() {
  if (!g_data.sendMessage) return "";
  char buffer[4096] = {};
  g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTFILE, 0,
                     reinterpret_cast<intptr_t>(buffer));
  return buffer;
}

NSWindow *g_window = nil;
WKWebView *g_webView = nil;
std::string g_lastPath;

void RefreshPreview() {
  if (!g_window || !g_webView) return;
  std::string path = CurrentFilePath();
  std::string page = WrapPage(CurrentEditorText());
  NSString *html = [NSString stringWithUTF8String:page.c_str()];
  NSURL *base = nil;
  if (!path.empty()) {
    base = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]
                       isDirectory:NO];
    base = [base URLByDeletingLastPathComponent];
  }
  if (!base) base = [NSURL fileURLWithPath:NSTemporaryDirectory()];
  [g_webView loadHTMLString:html ?: @"" baseURL:base];
  if (path != g_lastPath) {
    g_lastPath = path;
    NSString *name = path.empty()
        ? @"HTML Preview"
        : [[NSString stringWithUTF8String:path.c_str()] lastPathComponent];
    g_window.title =
        [NSString stringWithFormat:@"%@ — HTML Preview",
                                   name.length ? name : @"Untitled"];
  }
}

void ScheduleRefresh();

void TogglePreview(void *) {
  if (!g_data.sendMessage) return;
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 820, 600);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"HTML Preview";
    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.defaultWebpagePreferences.allowsContentJavaScript = NO;
    g_webView = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 820, 600)
                                   configuration:cfg];
    g_webView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [g_window.contentView addSubview:g_webView];
    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  [g_window makeFirstResponder:g_webView];
  RefreshPreview();
}

NppFuncItem g_funcs[] = {
    {"Toggle Preview", 0, nullptr, TogglePreview},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation HtmlPreviewDebouncer
- (void)refresh:(id)sender {
  RefreshPreview();
}
@end

namespace {
HtmlPreviewDebouncer *g_debouncer = nil;

void ScheduleRefresh() {
  if (!g_debouncer) g_debouncer = [[HtmlPreviewDebouncer alloc] init];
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

// Exported page-wrapping core for the host test (caller frees with free()).
extern "C" char *HtmlWrapPage(const char *html) {
  std::string page = WrapPage(html ? html : "");
  char *out = (char *)std::malloc(page.size() + 1);
  if (out) std::memcpy(out, page.c_str(), page.size() + 1);
  return out;
}

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
