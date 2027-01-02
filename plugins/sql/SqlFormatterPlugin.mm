// "SQL Formatter" plugin for the macOS port: formats SQL in the focused
// editor (selection if any, else whole document) with clause-per-line
// indentation and uppercased keywords, and can just uppercase keywords
// in place. Strings, quoted identifiers and comments are never touched.
//
// Menu commands (Plugins > SqlFormatter):
//   Format SQL        - clause-per-line layout, keywords uppercased
//   Uppercase Keywords - layout untouched, keywords uppercased
//
// The cores are exported as SqlFormatText(const char *) and
// SqlUppercaseKeywords(const char *), each returning a malloc'd string
// (caller frees), so the host test can drive them without a GUI.
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/SqlFormatter.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#include "../../app/NppPlugin.h"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_set>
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

enum class TokKind { Word, Number, String, Comment, Symbol, Whitespace };

struct Token {
  TokKind kind;
  std::string text;  // verbatim source text
};

bool IsWordStart(char c) { return std::isalpha((unsigned char)c) || c == '_'; }
bool IsWordChar(char c) {
  return std::isalnum((unsigned char)c) || c == '_' || c == '$';
}

std::string Upper(const std::string &s) {
  std::string out = s;
  for (char &c : out) c = (char)std::toupper((unsigned char)c);
  return out;
}

const std::unordered_set<std::string> &Keywords() {
  static const std::unordered_set<std::string> kws = {
      "SELECT", "FROM", "WHERE", "GROUP", "BY", "ORDER", "HAVING", "LIMIT",
      "OFFSET", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE",
      "CREATE", "TABLE", "ALTER", "ADD", "COLUMN", "DROP", "PRIMARY", "KEY",
      "FOREIGN", "REFERENCES", "UNIQUE", "CHECK", "CONSTRAINT", "INDEX",
      "VIEW", "JOIN", "LEFT", "RIGHT", "INNER", "OUTER", "FULL", "CROSS",
      "ON", "AND", "OR", "NOT", "IN", "IS", "NULL", "LIKE", "BETWEEN",
      "CASE", "WHEN", "THEN", "ELSE", "END", "UNION", "EXCEPT", "INTERSECT",
      "ALL", "DISTINCT", "AS", "ASC", "DESC", "EXISTS", "ANY", "SOME",
      "TRUE", "FALSE", "IF", "ELSEIF", "REPLACE", "TRUNCATE", "GRANT",
      "REVOKE", "BEGIN", "COMMIT", "ROLLBACK", "TRANSACTION", "DECLARE",
      "DEFAULT", "AUTO_INCREMENT", "SERIAL", "INT", "INTEGER", "BIGINT",
      "SMALLINT", "TINYINT", "VARCHAR", "CHAR", "TEXT", "DATE", "DATETIME",
      "TIMESTAMP", "TIME", "BOOLEAN", "FLOAT", "DOUBLE", "DECIMAL",
      "NUMERIC", "BLOB", "WITH", "RECURSIVE", "WINDOW", "OVER", "PARTITION",
      "RETURNING", "CONFLICT", "DO", "NOTHING", "UPSERT"};
  return kws;
}

bool IsKeyword(const std::string &word) {
  return Keywords().count(Upper(word)) > 0;
}

std::vector<Token> Tokenize(const std::string &sql) {
  std::vector<Token> toks;
  size_t i = 0, n = sql.size();
  auto push = [&](TokKind kind, size_t from, size_t to) {
    toks.push_back({kind, sql.substr(from, to - from)});
  };
  while (i < n) {
    char c = sql[i];
    size_t start = i;
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
      while (i < n && std::isspace((unsigned char)sql[i])) i++;
      push(TokKind::Whitespace, start, i);
      continue;
    }
    // Line comment: -- to end of line.
    if (c == '-' && i + 1 < n && sql[i + 1] == '-') {
      while (i < n && sql[i] != '\n') i++;
      push(TokKind::Comment, start, i);
      continue;
    }
    // Block comment.
    if (c == '/' && i + 1 < n && sql[i + 1] == '*') {
      size_t end = sql.find("*/", i + 2);
      i = end == std::string::npos ? n : end + 2;
      push(TokKind::Comment, start, i);
      continue;
    }
    // Single-quoted string ('' is an escaped quote). Also handle E'...'.
    if (c == '\'') {
      i++;
      while (i < n) {
        if (sql[i] == '\'') {
          if (i + 1 < n && sql[i + 1] == '\'') {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      push(TokKind::String, start, i);
      continue;
    }
    // Quoted identifiers: "..." or `...` (doubled quote escapes).
    if (c == '"' || c == '`') {
      char q = c;
      i++;
      while (i < n) {
        if (sql[i] == q) {
          if (i + 1 < n && sql[i + 1] == q) {
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      push(TokKind::String, start, i);
      continue;
    }
    // Bracket-quoted identifier: [...]
    if (c == '[') {
      size_t end = sql.find(']', i + 1);
      i = end == std::string::npos ? n : end + 1;
      push(TokKind::String, start, i);
      continue;
    }
    if (IsWordStart(c)) {
      while (i < n && IsWordChar(sql[i])) i++;
      push(TokKind::Word, start, i);
      continue;
    }
    if (std::isdigit((unsigned char)c) ||
        (c == '.' && i + 1 < n && std::isdigit((unsigned char)sql[i + 1]))) {
      while (i < n && (std::isdigit((unsigned char)sql[i]) || sql[i] == '.')) {
        // Stop before a second dot handled naturally by loop condition:
        // keep consuming digits and one dot sequence like 1.5.
        i++;
        if (i < n && sql[i] == '.' &&
            sql.find('.', i) != std::string::npos) {
          // Allow only a single dot in the number token.
          bool seenDot = sql.substr(start, i - start).find('.') !=
                         std::string::npos;
          if (seenDot) break;
        }
      }
      push(TokKind::Number, start, i);
      continue;
    }
    // Symbols / operators (multi-char first).
    static const char *kMulti[] = {">=", "<=", "<>", "!=", "||", "::", ":="};
    bool matched = false;
    for (const char *m : kMulti) {
      size_t len = std::strlen(m);
      if (sql.compare(i, len, m) == 0) {
        i += len;
        push(TokKind::Symbol, start, i);
        matched = true;
        break;
      }
    }
    if (matched) continue;
    i++;
    push(TokKind::Symbol, start, i);
  }
  return toks;
}

std::string UpperWord(const Token &t) {
  return t.kind == TokKind::Word && IsKeyword(t.text) ? Upper(t.text) : t.text;
}

// Uppercases keywords in place, preserving every other byte exactly.
std::string UppercaseKeywords(const std::string &sql) {
  std::string out;
  for (const Token &t : Tokenize(sql)) out += UpperWord(t);
  return out;
}

bool IsClauseStart(const std::string &up) {
  static const std::unordered_set<std::string> starts = {
      "SELECT", "FROM", "WHERE", "HAVING", "LIMIT", "OFFSET", "VALUES",
      "UNION", "EXCEPT", "INTERSECT"};
  return starts.count(up) > 0;
}

std::string FormatSql(const std::string &sql) {
  std::vector<Token> toks;
  for (const Token &t : Tokenize(sql))
    if (t.kind != TokKind::Whitespace) toks.push_back(t);
  if (toks.empty()) return "";

  auto wordUp = [&](size_t idx) -> std::string {
    if (idx >= toks.size() || toks[idx].kind != TokKind::Word) return "";
    return Upper(toks[idx].text);
  };
  auto isWord = [&](size_t idx, const char *word) {
    return wordUp(idx) == word;
  };

  std::string out;
  std::vector<bool> parenMultiline;  // per '('
  int caseDepth = 0;
  bool lineStart = true;   // next token begins a fresh line (indent pending)
  bool lastWasNewline = false;

  auto currentIndent = [&]() {
    int extra = 0;
    for (bool m : parenMultiline)
      if (m) extra++;
    return extra + caseDepth;
  };
  auto newline = [&](int extraIndent) {
    if (out.empty()) return;
    // Avoid blank lines / trailing spaces on the current line.
    while (!out.empty() && (out.back() == ' ' || out.back() == '\t'))
      out.pop_back();
    if (!out.empty() && out.back() != '\n') out += "\n";
    int levels = currentIndent() + extraIndent;
    out += std::string((size_t)levels * 2, ' ');
    lineStart = false;
  };
  auto appendToken = [&](const std::string &text) {
    out += text;
    lineStart = false;
  };
  (void)lastWasNewline;

  for (size_t i = 0; i < toks.size(); i++) {
    const Token &t = toks[i];
    std::string up = t.kind == TokKind::Word ? Upper(t.text) : "";

    // Comments: keep verbatim; a line comment ends the line.
    if (t.kind == TokKind::Comment) {
      if (!lineStart && !out.empty() && out.back() != ' ' && out.back() != '\n')
        out += " ";
      if (lineStart && !out.empty()) newline(0);
      appendToken(t.text);
      if (t.text.rfind("//", 0) != 0 && t.text.size() >= 2 &&
          t.text.compare(0, 2, "--") == 0) {
        newline(0);
        lineStart = true;
      }
      continue;
    }

    bool isJoinStart =
        up == "JOIN" ||
        ((up == "LEFT" || up == "RIGHT" || up == "FULL" || up == "INNER" ||
          up == "CROSS" || up == "OUTER") &&
         (isWord(i + 1, "JOIN") || isWord(i + 1, "OUTER") ||
          (isWord(i + 1, "OUTER") && isWord(i + 2, "JOIN"))));

    if (t.kind == TokKind::Word && !out.empty()) {
      if (IsClauseStart(up) || isJoinStart) {
        newline(0);
      } else if ((up == "GROUP" || up == "ORDER") && isWord(i + 1, "BY")) {
        newline(0);
      } else if (up == "AND" || up == "OR") {
        newline(1);
      } else if (up == "WHEN" || up == "ELSE") {
        newline(0);
      }
    }

    if (t.kind == TokKind::Word && up == "END" && caseDepth > 0) {
      caseDepth--;
      newline(0);
    }

    // Separator spacing before this token.
    if (!out.empty() && !lineStart && out.back() != ' ' && out.back() != '\n') {
      bool noSpace = false;
      if (t.kind == TokKind::Symbol) {
        const std::string &s = t.text;
        if (s == "," || s == ")" || s == ";" || s == "." || s == "::")
          noSpace = true;
        if (s == "(") {
          // Function call: no space after a plain (non-keyword) word.
          const Token *prev = i > 0 ? &toks[i - 1] : nullptr;
          if (prev && prev->kind == TokKind::Word && !IsKeyword(prev->text))
            noSpace = true;
          if (prev && prev->text == "(") noSpace = true;
        }
      }
      // No space after '.' / '::' (qualified names) or before a negative
      // number's digits.
      if (i > 0 && toks[i - 1].kind == TokKind::Symbol &&
          (toks[i - 1].text == "." || toks[i - 1].text == "::"))
        noSpace = true;
      if (t.kind == TokKind::Number && i > 0 &&
          toks[i - 1].kind == TokKind::Symbol && toks[i - 1].text == "-") {
        bool operandExpected =
            i < 2 || toks[i - 2].kind == TokKind::Symbol ||
            (toks[i - 2].kind == TokKind::Word && IsKeyword(toks[i - 2].text));
        if (operandExpected) noSpace = true;
      }
      if (!noSpace) out += " ";
    }
    if (lineStart && !out.empty() && out.back() == '\n') {
      int extra = (up == "AND" || up == "OR") ? 1 : 0;
      // The newline() calls above already emitted indentation for clause
      // starts; only add indent here if the line is still bare.
      if (out.back() == '\n')
        out += std::string((size_t)(currentIndent() + extra) * 2, ' ');
      lineStart = false;
    }

    appendToken(UpperWord(t));

    if (t.kind == TokKind::Word && up == "CASE") caseDepth++;

    if (t.kind == TokKind::Symbol && t.text == "(") {
      // Multiline when the next meaningful token opens a subquery, or
      // when this paren sits at clause level in front of SELECT.
      bool multi = isWord(i + 1, "SELECT") || isWord(i + 1, "WITH");
      parenMultiline.push_back(multi);
      if (multi) {
        newline(0);
        // newline() indents at the *outer* level; the SELECT token that
        // follows will be placed by the lineStart handling on the next
        // iteration after we mark lineStart.
        lineStart = true;
      }
    } else if (t.kind == TokKind::Symbol && t.text == ")") {
      bool wasMulti = false;
      if (!parenMultiline.empty()) {
        wasMulti = parenMultiline.back();
        parenMultiline.pop_back();
      }
      if (wasMulti) {
        // Re-emit: remove the ')' just appended and put it on its own line.
        out.pop_back();
        newline(0);
        out += ")";
        lineStart = false;
      }
    } else if (t.kind == TokKind::Symbol && t.text == ",") {
      bool inMulti = false;
      for (bool m : parenMultiline)
        if (m) inMulti = true;
      if (inMulti || caseDepth > 0) {
        newline(0);
      }
    } else if (t.kind == TokKind::Symbol && t.text == ";") {
      newline(0);
      lineStart = true;
    }
  }

  // Trim trailing whitespace, end with a single newline.
  while (!out.empty() && (out.back() == ' ' || out.back() == '\t' ||
                          out.back() == '\n'))
    out.pop_back();
  out += "\n";
  return out;
}

intptr_t Send(unsigned int msg, uintptr_t wParam, intptr_t lParam) {
  return g_data.sendMessage(g_data.scintillaMainHandle, msg, wParam, lParam);
}

bool FetchTarget(std::string &text, intptr_t &selStart, intptr_t &selEnd) {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return false;
  intptr_t len = Send(kSciGetLength, 0, 0);
  if (len <= 0) return false;
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = Send(kSciGetText, (uintptr_t)len + 1, (intptr_t)buffer.data());
  if (got < 0) got = 0;
  if (got > len) got = len;
  std::string doc = buffer.substr(0, (size_t)got);
  selStart = Send(kSciGetSelectionStart, 0, 0);
  selEnd = Send(kSciGetSelectionEnd, 0, 0);
  if (selEnd > selStart && selStart >= 0 && selEnd <= (intptr_t)doc.size()) {
    text = doc.substr((size_t)selStart, (size_t)(selEnd - selStart));
    return !text.empty();
  }
  selStart = selEnd = -1;
  text = doc;
  return !text.empty();
}

void ApplySql(bool formatOnly) {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return;
  std::string input;
  intptr_t selStart = -1, selEnd = -1;
  if (!FetchTarget(input, selStart, selEnd)) return;
  std::string out = formatOnly ? FormatSql(input) : UppercaseKeywords(input);
  if (out.empty() || out == input) return;
  if (selEnd > selStart) {
    Send(kSciReplaceSel, 0, (intptr_t)out.c_str());
  } else {
    intptr_t caret = Send(kSciGetCurrentPos, 0, 0);
    Send(kSciSetText, 0, (intptr_t)out.c_str());
    if (caret < 0) caret = 0;
    if (caret > (intptr_t)out.size()) caret = (intptr_t)out.size();
    Send(kSciGoToPos, (uintptr_t)caret, 0);
  }
}

void FormatSqlCmd(void *) { ApplySql(true); }
void UppercaseKeywordsCmd(void *) { ApplySql(false); }

NppFuncItem g_funcs[] = {
    {"Format SQL", 0, nullptr, FormatSqlCmd},
    {"Uppercase Keywords", 0, nullptr, UppercaseKeywordsCmd},
    {"", 0, nullptr, nullptr},
};

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

// Exported cores for the host test (caller frees with free()).
extern "C" char *SqlFormatText(const char *sql) {
  std::string out = FormatSql(sql ? sql : "");
  char *result = (char *)std::malloc(out.size() + 1);
  if (result) std::memcpy(result, out.c_str(), out.size() + 1);
  return result;
}

extern "C" char *SqlUppercaseKeywords(const char *sql) {
  std::string out = UppercaseKeywords(sql ? sql : "");
  char *result = (char *)std::malloc(out.size() + 1);
  if (result) std::memcpy(result, out.c_str(), out.size() + 1);
  return result;
}
