// "JSON Tools" plugin for the macOS port: format, minify, sort keys and
// validate JSON in the focused editor (selection if any, else whole
// document). The parser is a small strict RFC 8259 recursive-descent parser
// that keeps number/string tokens verbatim, so formatting never rewrites
// escapes or numeric spellings. Validation errors carry a byte offset,
// reported as line:column, and the offending position is selected.
//
// Menu commands (Plugins > JSONTools):
//   Format JSON        - pretty-print with two-space indent (ends with \n)
//   Minify JSON        - compact to a single line (no trailing newline)
//   Sort Keys & Format - pretty-print with object keys sorted recursively
//   Validate JSON      - report validity in a small panel; on error, jump
//                        to and select the offending character
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/JSONTools.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cctype>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace {

// SCI_* message ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetCurrentPos = 2008;
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kSciSetSel = 2160;
constexpr unsigned int kSciGoToPos = 2025;
constexpr unsigned int kSciReplaceSel = 2170;
constexpr unsigned int kSciSetText = 2181;
constexpr unsigned int kSciGetText = 2182;

NppData g_data = {};

struct Value {
  enum Kind { Null, Bool, Number, String, Array, Object } kind = Null;
  std::string token;  // verbatim literal for Bool/Number/String (with quotes)
  std::vector<Value> elems;
  std::vector<std::pair<std::string, Value>> members;  // key token, value
};

struct ParseError {
  size_t offset = 0;
  std::string message;
};

class Parser {
 public:
  explicit Parser(const std::string &s) : s_(s) {
    // Skip a single UTF-8 BOM.
    if (s_.size() >= 3 && (unsigned char)s_[0] == 0xEF &&
        (unsigned char)s_[1] == 0xBB && (unsigned char)s_[2] == 0xBF)
      pos_ = 3;
  }

  bool Parse(Value &out) {
    SkipWs();
    if (pos_ >= s_.size()) return Fail(pos_, "empty input");
    if (!ParseValue(out, 0)) return false;
    SkipWs();
    if (pos_ != s_.size()) return Fail(pos_, "trailing characters after JSON value");
    return true;
  }

  const ParseError &error() const { return err_; }

 private:
  bool Fail(size_t at, const char *msg) {
    err_ = {at, msg};
    return false;
  }

  void SkipWs() {
    while (pos_ < s_.size() &&
           (s_[pos_] == ' ' || s_[pos_] == '\t' || s_[pos_] == '\n' || s_[pos_] == '\r'))
      pos_++;
  }

  bool Consume(char c) {
    if (pos_ < s_.size() && s_[pos_] == c) {
      pos_++;
      return true;
    }
    return false;
  }

  bool ParseLiteral(const char *word, Value::Kind kind, Value &out) {
    size_t len = std::strlen(word);
    if (s_.compare(pos_, len, word) != 0) return Fail(pos_, "invalid literal");
    pos_ += len;
    out.kind = kind;
    out.token = word;
    return true;
  }

  bool ParseStringToken(std::string &tok) {
    size_t start = pos_;
    if (!Consume('"')) return Fail(pos_, "expected string");
    while (pos_ < s_.size()) {
      unsigned char c = (unsigned char)s_[pos_];
      if (c == '"') {
        pos_++;
        tok = s_.substr(start, pos_ - start);
        return true;
      }
      if (c == '\\') {
        pos_++;
        if (pos_ >= s_.size()) break;
        char e = s_[pos_];
        if (e == 'u') {
          for (int i = 0; i < 4; i++) {
            pos_++;
            if (pos_ >= s_.size() || !std::isxdigit((unsigned char)s_[pos_]))
              return Fail(pos_, "invalid \\u escape");
          }
          pos_++;
        } else if (e == '"' || e == '\\' || e == '/' || e == 'b' || e == 'f' ||
                   e == 'n' || e == 'r' || e == 't') {
          pos_++;
        } else {
          return Fail(pos_, "invalid escape");
        }
        continue;
      }
      if (c < 0x20) return Fail(pos_, "control character in string");
      pos_++;
    }
    return Fail(start, "unterminated string");
  }

  bool ParseNumber(Value &out) {
    size_t start = pos_;
    Consume('-');
    if (pos_ >= s_.size() || !std::isdigit((unsigned char)s_[pos_]))
      return Fail(pos_, "invalid number");
    if (s_[pos_] == '0') {
      pos_++;
    } else {
      while (pos_ < s_.size() && std::isdigit((unsigned char)s_[pos_])) pos_++;
    }
    if (pos_ < s_.size() && s_[pos_] == '.') {
      pos_++;
      if (pos_ >= s_.size() || !std::isdigit((unsigned char)s_[pos_]))
        return Fail(pos_, "digit expected after decimal point");
      while (pos_ < s_.size() && std::isdigit((unsigned char)s_[pos_])) pos_++;
    }
    if (pos_ < s_.size() && (s_[pos_] == 'e' || s_[pos_] == 'E')) {
      pos_++;
      if (pos_ < s_.size() && (s_[pos_] == '+' || s_[pos_] == '-')) pos_++;
      if (pos_ >= s_.size() || !std::isdigit((unsigned char)s_[pos_]))
        return Fail(pos_, "digit expected in exponent");
      while (pos_ < s_.size() && std::isdigit((unsigned char)s_[pos_])) pos_++;
    }
    out.kind = Value::Number;
    out.token = s_.substr(start, pos_ - start);
    return true;
  }

  bool ParseValue(Value &out, int depth) {
    if (depth > 1000) return Fail(pos_, "nesting too deep");
    SkipWs();
    if (pos_ >= s_.size()) return Fail(pos_, "unexpected end of input");
    char c = s_[pos_];
    if (c == '{') {
      pos_++;
      out.kind = Value::Object;
      SkipWs();
      if (Consume('}')) return true;
      while (true) {
        SkipWs();
        std::string key;
        if (pos_ >= s_.size() || s_[pos_] != '"')
          return Fail(pos_, "expected object key string");
        if (!ParseStringToken(key)) return false;
        SkipWs();
        if (!Consume(':')) return Fail(pos_, "expected ':' after object key");
        Value member;
        if (!ParseValue(member, depth + 1)) return false;
        out.members.emplace_back(std::move(key), std::move(member));
        SkipWs();
        if (Consume('}')) return true;
        if (!Consume(',')) return Fail(pos_, "expected ',' or '}' in object");
      }
    }
    if (c == '[') {
      pos_++;
      out.kind = Value::Array;
      SkipWs();
      if (Consume(']')) return true;
      while (true) {
        Value elem;
        if (!ParseValue(elem, depth + 1)) return false;
        out.elems.push_back(std::move(elem));
        SkipWs();
        if (Consume(']')) return true;
        if (!Consume(',')) return Fail(pos_, "expected ',' or ']' in array");
      }
    }
    if (c == '"') {
      out.kind = Value::String;
      return ParseStringToken(out.token);
    }
    if (c == 't') return ParseLiteral("true", Value::Bool, out);
    if (c == 'f') return ParseLiteral("false", Value::Bool, out);
    if (c == 'n') return ParseLiteral("null", Value::Null, out);
    if (c == '-' || std::isdigit((unsigned char)c)) return ParseNumber(out);
    return Fail(pos_, "unexpected character");
  }

  const std::string &s_;
  size_t pos_ = 0;
  ParseError err_;
};

// Decoded key text for sorting (escapes resolved, \uXXXX incl. surrogate
// pairs as UTF-8). Input is a validated string token including quotes.
std::string DecodeStringToken(const std::string &tok) {
  std::string out;
  auto hex4 = [&](size_t at) -> unsigned {
    unsigned v = 0;
    for (int i = 0; i < 4 && at + i < tok.size(); i++) {
      char c = tok[at + i];
      v <<= 4;
      v += (c >= '0' && c <= '9') ? (unsigned)(c - '0')
           : (c >= 'a' && c <= 'f') ? (unsigned)(c - 'a' + 10)
           : (c >= 'A' && c <= 'F') ? (unsigned)(c - 'A' + 10)
                                    : 0;
    }
    return v;
  };
  auto appendUtf8 = [&](unsigned cp) {
    if (cp < 0x80) {
      out += (char)cp;
    } else if (cp < 0x800) {
      out += (char)(0xC0 | (cp >> 6));
      out += (char)(0x80 | (cp & 0x3F));
    } else if (cp < 0x10000) {
      out += (char)(0xE0 | (cp >> 12));
      out += (char)(0x80 | ((cp >> 6) & 0x3F));
      out += (char)(0x80 | (cp & 0x3F));
    } else {
      out += (char)(0xF0 | (cp >> 18));
      out += (char)(0x80 | ((cp >> 12) & 0x3F));
      out += (char)(0x80 | ((cp >> 6) & 0x3F));
      out += (char)(0x80 | (cp & 0x3F));
    }
  };
  for (size_t i = 1; i + 1 < tok.size(); i++) {
    char c = tok[i];
    if (c != '\\') {
      out += c;
      continue;
    }
    if (++i >= tok.size()) break;
    switch (tok[i]) {
      case 'n': out += '\n'; break;
      case 't': out += '\t'; break;
      case 'r': out += '\r'; break;
      case 'b': out += '\b'; break;
      case 'f': out += '\f'; break;
      case 'u': {
        unsigned cp = hex4(i + 1);
        i += 4;
        if (cp >= 0xD800 && cp <= 0xDBFF && i + 6 < tok.size() &&
            tok[i + 1] == '\\' && tok[i + 2] == 'u') {
          unsigned lo = hex4(i + 3);
          if (lo >= 0xDC00 && lo <= 0xDFFF) {
            cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
            i += 6;
          }
        }
        appendUtf8(cp);
        break;
      }
      default: out += tok[i]; break;
    }
  }
  return out;
}

void SortKeys(Value &v) {
  if (v.kind == Value::Array) {
    for (Value &e : v.elems) SortKeys(e);
  } else if (v.kind == Value::Object) {
    std::stable_sort(v.members.begin(), v.members.end(),
                     [](const std::pair<std::string, Value> &a,
                        const std::pair<std::string, Value> &b) {
                       return DecodeStringToken(a.first) <
                              DecodeStringToken(b.first);
                     });
    for (auto &m : v.members) SortKeys(m.second);
  }
}

void Render(const Value &v, bool pretty, int depth, std::string &out) {
  std::string pad((size_t)depth * 2, ' ');
  std::string inner((size_t)(depth + 1) * 2, ' ');
  switch (v.kind) {
    case Value::Null:
    case Value::Bool:
    case Value::Number:
    case Value::String:
      out += v.token;
      return;
    case Value::Array: {
      if (v.elems.empty()) {
        out += "[]";
        return;
      }
      out += "[";
      for (size_t i = 0; i < v.elems.size(); i++) {
        if (i) out += ",";
        if (pretty) out += "\n" + inner;
        Render(v.elems[i], pretty, depth + 1, out);
      }
      if (pretty) out += "\n" + pad;
      out += "]";
      return;
    }
    case Value::Object: {
      if (v.members.empty()) {
        out += "{}";
        return;
      }
      out += "{";
      for (size_t i = 0; i < v.members.size(); i++) {
        if (i) out += ",";
        if (pretty) out += "\n" + inner;
        out += v.members[i].first;
        out += pretty ? ": " : ":";
        Render(v.members[i].second, pretty, depth + 1, out);
      }
      if (pretty) out += "\n" + pad;
      out += "}";
      return;
    }
  }
}

// Parses `input`; on success returns the rendered text (pretty output ends
// with a newline, compact does not). On failure returns false and fills err.
bool TransformJson(const std::string &input, bool pretty, bool sortKeys,
                   std::string &out, ParseError &err) {
  Value root;
  Parser parser(input);
  if (!parser.Parse(root)) {
    err = parser.error();
    return false;
  }
  if (sortKeys) SortKeys(root);
  out.clear();
  Render(root, pretty, 0, out);
  if (pretty) out += "\n";
  return true;
}

intptr_t Send(unsigned int msg, uintptr_t wParam, intptr_t lParam) {
  return g_data.sendMessage(g_data.scintillaMainHandle, msg, wParam, lParam);
}

// Byte offset -> 1-based "line:column" within `text`.
std::string LineCol(const std::string &text, size_t offset) {
  size_t line = 1, col = 1;
  for (size_t i = 0; i < offset && i < text.size(); i++) {
    if (text[i] == '\n') {
      line++;
      col = 1;
    } else {
      col++;
    }
  }
  return std::to_string(line) + ":" + std::to_string(col);
}

NSPanel *g_panel = nil;

void ShowMessage(const std::string &title, const std::string &message) {
  if (!g_panel) {
    NSRect rect = NSMakeRect(0, 0, 440, 140);
    g_panel = [[NSPanel alloc] initWithContentRect:rect
                                         styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable)
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
    g_panel.releasedWhenClosed = NO;
    g_panel.title = @"JSON Tools";
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(16, 52, 408, 72)];
    label.tag = 1;
    label.editable = NO;
    label.selectable = NO;
    label.drawsBackground = NO;
    label.cell.wraps = YES;
    label.cell.scrollable = NO;
    [g_panel.contentView addSubview:label];
    NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(356, 12, 68, 28)];
    ok.title = @"OK";
    ok.bezelStyle = NSBezelStyleRounded;
    ok.target = g_panel;
    ok.action = @selector(close);
    [g_panel.contentView addSubview:ok];
    [g_panel center];
  }
  NSTextField *label =
      [(NSTextField *)g_panel.contentView viewWithTag:1];
  label.stringValue = [NSString stringWithUTF8String:message.c_str()] ?: @"";
  g_panel.title = [NSString stringWithUTF8String:title.c_str()] ?: @"JSON Tools";
  [g_panel makeKeyAndOrderFront:nil];
}

// The text to process: the selection when non-empty, else the document.
// Returns false when there is nothing to process. baseOffset is where the
// slice starts in the document (for error positioning).
bool FetchTarget(std::string &text, intptr_t &baseOffset, intptr_t &selStart,
                 intptr_t &selEnd) {
  selStart = Send(kSciGetSelectionStart, 0, 0);
  selEnd = Send(kSciGetSelectionEnd, 0, 0);
  if (selEnd > selStart) {
    intptr_t len = selEnd - selStart;
    // SCI_GETTEXT with the full document is simplest and safe here.
    intptr_t docLen = Send(kSciGetLength, 0, 0);
    std::string doc((size_t)docLen + 1, '\0');
    intptr_t got = Send(kSciGetText, (uintptr_t)docLen + 1, (intptr_t)doc.data());
    if (got < 0) got = 0;
    doc.resize((size_t)std::min(got, docLen));
    if (selStart < 0 || selEnd > (intptr_t)doc.size()) return false;
    text = doc.substr((size_t)selStart, (size_t)len);
    baseOffset = selStart;
    return !text.empty();
  }
  intptr_t docLen = Send(kSciGetLength, 0, 0);
  if (docLen <= 0) return false;
  std::string buffer((size_t)docLen + 1, '\0');
  intptr_t got = Send(kSciGetText, (uintptr_t)docLen + 1, (intptr_t)buffer.data());
  if (got < 0) got = 0;
  buffer.resize((size_t)std::min(got, docLen));
  text = buffer;
  baseOffset = 0;
  selStart = selEnd = -1;  // sentinel: no selection, whole document
  return !text.empty();
}

void ReportError(const std::string &target, intptr_t baseOffset,
                 const ParseError &err, const char *action) {
  size_t at = std::min(err.offset, target.size());
  std::string msg = std::string(action) + " failed at line " +
                    LineCol(target, at) + ": " + err.message;
  ShowMessage("JSON Tools", msg);
  if (!g_data.scintillaMainHandle) return;
  intptr_t docAt = baseOffset + (intptr_t)at;
  Send(kSciGoToPos, (uintptr_t)docAt, 0);
  Send(kSciSetSel, (uintptr_t)docAt, docAt + 1);
}

void ApplyTransform(bool pretty, bool sortKeys, const char *action) {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return;
  std::string input;
  intptr_t base = 0, selStart = 0, selEnd = 0;
  if (!FetchTarget(input, base, selStart, selEnd)) return;
  std::string out;
  ParseError err;
  if (!TransformJson(input, pretty, sortKeys, out, err)) {
    ReportError(input, base, err, action);
    return;
  }
  if (out == input) return;
  if (selEnd > selStart && base == selStart) {
    Send(kSciReplaceSel, 0, (intptr_t)out.c_str());
  } else {
    intptr_t caret = Send(kSciGetCurrentPos, 0, 0);
    Send(kSciSetText, 0, (intptr_t)out.c_str());
    if (caret < 0) caret = 0;
    if (caret > (intptr_t)out.size()) caret = (intptr_t)out.size();
    Send(kSciGoToPos, (uintptr_t)caret, 0);
  }
}

void FormatJson(void *) { ApplyTransform(true, false, "Format"); }
void MinifyJson(void *) { ApplyTransform(false, false, "Minify"); }
void SortKeysJson(void *) { ApplyTransform(true, true, "Sort keys and format"); }
void ValidateJson(void *) {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return;
  std::string input;
  intptr_t base = 0, selStart = 0, selEnd = 0;
  if (!FetchTarget(input, base, selStart, selEnd)) {
    ShowMessage("JSON Tools", "Nothing to validate (empty editor/selection).");
    return;
  }
  Value root;
  Parser parser(input);
  if (!parser.Parse(root)) {
    ReportError(input, base, parser.error(), "Validation");
    return;
  }
  ShowMessage("JSON Tools", "Valid JSON.");
}

NppFuncItem g_funcs[] = {
    {"Format JSON", 0, nullptr, FormatJson},
    {"Minify JSON", 0, nullptr, MinifyJson},
    {"Sort Keys & Format", 0, nullptr, SortKeysJson},
    {"Validate JSON", 0, nullptr, ValidateJson},
    {"", 0, nullptr, nullptr},
};

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }
