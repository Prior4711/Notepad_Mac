// "Markdown Preview" plugin for the macOS port: renders the focused
// editor's Markdown as HTML in its own WKWebView window and live-updates
// it while the preview is open (editor events arrive via beNotified,
// debounced). Relative images resolve against the previewed file's folder.
//
// Supported Markdown (small self-contained converter, CommonMark-ish core):
// headings, paragraphs, bold/italic/strikethrough/code spans, links and
// images, ordered/unordered (incl. one nesting level of indentation)
// lists, blockquotes, fenced code blocks, horizontal rules and pipe
// tables. Raw HTML in the source is escaped, never passed through.
//
// Menu command (Plugins > MarkdownPreview):
//   Toggle Preview - show/hide the live preview window
//
// The conversion core is exported as MdPreviewHtml(const char *) returning
// a malloc'd HTML fragment (caller frees) so the host test can drive it
// without a GUI.
//
// Build: compiled by scripts/build.sh into
// Contents/PlugIns/MarkdownPreview.dylib (or build manually as a .dylib and
// drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface MdPreviewDebouncer : NSObject
- (void)refresh:(id)sender;
@end

namespace {

// SCI_* / SCN_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetText = 2182;
constexpr unsigned int kScnModified = 2008;

NppData g_data = {};

bool IsSpace(char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && IsSpace(s[b])) b++;
  while (e > b && IsSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

std::string EscapeHtml(const std::string &s) {
  std::string out;
  out.reserve(s.size());
  for (char c : s) {
    switch (c) {
      case '&': out += "&amp;"; break;
      case '<': out += "&lt;"; break;
      case '>': out += "&gt;"; break;
      case '"': out += "&quot;"; break;
      default: out += c; break;
    }
  }
  return out;
}

std::string EscapeAttr(const std::string &s) { return EscapeHtml(s); }

// Inline rendering: code spans, images, links, bold, italic, strike.
// Everything else is HTML-escaped text. Recursive for link text and
// emphasis contents.
std::string RenderInline(const std::string &s) {
  std::string out;
  size_t i = 0, n = s.size();
  auto findFrom = [&](const std::string &needle, size_t from) {
    return s.find(needle, from);
  };
  while (i < n) {
    char c = s[i];
    // Code span: `...` (runs of backticks treated as literal text here).
    if (c == '`') {
      size_t end = s.find('`', i + 1);
      if (end != std::string::npos && end > i + 1) {
        out += "<code>" + EscapeHtml(s.substr(i + 1, end - i - 1)) + "</code>";
        i = end + 1;
        continue;
      }
    }
    // Image: ![alt](src)
    if (c == '!' && i + 1 < n && s[i + 1] == '[') {
      size_t close = s.find(']', i + 2);
      if (close != std::string::npos && close + 1 < n && s[close + 1] == '(') {
        size_t end = s.find(')', close + 2);
        if (end != std::string::npos) {
          std::string alt = s.substr(i + 2, close - (i + 2));
          std::string src = Trim(s.substr(close + 2, end - (close + 2)));
          out += "<img alt=\"" + EscapeAttr(alt) + "\" src=\"" +
                 EscapeAttr(src) + "\">";
          i = end + 1;
          continue;
        }
      }
    }
    // Link: [text](url)
    if (c == '[') {
      size_t close = s.find(']', i + 1);
      if (close != std::string::npos && close + 1 < n && s[close + 1] == '(') {
        size_t end = s.find(')', close + 2);
        if (end != std::string::npos) {
          std::string text = s.substr(i + 1, close - (i + 1));
          std::string url = Trim(s.substr(close + 2, end - (close + 2)));
          out += "<a href=\"" + EscapeAttr(url) + "\">" +
                 RenderInline(text) + "</a>";
          i = end + 1;
          continue;
        }
      }
    }
    // Bold: **text** or __text__
    if ((c == '*' || c == '_') && i + 1 < n && s[i + 1] == c) {
      std::string mark = s.substr(i, 2);
      size_t end = findFrom(mark, i + 2);
      if (end != std::string::npos && end > i + 2) {
        out += "<strong>" + RenderInline(s.substr(i + 2, end - (i + 2))) +
               "</strong>";
        i = end + 2;
        continue;
      }
    }
    // Strikethrough: ~~text~~
    if (c == '~' && i + 1 < n && s[i + 1] == '~') {
      size_t end = findFrom("~~", i + 2);
      if (end != std::string::npos && end > i + 2) {
        out += "<del>" + RenderInline(s.substr(i + 2, end - (i + 2))) + "</del>";
        i = end + 2;
        continue;
      }
    }
    // Italic: *text* (and _text_ when not inside a word)
    if (c == '*' || (c == '_' && (i == 0 || !std::isalnum((unsigned char)s[i - 1])))) {
      size_t end = s.find(c, i + 1);
      if (end != std::string::npos && end > i + 1) {
        out += "<em>" + RenderInline(s.substr(i + 1, end - (i + 1))) + "</em>";
        i = end + 1;
        continue;
      }
    }
    switch (c) {
      case '&': out += "&amp;"; break;
      case '<': out += "&lt;"; break;
      case '>': out += "&gt;"; break;
      case '"': out += "&quot;"; break;
      default: out += c; break;
    }
    i++;
  }
  return out;
}

bool IsTableSeparator(const std::string &line) {
  std::string t = Trim(line);
  if (t.empty() || t.find('-') == std::string::npos) return false;
  for (char c : t) {
    if (c != '|' && c != '-' && c != ':' && c != ' ') return false;
  }
  return true;
}

std::vector<std::string> SplitCells(const std::string &line) {
  std::vector<std::string> cells;
  size_t start = 0;
  std::string t = Trim(line);
  if (!t.empty() && t.front() == '|') start = 1;
  while (start <= t.size()) {
    size_t bar = t.find('|', start);
    if (bar == std::string::npos) {
      cells.push_back(Trim(t.substr(start)));
      break;
    }
    cells.push_back(Trim(t.substr(start, bar - start)));
    start = bar + 1;
  }
  if (!cells.empty() && cells.back().empty() && !t.empty() &&
      t.back() == '|')
    cells.pop_back();
  return cells;
}

struct ListItem {
  int indent = 0;
  bool ordered = false;
  std::string text;
};

bool ParseListItem(const std::string &line, ListItem &item) {
  size_t i = 0;
  while (i < line.size() && line[i] == ' ') i++;
  if (i >= line.size()) return false;
  item.indent = (int)i;
  char c = line[i];
  if (c == '-' || c == '*' || c == '+') {
    if (i + 1 < line.size() && line[i + 1] == ' ') {
      item.ordered = false;
      item.text = Trim(line.substr(i + 2));
      return true;
    }
    return false;
  }
  if (std::isdigit((unsigned char)c)) {
    size_t j = i;
    while (j < line.size() && std::isdigit((unsigned char)line[j])) j++;
    if (j < line.size() && (line[j] == '.' || line[j] == ')') &&
        j + 1 < line.size() && line[j + 1] == ' ') {
      item.ordered = true;
      item.text = Trim(line.substr(j + 2));
      return true;
    }
  }
  return false;
}

// Emits well-formed nesting by looking ahead: an item stays open when
// the next item nests deeper inside it.
std::string RenderListItems(const std::vector<ListItem> &items) {
  std::string out;
  std::vector<std::pair<int, bool>> stack;
  for (size_t idx = 0; idx < items.size(); idx++) {
    const ListItem &item = items[idx];
    bool nextDeeper = idx + 1 < items.size() &&
                      items[idx + 1].indent > item.indent;
    while (!stack.empty() && stack.back().first > item.indent) {
      out += "</li>\n";
      out += stack.back().second ? "</ol>\n" : "</ul>\n";
      stack.pop_back();
    }
    if (stack.empty()) {
      out += item.ordered ? "<ol>\n" : "<ul>\n";
      stack.emplace_back(item.indent, item.ordered);
    } else if (stack.back().first < item.indent) {
      out += item.ordered ? "<ol>\n" : "<ul>\n";
      stack.emplace_back(item.indent, item.ordered);
    } else if (stack.back().second != item.ordered) {
      out += "</li>\n";
      out += stack.back().second ? "</ol>\n" : "</ul>\n";
      stack.back() = {item.indent, item.ordered};
      out += item.ordered ? "<ol>\n" : "<ul>\n";
    } else {
      out += "</li>\n";
    }
    out += "<li>" + RenderInline(item.text);
    if (!nextDeeper) out += "</li>";
    out += "\n";
  }
  while (!stack.empty()) {
    out += "</li>\n";
    out += stack.back().second ? "</ol>\n" : "</ul>\n";
    stack.pop_back();
  }
  return out;
}

std::vector<std::string> SplitLines(const std::string &s) {
  std::vector<std::string> lines;
  size_t start = 0;
  while (start <= s.size()) {
    size_t nl = s.find('\n', start);
    if (nl == std::string::npos) {
      lines.push_back(s.substr(start));
      break;
    }
    std::string line = s.substr(start, nl - start);
    if (!line.empty() && line.back() == '\r') line.pop_back();
    lines.push_back(std::move(line));
    start = nl + 1;
  }
  return lines;
}

int HeadingLevel(const std::string &line) {
  size_t i = 0;
  while (i < line.size() && line[i] == '#') i++;
  if (i == 0 || i > 6) return 0;
  if (i < line.size() && line[i] != ' ' && line[i] != '\t') return 0;
  return (int)i;
}

bool IsHr(const std::string &line) {
  std::string t;
  for (char c : line)
    if (c != ' ' && c != '\t') t += c;
  if (t.size() < 3) return false;
  char c = t[0];
  if (c != '-' && c != '*' && c != '_') return false;
  return t.find_first_not_of(c) == std::string::npos;
}

// Markdown -> HTML fragment (no <html>/<body> shell; see HtmlPage).
std::string MarkdownToHtml(const std::string &md) {
  std::vector<std::string> lines = SplitLines(md);
  std::string out;
  std::string para;
  std::vector<ListItem> list;

  auto flushPara = [&]() {
    if (!para.empty()) {
      out += "<p>" + RenderInline(Trim(para)) + "</p>\n";
      para.clear();
    }
  };
  auto flushList = [&]() {
    if (!list.empty()) {
      out += RenderListItems(list);
      list.clear();
    }
  };
  auto flush = [&]() {
    flushPara();
    flushList();
  };

  size_t i = 0;
  while (i < lines.size()) {
    const std::string &line = lines[i];
    std::string trimmed = Trim(line);

    // Fenced code block.
    if (trimmed.rfind("```", 0) == 0) {
      flush();
      std::string lang = Trim(trimmed.substr(3));
      out += "<pre><code";
      if (!lang.empty()) out += " class=\"language-" + EscapeAttr(lang) + "\"";
      out += ">";
      i++;
      while (i < lines.size() && Trim(lines[i]).rfind("```", 0) != 0) {
        out += EscapeHtml(lines[i]) + "\n";
        i++;
      }
      if (i < lines.size()) i++;  // closing fence
      out += "</code></pre>\n";
      continue;
    }

    if (trimmed.empty()) {
      flush();
      i++;
      continue;
    }

    // Table: header row followed by a separator row.
    if (trimmed.find('|') != std::string::npos && i + 1 < lines.size() &&
        IsTableSeparator(lines[i + 1])) {
      flush();
      std::vector<std::string> header = SplitCells(line);
      out += "<table>\n<thead><tr>";
      for (const std::string &cell : header)
        out += "<th>" + RenderInline(cell) + "</th>";
      out += "</tr></thead>\n<tbody>\n";
      i += 2;
      while (i < lines.size() && !Trim(lines[i]).empty() &&
             lines[i].find('|') != std::string::npos) {
        out += "<tr>";
        for (const std::string &cell : SplitCells(lines[i]))
          out += "<td>" + RenderInline(cell) + "</td>";
        out += "</tr>\n";
        i++;
      }
      out += "</tbody>\n</table>\n";
      continue;
    }

    int level = HeadingLevel(line);
    if (level > 0) {
      flush();
      std::string text = Trim(line.substr((size_t)level));
      // Strip optional closing hashes.
      while (!text.empty() && text.back() == '#') text.pop_back();
      text = Trim(text);
      std::string tag = "h" + std::to_string(level);
      out += "<" + tag + ">" + RenderInline(text) + "</" + tag + ">\n";
      i++;
      continue;
    }

    if (IsHr(line)) {
      flush();
      out += "<hr>\n";
      i++;
      continue;
    }

    // Blockquote: consecutive '>' lines.
    if (!trimmed.empty() && trimmed[0] == '>') {
      flush();
      std::string quote;
      while (i < lines.size()) {
        std::string t = Trim(lines[i]);
        if (t.empty() || t[0] != '>') break;
        std::string content = Trim(t.substr(1));
        if (!quote.empty()) quote += " ";
        quote += content;
        i++;
      }
      out += "<blockquote><p>" + RenderInline(quote) + "</p></blockquote>\n";
      continue;
    }

    ListItem item;
    if (ParseListItem(line, item)) {
      flushPara();
      list.push_back(item);
      i++;
      continue;
    }

    flushList();
    if (!para.empty()) para += " ";
    para += trimmed;
    i++;
  }
  flush();
  return out;
}

const char *kPageCss = R"CSS(
body { font-family: -apple-system, 'Helvetica Neue', Arial, sans-serif;
       font-size: 14px; line-height: 1.55; color: #1d1d1f;
       margin: 24px auto; max-width: 760px; padding: 0 20px; }
h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1.1em 0 0.5em; }
h1 { font-size: 1.9em; border-bottom: 1px solid #d8d8dc; padding-bottom: 0.25em; }
h2 { font-size: 1.5em; border-bottom: 1px solid #e4e4e8; padding-bottom: 0.2em; }
code { font-family: ui-monospace, Menlo, monospace; font-size: 0.92em;
       background: #f2f2f5; border-radius: 4px; padding: 0.1em 0.35em; }
pre { background: #f6f6f8; border: 1px solid #e2e2e7; border-radius: 6px;
      padding: 12px 14px; overflow-x: auto; }
pre code { background: none; padding: 0; }
blockquote { margin: 0.8em 0; padding: 0.2em 1em; color: #55555c;
             border-left: 4px solid #d8d8dc; }
table { border-collapse: collapse; margin: 1em 0; }
th, td { border: 1px solid #d8d8dc; padding: 5px 10px; text-align: left; }
th { background: #f2f2f5; }
img { max-width: 100%; }
hr { border: none; border-top: 1px solid #d8d8dc; margin: 1.4em 0; }
a { color: #0066cc; }
)CSS";

std::string HtmlPage(const std::string &fragment) {
  return "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\">"
         "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
         "<style>" +
         std::string(kPageCss) +
         "</style></head><body>\n" + fragment + "\n</body></html>\n";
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
  std::string fragment = MarkdownToHtml(CurrentEditorText());
  NSString *html = [NSString stringWithUTF8String:HtmlPage(fragment).c_str()];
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
        ? @"Markdown Preview"
        : [[NSString stringWithUTF8String:path.c_str()]
              lastPathComponent];
    g_window.title = [NSString stringWithFormat:@"%@ — Markdown Preview",
                                                name.length ? name : @"Untitled"];
  }
}

// Debounce target (declared at global scope; implemented below).
MdPreviewDebouncer *g_debouncer = nil;

void ScheduleRefresh() {
  if (!g_debouncer)
    g_debouncer = [[MdPreviewDebouncer alloc] init];
  [NSObject cancelPreviousPerformRequestsWithTarget:g_debouncer
                                           selector:@selector(refresh:)
                                             object:nil];
  [g_debouncer performSelector:@selector(refresh:)
                    withObject:nil
                    afterDelay:0.25];
}

void TogglePreview(void *) {
  if (!g_data.sendMessage) return;
  if (g_window && g_window.visible) {
    [NSObject cancelPreviousPerformRequestsWithTarget:g_debouncer
                                             selector:@selector(refresh:)
                                               object:nil];
    [g_window close];
    return;
  }
  if (!g_window) {
    NSRect rect = NSMakeRect(0, 0, 720, 560);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Markdown Preview";
    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    g_webView = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 720, 560)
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

@implementation MdPreviewDebouncer
- (void)refresh:(id)sender {
  RefreshPreview();
}
@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported conversion core for the host test (caller frees with free()).
extern "C" char *MdPreviewHtml(const char *markdown) {
  std::string html = MarkdownToHtml(markdown ? markdown : "");
  char *out = (char *)std::malloc(html.size() + 1);
  if (out) std::memcpy(out, html.c_str(), html.size() + 1);
  return out;
}

extern "C" void beNotified(NppNotification *n) {
  if (!n) return;
  unsigned code = n->nmhdr.code;
  if (code == NPPN_FILEOPENED || code == kScnModified) {
    if (g_window && g_window.visible) ScheduleRefresh();
  }
}
