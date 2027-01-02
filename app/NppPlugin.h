// Notepad++ plugin ABI for the macOS port (native Mach-O bundles).
//
// Windows Notepad++ plugins are PE DLLs and cannot run on macOS. Plugins for
// this app are rebuilt as .dylib bundles against this header; the entry
// points and data shapes mirror the original Notepad++ plugin interface:
//
//   extern "C" void setInfo(NppData data);          // called once at load
//   extern "C" NppFuncItem *getFuncs(void);         // NULL-_pFunc terminated
//   extern "C" void beNotified(NppNotification *);  // optional, editor events
//
// All host interaction goes through data.sendMessage: SCI_* messages are
// forwarded to the addressed Scintilla view, NPPM_* messages are answered by
// the host. Handles are opaque: pass back exactly what setInfo provided
// (or NULL / the nppHandle to address the focused editor).
#pragma once

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef intptr_t NppPos;

// Notification header, layout-compatible with Scintilla's Sci_NotifyHeader.
typedef struct {
  void *hwndFrom;
  uintptr_t idFrom;
  unsigned int code;
} NppNotifyHeader;

// Subset of Scintilla's SCNotification with identical field order/offsets
// for the fields listed here (the host forwards its SCNotification as-is).
typedef struct {
  NppNotifyHeader nmhdr;
  NppPos position;
  int ch;
  int modifiers;
  int modificationType;
  const char *text;
  NppPos length;
  NppPos linesAdded;
  int message;
  uintptr_t wParam;
  intptr_t lParam;
  NppPos line;
  int foldLevelNow;
  int foldLevelPrev;
  int margin;
  int listType;
  int x;
  int y;
  int token;
} NppNotification;

// Common SCN codes (values identical to Scintilla.h).
#define NPP_SCN_CHARADDED 2001
#define NPP_SCN_SAVEPOINTREACHED 2002
#define NPP_SCN_SAVEPOINTLEFT 2003
#define NPP_SCN_UPDATEUI 2007
#define NPP_SCN_MODIFIED 2008
#define NPP_SCN_MACRORECORD 2009
#define NPP_SCN_MARGINCLICK 2010
#define NPP_SCN_URIDROPPED 2015

// Synthetic host notifications delivered to beNotified (nmhdr.code).
// For both, text is the file path (UTF-8) and nmhdr.hwndFrom is the editor
// view involved; they fire only for file-backed editors (never for untitled
// buffers). FILECLOSED is delivered after the editor has been removed from
// its pane (or, for the last left-pane tab, after it was reset to an
// untitled placeholder), so NPPM_GETOPENFILENAMES no longer lists the path.
#define NPPN_FILEOPENED 1
#define NPPN_FILECLOSED 2

// Host messages answered by the host itself (not forwarded to Scintilla).
#define NPPM_BASE 0x10000
#define NPPM_GETCURRENTSCINTILLA (NPPM_BASE + 1)  // lParam: int* receives 0 (main) or 1 (second); returns that scintilla handle
#define NPPM_GETNBOPENFILES (NPPM_BASE + 2)       // returns the total number of open editors
#define NPPM_GETFILENAME (NPPM_BASE + 3)          // wParam: 0 = focused editor, else combined index; lParam: char buffer; returns byte length needed (excluding NUL)
#define NPPM_GETOPENFILENAMES (NPPM_BASE + 4)     // wParam: max entries; lParam: char** array receiving strdup'd paths (plugin frees with free()); returns count filled
#define NPPM_GETEDITORTEXT (NPPM_BASE + 5)        // wParam: combined editor index (left tabs, then right tabs); lParam: char buffer or NULL to query length; returns byte length needed (excluding NUL)
#define NPPM_GETEDITORNAME (NPPM_BASE + 6)        // wParam: combined editor index; lParam: char buffer or NULL to query length; returns byte length needed (excluding NUL); empty when untitled
#define NPPM_GETCURRENTFILE (NPPM_BASE + 7)       // direct shortcut for the focused editor's path (no index juggling like NPPM_GETFILENAME wParam 0): wParam ignored; lParam: char buffer or NULL to query length; returns byte length needed (excluding NUL); empty when untitled or no editor
#define NPPM_GOTOEDITOR (NPPM_BASE + 8)           // wParam: combined editor index (left tabs, then right tabs); lParam: 1-based target line (0 = stay); activates that tab and moves the caret there; returns 1 on success, 0 when the index is out of range
#define NPPM_GETCURRENTEDITORINDEX (NPPM_BASE + 9) // returns the combined index of the focused editor (left tabs, then right tabs, as in NPPM_GETEDITORTEXT), or -1 when there is none; pair with NPPM_GOTOEDITOR to jump within the current file

typedef intptr_t (*NppSendMessageProc)(void *handle, unsigned int message,
                                       uintptr_t wParam, intptr_t lParam);

typedef struct {
  void *nppHandle;
  void *scintillaMainHandle;
  void *scintillaSecondHandle;
  NppSendMessageProc sendMessage;
} NppData;

typedef struct {
  char _funcName[64];
  int _cmdID;
  void *_initialKeyCombination;
  void (*_pFunc)(void *);
} NppFuncItem;

#ifdef __cplusplus
}
#endif
