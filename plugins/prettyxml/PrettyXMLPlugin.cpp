// "Pretty XML" plugin for the macOS port: formats the current document's
// XML with consistent indentation (elements holding only text stay on one
// line), and can compact XML back onto one line. Uses only the plugin ABI
// in app/NppPlugin.h: the document is read and replaced through SCI_*
// messages sent to the main scintilla handle.
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/PrettyXML.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#include "../../app/NppPlugin.h"

#include <cctype>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace {

// SCI_* message ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetLength = 2006;
constexpr unsigned int kSciGetCurrentPos = 2008;
constexpr unsigned int kSciGoToPos = 2025;
constexpr unsigned int kSciSetText = 2181;
constexpr unsigned int kSciGetText = 2182;

NppData g_data = {};

bool IsSpace(char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; }

std::string Trim(const std::string &s) {
  size_t b = 0, e = s.size();
  while (b < e && IsSpace(s[b])) b++;
  while (e > b && IsSpace(s[e - 1])) e--;
  return s.substr(b, e - b);
}

// End index (one past the closing '>') of the markup starting at s[start],
// which must be '<'. Quote-aware so a '>' inside an attribute value does
// not end the tag; comments, CDATA sections, processing instructions and
// DOCTYPE declarations (including an internal subset in [...]) are treated
// as single tokens.
size_t MarkupEnd(const std::string &s, size_t start) {
  const size_t n = s.size();
  auto startsWith = [&](const char *prefix) {
    size_t len = std::strlen(prefix);
    return start + len <= n && s.compare(start, len, prefix) == 0;
  };
  if (startsWith("<!--")) {
    size_t e = s.find("-->", start + 4);
    return e == std::string::npos ? n : e + 3;
  }
  if (startsWith("<![CDATA[")) {
    size_t e = s.find("]]>", start + 9);
    return e == std::string::npos ? n : e + 3;
  }
  if (startsWith("<?")) {
    size_t e = s.find("?>", start + 2);
    return e == std::string::npos ? n : e + 2;
  }
  int bracketDepth = 0;
  char quote = 0;
  for (size_t i = start + 1; i < n; i++) {
    char c = s[i];
    if (quote) {
      if (c == quote) quote = 0;
      continue;
    }
    if (c == '"' || c == '\'') {
      quote = c;
    } else if (c == '[') {
      bracketDepth++;
    } else if (c == ']' && bracketDepth > 0) {
      bracketDepth--;
    } else if (c == '>' && bracketDepth == 0) {
      return i + 1;
    }
  }
  return n;
}

std::string TagName(const std::string &markup, size_t offset) {
  size_t i = offset;
  while (i < markup.size() && !IsSpace(markup[i]) && markup[i] != '>' && markup[i] != '/')
    i++;
  return markup.substr(offset, i - offset);
}

struct Node {
  enum Kind { Element, Text, Raw } kind = Element;
  std::string name;       // element tag name (Element only)
  std::string openTag;    // verbatim "<name ...>" text (Element only)
  std::string text;       // character data (Text only)
  std::string raw;        // comments, CDATA, PIs, DOCTYPE (Raw only)
  bool selfClosing = false;
  std::vector<Node> children;
};

Node ParseXml(const std::string &s) {
  Node root;
  std::vector<Node *> stack{&root};
  const size_t n = s.size();
  size_t i = 0;
  while (i < n) {
    if (s[i] == '<') {
      size_t e = MarkupEnd(s, i);
      if (e <= i) e = n;
      std::string tok = s.substr(i, e - i);
      i = e;
      if (tok.rfind("<?", 0) == 0 || tok.rfind("<!", 0) == 0) {
        Node node;
        node.kind = Node::Raw;
        node.raw = tok;
        stack.back()->children.push_back(std::move(node));
      } else if (tok.rfind("</", 0) == 0) {
        std::string name = TagName(tok, 2);
        int found = -1;
        for (int k = (int)stack.size() - 1; k >= 1; k--) {
          if (stack[(size_t)k]->name == name) {
            found = k;
            break;
          }
        }
        if (found >= 0) {
          stack.resize((size_t)found);
        } else {
          Node node;
          node.kind = Node::Raw;
          node.raw = tok;
          stack.back()->children.push_back(std::move(node));
        }
      } else {
        Node node;
        node.kind = Node::Element;
        node.name = TagName(tok, 1);
        node.openTag = tok;
        node.selfClosing = tok.size() >= 2 && tok[tok.size() - 2] == '/';
        stack.back()->children.push_back(std::move(node));
        if (!node.selfClosing)
          stack.push_back(&stack.back()->children.back());
      }
    } else {
      size_t e = s.find('<', i);
      if (e == std::string::npos) e = n;
      Node node;
      node.kind = Node::Text;
      node.text = s.substr(i, e - i);
      stack.back()->children.push_back(std::move(node));
      i = e;
    }
  }
  return root;
}

std::string Indent(int depth) { return std::string((size_t)depth * 2, ' '); }

void RenderPretty(const Node &node, int depth, std::string &out) {
  const std::string pad = Indent(depth);
  if (node.kind == Node::Raw) {
    out += pad + node.raw + "\n";
    return;
  }
  if (node.kind == Node::Text) {
    std::string t = Trim(node.text);
    if (!t.empty()) out += pad + t + "\n";
    return;
  }
  if (node.selfClosing) {
    out += pad + node.openTag + "\n";
    return;
  }
  std::vector<const Node *> sig;
  for (const Node &child : node.children) {
    if (child.kind == Node::Text && Trim(child.text).empty()) continue;
    sig.push_back(&child);
  }
  const std::string closeTag = "</" + node.name + ">";
  if (sig.empty()) {
    out += pad + node.openTag + closeTag + "\n";
    return;
  }
  if (sig.size() == 1 && sig[0]->kind == Node::Text) {
    std::string t = Trim(sig[0]->text);
    if (t.find('\n') == std::string::npos) {
      out += pad + node.openTag + t + closeTag + "\n";
      return;
    }
  }
  out += pad + node.openTag + "\n";
  for (const Node *child : sig) {
    if (child->kind == Node::Text) {
      const std::string t = Trim(child->text);
      size_t start = 0;
      while (start < t.size()) {
        size_t nl = t.find('\n', start);
        if (nl == std::string::npos) nl = t.size();
        std::string line = Trim(t.substr(start, nl - start));
        if (!line.empty()) out += Indent(depth + 1) + line + "\n";
        start = nl + 1;
      }
    } else {
      RenderPretty(*child, depth + 1, out);
    }
  }
  out += pad + closeTag + "\n";
}

void RenderCompact(const Node &node, std::string &out) {
  if (node.kind == Node::Raw) {
    out += node.raw;
    return;
  }
  if (node.kind == Node::Text) {
    out += Trim(node.text);
    return;
  }
  out += node.openTag;
  if (node.selfClosing) return;
  for (const Node &child : node.children) RenderCompact(child, out);
  out += "</" + node.name + ">";
}

std::string FormatXml(const std::string &input, bool pretty) {
  Node root = ParseXml(input);
  std::string out;
  for (const Node &child : root.children) {
    if (pretty) {
      RenderPretty(child, 0, out);
    } else {
      RenderCompact(child, out);
    }
  }
  return out;
}

intptr_t Send(unsigned int msg, uintptr_t wParam, intptr_t lParam) {
  return g_data.sendMessage(g_data.scintillaMainHandle, msg, wParam, lParam);
}

void ApplyFormat(bool pretty) {
  if (!g_data.sendMessage || !g_data.scintillaMainHandle) return;
  intptr_t len = Send(kSciGetLength, 0, 0);
  if (len <= 0) return;
  std::string buffer((size_t)len + 1, '\0');
  intptr_t got = Send(kSciGetText, (uintptr_t)len + 1, (intptr_t)buffer.data());
  if (got < 0) got = 0;
  if (got > len) got = len;
  std::string input = buffer.substr(0, (size_t)got);
  intptr_t caret = Send(kSciGetCurrentPos, 0, 0);
  std::string formatted = FormatXml(input, pretty);
  if (formatted.empty() || formatted == input) return;
  Send(kSciSetText, 0, (intptr_t)formatted.c_str());
  if (caret < 0) caret = 0;
  if (caret > (intptr_t)formatted.size()) caret = (intptr_t)formatted.size();
  Send(kSciGoToPos, (uintptr_t)caret, 0);
}

void PrettyXml(void *) { ApplyFormat(true); }
void CompactXml(void *) { ApplyFormat(false); }

NppFuncItem g_funcs[] = {
    {"Pretty XML", 0, nullptr, PrettyXml},
    {"Compact XML", 0, nullptr, CompactXml},
    {"", 0, nullptr, nullptr},
};

}  // namespace

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }
