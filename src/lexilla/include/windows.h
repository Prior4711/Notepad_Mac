// Minimal windows.h stub for the macOS build of LexUser.cxx.
// LexUser uses virtually no Win32 API; this only satisfies the include
// and provides the few typedefs Windows code commonly expects.
#pragma once
#include <cstdint>
#include <cstring>
#include <strings.h>

typedef unsigned long DWORD;
typedef unsigned long ULONG;
typedef unsigned int UINT;
typedef int BOOL;
typedef unsigned char BYTE;
typedef unsigned short WORD;
typedef unsigned short WCHAR_;
typedef void *HANDLE;
typedef void *HWND;
typedef void *HINSTANCE;
typedef const char *LPCTSTR;
typedef char *LPSTR;
typedef const char *LPCSTR;

#ifndef TRUE
#define TRUE 1
#endif
#ifndef FALSE
#define FALSE 0
#endif
#ifndef WINAPI
#define WINAPI
#endif
#ifndef CALLBACK
#define CALLBACK
#endif
#ifndef __stdcall
#define __stdcall
#endif

#define _stricmp strcasecmp
#define _strnicmp strncasecmp

#include <cstdio>
static inline char *_itoa(int value, char *str, int base) {
  if (base == 10) {
    std::snprintf(str, 16, "%d", value);
    return str;
  }
  // Generic fallback for other bases (not exercised by LexUser).
  char tmp[32];
  int i = 0;
  bool neg = value < 0;
  unsigned int v = neg ? static_cast<unsigned int>(-(value + 1)) + 1u
                       : static_cast<unsigned int>(value);
  if (v == 0) tmp[i++] = '0';
  while (v > 0) {
    unsigned int d = v % static_cast<unsigned int>(base);
    tmp[i++] = static_cast<char>(d < 10 ? '0' + d : 'a' + d - 10);
    v /= static_cast<unsigned int>(base);
  }
  int j = 0;
  if (neg) str[j++] = '-';
  while (i > 0) str[j++] = tmp[--i];
  str[j] = '\0';
  return str;
}
