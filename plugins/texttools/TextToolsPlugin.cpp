// "Text Tools" plugin for the macOS port: small text helpers that work
// on the selection when there is one, else on the whole document.
//
// Menu commands (Plugins > TextTools):
//   Remove Duplicate Lines - keep the first occurrence of each line
//   Join Lines             - join lines with single spaces (blank lines
//                            dropped, lines trimmed)
//   Wrap Lines (80)        - word-wrap long lines at column 80, keeping
//                            paragraph breaks
//   Slugify                - URL slug: transliterates common accents
//                            (ä -> ae, ß -> ss, é -> e, ...), lowercases,
//                            and collapses non-alphanumeric runs to '-'
//   snake_case             - identifier to snake_case
//   camelCase              - identifier to camelCase
//   PascalCase             - identifier to PascalCase
//
// The transforms are exported for the host test (each returns a malloc'd
// string the caller frees with free()):
//   TextRemoveDuplicateLines, TextJoinLines, TextWrapLines(text, width),
//   TextSlugify, TextToSnakeCase, TextToCamelCase, TextToPascalCase
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/TextTools.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_set>
#include <utility>
#include <vector>

namespace {

// SCI_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetCurrentPos = 2008;
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kSciReplaceSel = 2170;
constexpr unsigned int kSciGoToPos = 2025;
constexpr unsigned int kSciSetText = 2181;
constexpr unsigned int kSciGetText = 2182;

NppData g_data = {};

bool IsSpace(char c) { return c == ' ' || c == '\t' || c == '\r'; }

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && IsSpace(s[b])) b++;
  while (e > b && IsSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

// Lines without their '\n' (and without a trailing '\r'). A trailing\n in
// the input shows up as a final empty line, which callers handle via
// EndsWithNewline.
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

bool EndsWithNewline(const std::string &s) {
  return !s.empty() && s.back() == '\n';
}

std::string JoinLinesWith(const std::vector<std::string> &lines,
                          const char *sep, bool trailingNewline) {
  std::string out;
  for (size_t i = 0; i < lines.size(); i++) {
    if (i) out += sep;
    out += lines[i];
  }
  if (trailingNewline && !out.empty()) out += "\n";
  return out;
}

std::string RemoveDuplicateLines(const std::string &input) {
  bool trailing = EndsWithNewline(input);
  std::vector<std::string> lines = SplitLines(input);
  if (trailing && !lines.empty() && lines.back().empty()) lines.pop_back();
  std::unordered_set<std::string> seen;
  std::vector<std::string> kept;
  for (const std::string &line : lines) {
    if (seen.insert(line).second) kept.push_back(line);
  }
  return JoinLinesWith(kept, "\n", trailing);
}

std::string JoinLines(const std::string &input) {
  bool trailing = EndsWithNewline(input);
  std::vector<std::string> words;
  for (const std::string &line : SplitLines(input)) {
    std::string t = Trim(line);
    if (!t.empty()) words.push_back(t);
  }
  return JoinLinesWith(words, " ", trailing);
}

// Word-wraps each paragraph at `width` columns (measured in bytes, fine
// for the ASCII-dominant text this targets). Words longer than the width
// stay whole on their own line. Blank lines are preserved.
std::string WrapLines(const std::string &input, size_t width) {
  if (width == 0) width = 80;
  bool trailing = EndsWithNewline(input);
  std::vector<std::string> outLines;
  for (const std::string &raw : SplitLines(input)) {
    std::string line = Trim(raw);
    if (line.empty()) {
      outLines.push_back("");
      continue;
    }
    // Split into words.
    std::vector<std::string> words;
    size_t i = 0;
    while (i < line.size()) {
      while (i < line.size() && (line[i] == ' ' || line[i] == '\t')) i++;
      size_t start = i;
      while (i < line.size() && line[i] != ' ' && line[i] != '\t') i++;
      if (i > start) words.push_back(line.substr(start, i - start));
    }
    std::string current;
    for (const std::string &word : words) {
      if (current.empty()) {
        current = word;
      } else if (current.size() + 1 + word.size() <= width) {
        current += " " + word;
      } else {
        outLines.push_back(current);
        current = word;
      }
    }
    if (!current.empty()) outLines.push_back(current);
  }
  // Remove a single trailing empty line produced by a trailing newline;
  // JoinLinesWith re-adds it when the input ended with one.
  if (trailing && !outLines.empty() && outLines.back().empty())
    outLines.pop_back();
  return JoinLinesWith(outLines, "\n", trailing);
}

// Replaces common UTF-8 accented characters with ASCII spellings.
std::string Transliterate(const std::string &s) {
  static const std::pair<std::string, std::string> kMap[] = {
      {"ä", "ae"}, {"ö", "oe"}, {"ü", "ue"}, {"Ä", "ae"}, {"Ö", "oe"},
      {"Ü", "ue"}, {"ß", "ss"}, {"é", "e"},  {"è", "e"},  {"ê", "e"},
      {"à", "a"},  {"á", "a"},  {"â", "a"},  {"ç", "c"},  {"ñ", "n"},
      {"í", "i"},  {"ì", "i"},  {"ó", "o"},   {"ò", "o"},  {"ô", "o"},
      {"ú", "u"},  {"ù", "u"},  {"ý", "y"},   {"ÿ", "y"},  {"æ", "ae"},
      {"œ", "oe"}, {"ø", "o"},  {"å", "a"},  {"đ", "d"},  {"ł", "l"},
  };
  std::string out;
  size_t i = 0;
  while (i < s.size()) {
    bool matched = false;
    for (const auto &pair : kMap) {
      if (s.compare(i, pair.first.size(), pair.first) == 0) {
        out += pair.second;
        i += pair.first.size();
        matched = true;
        break;
      }
    }
    if (!matched) {
      out += s[i];
      i++;
    }
  }
  return out;
}

std::string Slugify(const std::string &input) {
  std::string s = Transliterate(input);
  std::string out;
  bool lastWasDash = true;  // also trims leading dashes
  for (char ch : s) {
    unsigned char c = (unsigned char)ch;
    if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) {
      out += (char)c;
      lastWasDash = false;
    } else if (c >= 'A' && c <= 'Z') {
      out += (char)std::tolower(c);
      lastWasDash = false;
    } else if ((c >= 0x80) || std::isspace(c) || c == '-' || c == '_' ||
               c == '.' || c == '/' || c == '+' || c == ',' || c == ':') {
      // Any other byte (incl. leftover non-ASCII bytes of unmapped
      // characters) separates words.
      if (!lastWasDash) {
        out += '-';
        lastWasDash = true;
      }
    }
    // Other ASCII punctuation is dropped.
  }
  while (!out.empty() && out.back() == '-') out.pop_back();
  return out;
}

// Splits an identifier-ish string into words: on separators, on
// lower->upper transitions, and before the last capital of an acronym
// run (URLValue -> URL, Value).
std::vector<std::string> SplitWords(const std::string &s) {
  std::vector<std::string> words;
  std::string current;
  auto flush = [&]() {
    if (!current.empty()) {
      words.push_back(current);
      current.clear();
    }
  };
  for (size_t i = 0; i < s.size(); i++) {
    unsigned char c = (unsigned char)s[i];
    if (!std::isalnum(c)) {
      flush();
      continue;
    }
    if (!current.empty() && std::isupper(c)) {
      char prev = current.back();
      bool lowerToUpper = std::islower((unsigned char)prev) ||
                          std::isdigit((unsigned char)prev);
      bool acronymBoundary =
          std::isupper((unsigned char)prev) && i + 1 < s.size() &&
          std::islower((unsigned char)s[i + 1]);
      if (lowerToUpper || acronymBoundary) flush();
    }
    current += (char)c;
  }
  flush();
  return words;
}

std::string LowerWord(const std::string &w) {
  std::string out = w;
  for (char &c : out) c = (char)std::tolower((unsigned char)c);
  return out;
}

std::string CapitalizeWord(const std::string &w) {
  std::string out = LowerWord(w);
  if (!out.empty()) out[0] = (char)std::toupper((unsigned char)out[0]);
  return out;
}

enum class CaseStyle { Snake, Camel, Pascal };

std::string JoinWords(const std::vector<std::string> &words, CaseStyle style) {
  std::string out;
  for (size_t i = 0; i < words.size(); i++) {
    if (style == CaseStyle::Snake && i > 0) out += "_";
    bool capitalize = style == CaseStyle::Pascal ||
                      (style == CaseStyle::Camel && i > 0);
    out += capitalize ? CapitalizeWord(words[i]) : LowerWord(words[i]);
  }
  return out;
}

std::string ToSnakeCase(const std::string &input) {
  return JoinWords(SplitWords(Trim(input)), CaseStyle::Snake);
}

std::string ToCamelCase(const std::string &input) {
  return JoinWords(SplitWords(Trim(input)), CaseStyle::Camel);
}

std::string ToPascalCase(const std::string &input) {
  return JoinWords(SplitWords(Trim(input)), CaseStyle::Pascal);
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

bool FetchTarget(std::string &text, intptr_t &handle, intptr_t &selStart,
                 intptr_t &selEnd) {
  handle = FocusedHandle();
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

using Transform = std::string (*)(const std::string &);

void ApplyTransform(Transform fn) {
  std::string input;
  intptr_t handle = 0, selStart = -1, selEnd = -1;
  if (!FetchTarget(input, handle, selStart, selEnd)) return;
  std::string out = fn(input);
  if (out == input) return;
  if (selEnd > selStart) {
    SendTo(handle, kSciReplaceSel, 0, (intptr_t)out.c_str());
  } else {
    intptr_t caret = SendTo(handle, kSciGetCurrentPos, 0, 0);
    SendTo(handle, kSciSetText, 0, (intptr_t)out.c_str());
    if (caret < 0) caret = 0;
    if (caret > (intptr_t)out.size()) caret = (intptr_t)out.size();
    SendTo(handle, kSciGoToPos, (uintptr_t)caret, 0);
  }
}

void RemoveDuplicateLinesCmd(void *) {
  ApplyTransform(RemoveDuplicateLines);
}
void JoinLinesCmd(void *) { ApplyTransform(JoinLines); }
void WrapLinesCmd(void *) {
  ApplyTransform([](const std::string &s) { return WrapLines(s, 80); });
}
void SlugifyCmd(void *) { ApplyTransform(Slugify); }
void SnakeCaseCmd(void *) { ApplyTransform(ToSnakeCase); }
void CamelCaseCmd(void *) { ApplyTransform(ToCamelCase); }
void PascalCaseCmd(void *) { ApplyTransform(ToPascalCase); }

NppFuncItem g_funcs[] = {
    {"Remove Duplicate Lines", 0, nullptr, RemoveDuplicateLinesCmd},
    {"Join Lines", 0, nullptr, JoinLinesCmd},
    {"Wrap Lines (80)", 0, nullptr, WrapLinesCmd},
    {"Slugify", 0, nullptr, SlugifyCmd},
    {"snake_case", 0, nullptr, SnakeCaseCmd},
    {"camelCase", 0, nullptr, CamelCaseCmd},
    {"PascalCase", 0, nullptr, PascalCaseCmd},
    {"", 0, nullptr, nullptr},
};

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

namespace {
// malloc'd copies for the exported cores (caller frees with free()).
char *CopyOut(const std::string &s) {
  char *out = (char *)std::malloc(s.size() + 1);
  if (out) std::memcpy(out, s.c_str(), s.size() + 1);
  return out;
}
}  // namespace

// Exported transform cores for the host test (caller frees with free()).
extern "C" char *TextRemoveDuplicateLines(const char *text) {
  return CopyOut(RemoveDuplicateLines(text ? text : ""));
}
extern "C" char *TextJoinLines(const char *text) {
  return CopyOut(JoinLines(text ? text : ""));
}
extern "C" char *TextWrapLines(const char *text, long long width) {
  return CopyOut(WrapLines(text ? text : "",
                            width > 0 ? (size_t)width : 80));
}
extern "C" char *TextSlugify(const char *text) {
  return CopyOut(Slugify(text ? text : ""));
}
extern "C" char *TextToSnakeCase(const char *text) {
  return CopyOut(ToSnakeCase(text ? text : ""));
}
extern "C" char *TextToCamelCase(const char *text) {
  return CopyOut(ToCamelCase(text ? text : ""));
}
extern "C" char *TextToPascalCase(const char *text) {
  return CopyOut(ToPascalCase(text ? text : ""));
}
