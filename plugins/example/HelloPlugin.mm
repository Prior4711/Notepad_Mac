// Example Notepad++ plugin for the macOS port.
//
// Build as a Mach-O bundle and drop the .dylib into the plugins folder
// (~/Library/Application Support/NppMac/plugins) or the app bundle's
// Contents/PlugIns directory. The build script also compiles this example
// into the app bundle so the plugin system can be tried out of the box.
//
// The "Hello" menu command asks the host for the current file name
// (NPPM_GETFILENAME), shows a greeting dialog with it, and also writes it
// to $TMPDIR/nppmac-hello-plugin.txt.
#include "../../app/NppPlugin.h"

#import <Cocoa/Cocoa.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

static NppData g_data = {};

static void HelloFunc(void *) {
  char buffer[1024] = {};
  // Address the main scintilla handle exactly as provided by setInfo.
  g_data.sendMessage(g_data.scintillaMainHandle, NPPM_GETFILENAME, 0,
                     reinterpret_cast<intptr_t>(buffer));
  const char *tmp = std::getenv("TMPDIR");
  std::string path = tmp ? tmp : "/tmp/";
  path += "nppmac-hello-plugin.txt";
  if (FILE *f = std::fopen(path.c_str(), "w")) {
    std::fprintf(f, "Hello from plugin, current file: %s\n", buffer);
    std::fclose(f);
  }
  NSString *name = [NSString stringWithUTF8String:buffer];
  NSAlert *alert = [[NSAlert alloc] init];
  alert.messageText = @"Hello from plugin!";
  alert.informativeText = name.length
      ? [NSString stringWithFormat:@"Current file: %@", name]
      : @"No file is open in the main editor.";
  [alert addButtonWithTitle:@"OK"];
  [alert runModal];
}

static NppFuncItem g_funcs[] = {
    {"Hello", 0, nullptr, HelloFunc},
    {"", 0, nullptr, nullptr},
};

extern "C" void setInfo(NppData data) { g_data = data; }

extern "C" NppFuncItem *getFuncs(void) { return g_funcs; }
