// "Generators" plugin for the macOS port: generates UUIDs, passwords,
// lorem ipsum and random hex in a small window and inserts the result
// into the focused editor at the caret (replacing the selection).
//
// Menu commands (Plugins > Generators):
//   Toggle Generators - show/hide the generator window
//   Insert UUID       - insert a fresh UUID v4 right away, no window
//
// Randomness comes from arc4random_buf. The cores are exported for the
// host test (each returns a malloc'd string the caller frees with free()):
//   GenUuid()                          -> "xxxxxxxx-xxxx-4xxx-[89ab]xxx-..."
//   GenPassword(len, upper, digits, symbols)
//   GenLorem(words)                    -> exactly `words` words
//   GenHex(bytes)                      -> 2*bytes lowercase hex chars
//
// Build: compiled by scripts/build.sh into Contents/PlugIns/Generators.dylib
// (or build manually as a .dylib and drop it into the plugins folder).
#import <Cocoa/Cocoa.h>
#include "../../app/NppPlugin.h"

#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

@interface GeneratorsTarget : NSObject
- (void)generate:(id)sender;
- (void)insert:(id)sender;
- (void)typeChanged:(id)sender;
@end

namespace {

// SCI_* ids used here (values from Scintilla.h).
constexpr unsigned int kSciGetSelectionStart = 2143;
constexpr unsigned int kSciGetSelectionEnd = 2145;
constexpr unsigned int kSciReplaceSel = 2170;

NppData g_data = {};

unsigned char RandomByte() {
  unsigned char b = 0;
  arc4random_buf(&b, 1);
  return b;
}

std::string RandomString(const std::string &alphabet, size_t len) {
  std::string out;
  out.reserve(len);
  uint32_t bound = (uint32_t)alphabet.size();
  for (size_t i = 0; i < len; i++) out += alphabet[arc4random_uniform(bound)];
  return out;
}

std::string GenerateUuid() {
  unsigned char b[16];
  arc4random_buf(b, sizeof(b));
  b[6] = (b[6] & 0x0F) | 0x40;  // version 4
  b[8] = (b[8] & 0x3F) | 0x80;  // variant 10xx
  char buf[48];
  std::snprintf(buf, sizeof(buf),
                "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
                b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9],
                b[10], b[11], b[12], b[13], b[14], b[15]);
  return buf;
}

std::string GeneratePassword(size_t len, bool upper, bool digits, bool symbols) {
  if (len == 0) len = 16;
  std::string alphabet = "abcdefghijklmnopqrstuvwxyz";
  if (upper) alphabet += "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
  if (digits) alphabet += "0123456789";
  if (symbols) alphabet += "!@#$%^&*()-_=+[]{}<>?";
  return RandomString(alphabet, len);
}

const char *kLoremWords[] = {
    "lorem",   "ipsum",   "dolor",    "sit",     "amet",    "consectetur",
    "adipiscing", "elit", "sed",      "do",      "eiusmod", "tempor",
    "incididunt", "ut",   "labore",   "et",      "dolore",  "magna",
    "aliqua",  "enim",    "ad",       "minim",   "veniam",  "quis",
    "nostrud", "exercitation", "ullamco", "laboris", "nisi", "aliquip",
    "ex",      "ea",      "commodo",  "consequat", "duis",  "aute",
    "irure",   "in",      "reprehenderit", "voluptate", "velit", "esse",
    "cillum",  "eu",      "fugiat",   "nulla",   "pariatur", "excepteur",
    "sint",    "occaecat", "cupidatat", "non",    "proident", "sunt",
};
constexpr size_t kLoremWordCount = sizeof(kLoremWords) / sizeof(kLoremWords[0]);

std::string GenerateLorem(size_t words) {
  if (words == 0) words = 20;
  std::string out;
  for (size_t i = 0; i < words; i++) {
    if (i) out += " ";
    out += kLoremWords[arc4random_uniform((uint32_t)kLoremWordCount)];
  }
  return out;
}

std::string GenerateHex(size_t bytes) {
  if (bytes == 0) bytes = 16;
  std::string out;
  out.reserve(bytes * 2);
  static const char *kHex = "0123456789abcdef";
  for (size_t i = 0; i < bytes; i++) {
    unsigned char b = RandomByte();
    out += kHex[b >> 4];
    out += kHex[b & 0x0F];
  }
  return out;
}

intptr_t SendTo(intptr_t handle, unsigned int msg, uintptr_t w, intptr_t l) {
  return g_data.sendMessage((void *)handle, msg, w, l);
}

bool InsertText(const std::string &text) {
  if (!g_data.sendMessage || text.empty()) return false;
  intptr_t handle =
      g_data.sendMessage(g_data.nppHandle, NPPM_GETCURRENTSCINTILLA, 0, 0);
  if (!handle && g_data.scintillaMainHandle)
    handle = (intptr_t)g_data.scintillaMainHandle;
  if (!handle) return false;
  SendTo(handle, kSciReplaceSel, 0, (intptr_t)text.c_str());
  return true;
}

NSWindow *g_window = nil;
NSPopUpButton *g_typePopup = nil;
NSTextField *g_lengthField = nil;
NSButton *g_upperCheck = nil;
NSButton *g_digitsCheck = nil;
NSButton *g_symbolsCheck = nil;
NSTextView *g_resultView = nil;
GeneratorsTarget *g_target = nil;

enum GeneratorKind { kGenUuid = 0, kGenPassword = 1, kGenLorem = 2, kGenHex = 3 };

std::string GenerateForKind(GeneratorKind kind, long long length) {
  switch (kind) {
    case kGenUuid:
      return GenerateUuid();
    case kGenPassword:
      return GeneratePassword(length > 0 ? (size_t)length : 16,
                              g_upperCheck.state == NSControlStateValueOn,
                              g_digitsCheck.state == NSControlStateValueOn,
                              g_symbolsCheck.state == NSControlStateValueOn);
    case kGenLorem:
      return GenerateLorem(length > 0 ? (size_t)length : 20);
    case kGenHex:
      return GenerateHex(length > 0 ? (size_t)length : 16);
  }
  return "";
}

void ToggleGenerators(void *) {
  if (!g_data.sendMessage && !g_window) {
    // Still allow opening the window to build; generating needs the host.
  }
  if (g_window && g_window.visible) {
    [g_window close];
    return;
  }
  if (!g_window) {
    if (!g_target) g_target = [[GeneratorsTarget alloc] init];
    NSRect rect = NSMakeRect(0, 0, 540, 330);
    g_window = [[NSWindow alloc] initWithContentRect:rect
                                           styleMask:(NSWindowStyleMaskTitled |
                                                     NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskResizable |
                                                     NSWindowStyleMaskMiniaturizable)
                                             backing:NSBackingStoreBuffered
                                               defer:NO];
    g_window.releasedWhenClosed = NO;
    g_window.title = @"Generators";

    NSTextField *typeLabel =
        [NSTextField labelWithString:@"Type:"];
    typeLabel.frame = NSMakeRect(16, 288, 60, 20);
    [g_window.contentView addSubview:typeLabel];

    g_typePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(80, 284, 200, 28)];
    [g_typePopup addItemsWithTitles:@[ @"UUID", @"Password", @"Lorem Ipsum", @"Random Hex" ]];
    g_typePopup.target = g_target;
    g_typePopup.action = @selector(typeChanged:);
    [g_window.contentView addSubview:g_typePopup];

    NSTextField *lenLabel = [NSTextField labelWithString:@"Length/Words/Bytes:"];
    lenLabel.frame = NSMakeRect(296, 288, 140, 20);
    [g_window.contentView addSubview:lenLabel];
    g_lengthField = [[NSTextField alloc] initWithFrame:NSMakeRect(440, 284, 84, 28)];
    g_lengthField.stringValue = @"16";
    [g_window.contentView addSubview:g_lengthField];

    auto checkbox = [&](NSString *title, CGFloat y) {
      NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(16, y, 200, 22)];
      b.title = title;
      b.buttonType = NSButtonTypeSwitch;
      b.state = NSControlStateValueOn;
      [g_window.contentView addSubview:b];
      return b;
    };
    g_upperCheck = checkbox(@"Uppercase letters (A–Z)", 252);
    g_digitsCheck = checkbox(@"Digits (0–9)", 228);
    g_symbolsCheck = checkbox(@"Symbols (!@#$…)", 204);
    g_symbolsCheck.state = NSControlStateValueOff;

    NSScrollView *scroll = [[NSScrollView alloc]
        initWithFrame:NSMakeRect(16, 64, 508, 124)];
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    g_resultView = [[NSTextView alloc] initWithFrame:scroll.bounds];
    g_resultView.editable = YES;
    g_resultView.font = [NSFont monospacedSystemFontOfSize:12.5 weight:NSFontWeightRegular];
    scroll.documentView = g_resultView;
    [g_window.contentView addSubview:scroll];

    NSButton *gen = [[NSButton alloc] initWithFrame:NSMakeRect(16, 16, 120, 32)];
    gen.title = @"Generate";
    gen.bezelStyle = NSBezelStyleRounded;
    gen.target = g_target;
    gen.action = @selector(generate:);
    [g_window.contentView addSubview:gen];

    NSButton *ins = [[NSButton alloc] initWithFrame:NSMakeRect(404, 16, 120, 32)];
    ins.title = @"Insert";
    ins.bezelStyle = NSBezelStyleRounded;
    ins.keyEquivalent = @"\r";
    ins.target = g_target;
    ins.action = @selector(insert:);
    [g_window.contentView addSubview:ins];
    [g_window setDefaultButtonCell:ins.cell];

    [g_window center];
  }
  [g_window makeKeyAndOrderFront:nil];
  [g_window makeFirstResponder:g_typePopup];
}

void InsertUuidCmd(void *) {
  if (!g_data.sendMessage) return;
  InsertText(GenerateUuid());
}

NppFuncItem g_funcs[] = {
    {"Toggle Generators", 0, nullptr, ToggleGenerators},
    {"Insert UUID", 0, nullptr, InsertUuidCmd},
    {"", 0, nullptr, nullptr},
};

}  // namespace

@implementation GeneratorsTarget

- (void)typeChanged:(id)sender {
  GeneratorKind kind = (GeneratorKind)g_typePopup.indexOfSelectedItem;
  BOOL password = kind == kGenPassword;
  g_upperCheck.enabled = password;
  g_digitsCheck.enabled = password;
  g_symbolsCheck.enabled = password;
  g_lengthField.enabled = kind != kGenUuid;
  if (kind == kGenLorem)
    g_lengthField.stringValue = @"20";
  else if (kind != kGenUuid && g_lengthField.intValue == 20)
    g_lengthField.stringValue = @"16";
}

- (void)generate:(id)sender {
  GeneratorKind kind = (GeneratorKind)g_typePopup.indexOfSelectedItem;
  std::string text = GenerateForKind(kind, (long long)g_lengthField.doubleValue);
  g_resultView.string = [NSString stringWithUTF8String:text.c_str()] ?: @"";
}

- (void)insert:(id)sender {
  std::string text = g_resultView.string.UTF8String ?: "";
  if (text.empty()) {
    [self generate:sender];
    text = g_resultView.string.UTF8String ?: "";
  }
  InsertText(text);
}

@end

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }

namespace {
char *CopyOut(const std::string &s) {
  char *out = (char *)std::malloc(s.size() + 1);
  if (out) std::memcpy(out, s.c_str(), s.size() + 1);
  return out;
}
}  // namespace

// Exported generator cores for the host test (caller frees with free()).
extern "C" char *GenUuid(void) { return CopyOut(GenerateUuid()); }
extern "C" char *GenPassword(long long len, int upper, int digits, int symbols) {
  return CopyOut(GeneratePassword(len > 0 ? (size_t)len : 16, upper != 0,
                                  digits != 0, symbols != 0));
}
extern "C" char *GenLorem(long long words) {
  return CopyOut(GenerateLorem(words > 0 ? (size_t)words : 20));
}
extern "C" char *GenHex(long long bytes) {
  return CopyOut(GenerateHex(bytes > 0 ? (size_t)bytes : 16));
}
