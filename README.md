# Notepad++ 0.5.0 (Phase 5)

![Version](https://img.shields.io/badge/version-0.5.0-blue)
![Platform](https://img.shields.io/badge/platform-macOS%2012%2B-lightgrey)
![License](https://img.shields.io/badge/license-MIT-green)
[![CI](https://github.com/Prior4711/Notepad_Mac/actions/workflows/ci.yml/badge.svg)](https://github.com/Prior4711/Notepad_Mac/actions/workflows/ci.yml)

**Repository:** <https://github.com/Prior4711/Notepad_Mac>

> **Documentation:** [User Manual](docs/en/USER_MANUAL.md) ·
> [Developer Guide](docs/en/DEVELOPER_GUIDE.md) ·
> [Tests](docs/en/TESTS.md) · [Shortcuts](docs/en/SHORTCUTS.md) ·
> [Changelog](docs/en/CHANGELOG.md) ·
> [Deutsch](README.de.md)

Native macOS clone of Notepad++'s core features based on Scintilla 5.7.0 and
Lexilla 5.6.0, without a plugin system. A single Objective-C++ source file
(`app/main.mm`), built with `clang++`/`make` via `scripts/build.sh` (Xcode is only used
for its command-line developer tools).

## Requirements

- macOS 12 or newer (Apple Silicon or Intel)
- Xcode Command Line Tools (`clang++`, `make`, `libtool`)
- Optional features: `git`, `curl`, OpenSSH (`sftp`), `lldb-dap` (Xcode),
  `python3` + `debugpy`, `rustc`/`cargo`

## Repository Structure

```
app/                  Objective-C++ source (main.mm) and Info.plist
src/                  bundled third-party components (Scintilla, Lexilla, uchardet, Boost.Regex)
stub/                 windows.h stub for Lexilla
testdata/             test fixtures
scripts/build.sh      builds build/Notepad++.app
scripts/package.sh    creates ZIP, DMG and SHA256SUMS in dist/
scripts/test.sh       headless test suite
docs/de/              German documentation
docs/en/              English documentation
.github/              CI/release workflows and issue templates
build/, dist/         generated artifacts (git-ignored)
```

## Build and Run

```sh
./scripts/build.sh
"./build/Notepad++.app/Contents/MacOS/Notepad++" [file] [file2]
```

- No file: last session or an empty editor (single pane).
- One file: one editor pane using the full width.
- Two files: first left, second right, comparison starts automatically.
- Bundled third-party sources under `src/` are not modified (see `THIRD_PARTY_NOTICES.md`).

### Creating a Release Package

```sh
./scripts/package.sh
```

Creates `dist/Notepad++-0.5.0.zip`, `Notepad++-0.5.0.dmg`, and
`SHA256SUMS.txt`. Without further settings the app is ad-hoc signed (local use).
For real distribution:

```sh
CODESIGN_IDENTITY="Developer ID Application: …" ./scripts/package.sh
CODESIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="my-profile" ./scripts/package.sh
```

`NOTARY_PROFILE` comes from `xcrun notarytool store-credentials`; the script
submits, waits, staples the ticket, and validates it.

### Checking for Updates

**Help → Check for Updates…** reads a JSON manifest from `update.feedURL`
(preference) or `NPPMacUpdateFeedURL` (Info.plist):
`{"version":"0.5.0","url":"https://…/Notepad++-0.5.0.zip","sha256":"<64 hex chars>","notes":"…"}`.
Feed and package URLs must use `https://`; the downloaded package is verified
against `sha256` before it is shown and discarded on mismatch. If the version
is newer, the package is downloaded to `~/Downloads` and revealed in Finder.

## Features (Selection)

- **Editor:** tabs with drag reorder, split (2 panes, vertical or horizontal via
  View → Horizontal Split), column mode, multi-cursor, line operations, case
  conversion, comment toggle, folding, bookmarks, auto-indent, bracket/tag
  auto-close, overtype, read-only, zoom.
- **Search:** find bar with history, regex (Boost), whole word, in selection,
  extended mode (`\n`, `\r`, `\t`, `\0`, `\xHH`, `\uHHHH` in find and replace),
  find/replace in files with exclude filters, result list, marks.
- **Encodings:** 17 encodings, BOM/UTF-16/uchardet, reload with encoding, EOL
  conversion, status bar.
- **Compare:** line and character diff, added/removed/changed/moved, ignore
  options, Diff Overview, sync scroll, live updates while typing, preserved
  across tab switches/closing/Swap Views.
- **Languages:** 72 language profiles with real Lexilla lexers (including C/C++,
  C#, Java, JavaScript, TypeScript, Go, Rust, Python, Kotlin, Swift, Dart, Zig,
  Nim, Julia, Erlang, Haskell, OCaml, F#, Ada, COBOL, VHDL, Verilog, MATLAB,
  SQL/MySQL, HTML/XML/CSS, JSON, YAML, TOML, Markdown, LaTeX, Shell, PowerShell,
  Ruby, Perl, PHP, Lua, R, Fortran, Pascal, Tcl, Lisp, D, Stata, Nix, Inno Setup,
  NSIS, BibTeX, AsciiDoc, Troff, etc.) with keyword sets and theme colors for the
  new lexers.
- **UDL:** four keyword groups, two string delimiters, two line comment tokens,
  block comments, operators, ignore case, theme colors, **folding** (by
  indentation and for block comments), and **XML import/export** in the UDL
  dialog.
- **Workspace & windows:** Folder as Workspace with **multiple root folders**
  (sidebar “Add Folder…”, “Remove Root”; Go to File/Definition search all
  roots), **move tabs to another or a new window** (including unsaved buffers)
  via distributed notifications.
- **Settings:** JSON backup import/export (editor, themes, language, workspace,
  FTP, debug, shortcuts, macros, UDL, find history; excluding session and window
  positions) from the Settings menu.
- **App icon:** `assets/icons/notepad.png` is converted to `AppIcon.icns` during
  the build, stored in `Contents/Resources` and used as the application/Dock
  icon (`CFBundleIconFile`).
- **Appearance:** 12 built-in themes (Light, GitHub Light, Solarized Light,
  Gruvbox Light, Dark, Solarized Dark, Monokai, Dracula, Nord, One Dark,
  Gruvbox Dark, Tokyo Night) + custom `.theme` files, font
  and font size (9–32 pt, default 15) for all syntax styles, caret line, UI in
  German/English.
- **Printing:** printing with syntax colors and line numbers plus print preview
  (File → Print Preview…) with real page breaks (paper size, margins, page
  numbers, multi-page view).
- **Sessions:** automatic session, named sessions, crash recovery, external
  changes, auto-save, `.bak`, trim trailing.
- **Tools menu:** MD5/SHA-1/SHA-256/SHA-512 (selection, document, file), URL
  and Base64 encode/decode, ASCII ↔ HEX, IPv4 (integer/hex), IPv6
  (expanded/compressed) and HEX ↔ RGB.
- **Plugins:** native plugin system with a Notepad++-compatible API
  (`setInfo`/`getFuncs`/`beNotified`, `sendMessage` for SCI_*/NPPM_*;
  drop `.dylib` bundles into the plugins folder; each plugin's functions
  appear grouped under **Plugins → <plugin>** — e.g. the bundled Compare
  toggles **Ignore Case**/**Ignore Whitespace**/**Ignore Empty Lines** under
  **Plugins → Compare**; bundled plugins: Compare, PrettyXML, JSONTools, MarkdownPreview, CsvViewer, SqlFormatter, HexViewer, ColorPicker, TextTools, TodoScanner, HtmlPreview, Generators, RegexTester, ImagePreview, Outline).
  Windows DLL plugins must be rebuilt for macOS.
- **Tools:** debugger (DAP: `lldb-dap`, `debugpy`), task runner (`tasks.json`),
  syntax checks with squiggles, spell check, macros, function list, projects,
  folder as workspace, document map, clipboard history, character panel.
- **Integrations under “Tools”:**
  - **Git (above FTP):** Show Git Panel (⌥⌘G) with status/branch, Refresh,
    Stage/Unstage Active File, Stage/Unstage All, Commit…, Clone Repository….
    The current branch appears in the window title.
  - **FTP/FTPS:** settings, upload/download of the current file, connection test
    via `/usr/bin/curl`. Passwords live in
    `~/Library/Application Support/NppMac/ftp-credentials.json` (permissions 0600).
    SFTP uses OpenSSH (`/usr/bin/sftp`) and works independently of the curl
    build; an SSH key file and strict host-key checking can be configured
    optionally (`ftp.strictHostKeyChecking`, default `accept-new`).
- **Multi-window:** File → New Window (⌥⌘N) or Open in New Window… (⇧⌥⌘O)
  starts an independent instance; additional windows never overwrite the
  primary's session or recovery snapshot.

## Shortcuts (Selection)

| Shortcut | Action |
|---|---|
| ⌘N / ⌥⌘N | New file / New window |
| ⌘O / ⇧⌥⌘O | Open… / Open in new window |
| ⌘S / ⇧⌘S | Save / Save As |
| ⌘F / ⌘G / ⇧⌘G | Find / find next / find previous |
| ⌘P / ⇧⌘O | Go to file / symbol |
| ⌘R / ⇧⌘R / ⌥⌘R | Run file / task / last task |
| ⌥⌘↑ / ⌥⌘↓ | Add cursor above / below |
| ⇧⌘D / ⌥⌘A | Next occurrence / select all occurrences |
| ⌃⇥ / ⌃⇧⇥ | Next / previous tab |
| ⇧⌘T | Reopen closed tab |
| F4 / F5 / F9 / F10 / F11 | Debugger: start / continue / breakpoint / step over / step into |

All other shortcuts: Settings → Shortcut Mapper.

## Data Directory

`~/Library/Application Support/NppMac/`

- `tasks.json` – global tasks, `themes/` – custom themes, `sessions/` – named
  sessions, `recovery/` – crash snapshot, `ftp-credentials.json` – FTP passwords.

## Tests

Run the whole suite:

```sh
./scripts/test.sh
RUN_GUI_TESTS=1 ./scripts/test.sh   # includes GUI smoke test
```

Or individual headless switches, e.g.:

```sh
B="./build/Notepad++.app/Contents/MacOS/Notepad++"
$B --selftest testdata/sample.cpp /tmp/out.cpp
$B --twopanetest
$B --livecomparetest
$B --fonttest
$B --multiwindowtest
$B --gittest
$B --ftptest
$B --phase2btest
$B --paritytest
$B --menutest
$B --localetest
$B --updatetest
$B --guitest "$(pwd)/testdata/sample.cpp" "$(pwd)/testdata/hello.py"
```

All test switches are listed at the end of `app/main.mm` in `main()` and in
[docs/en/TESTS.md](docs/en/TESTS.md). `scripts/test.sh` currently runs 75
headless tests (including Git, FTP, SFTP and debugger tests; the GUI smoke test
runs only with `RUN_GUI_TESTS=1`).

## Security and Robustness

- **Update check:** HTTPS only for feed and package, mandatory `sha256` in the
  manifest; the package is verified before it is shown and deleted on mismatch.
- **XML:** UDL import and XML syntax checking never resolve external
  entities/DTDs; `DOCTYPE`/`ENTITY` is rejected during UDL import.
- **Shell:** Run dialog variables are shell-escaped according to quoting context;
  auto tasks (C/C++/Rust/Java) pass paths as positional parameters instead of
  interpolating them into the shell command. Task and FTP/SFTP invocations do
  not use an interactive shell.
- **Tab transfer:** window registry and transfer payloads are authenticated by a
  per-instance token; only private `0600` files inside the transfer directory
  with a valid JSON schema are accepted.
- **File permissions:** FTP credentials, transfer payloads, window registry and
  recovery snapshots are written directly with `0600`; their directories are
  created with `0700`.
- **Input validation:** recovery manifest (`buffer`, `side`, `encoding`), session
  data from `NSUserDefaults` and DAP responses are type-checked before use.
- **SFTP:** optional strict host-key checking (`ftp.strictHostKeyChecking`);
  default is `accept-new` (TOFU).

## Known Limitations

- No plugin system (by design).
- 72 lexers instead of Notepad++'s ~80+; keyword sets cover the main languages,
  not every language variant completely.
- Two editor panes only.
- Debugger lacks Go/dlv, exception breakpoints, threads/registers.
- Update check downloads the package only (no automatic self-replacement);
  notarization requires your own Developer ID credentials.
- The automated GUI smoke test covers window, compare, split, and print preview;
  other dialogs/mouse gestures remain manually verified.
