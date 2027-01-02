# Tests and Checks

All tests are headless command-line switches in the same binary. They do not
open visible windows (exception: `--multiwindowtest` starts a short-lived child
process that exits immediately) and print a result line with `ok=1` or `ok=0`.
Exit code 0 means passed.

```sh
B="./build/Notepad++.app/Contents/MacOS/Notepad++"
$B --twopanetest
$B --paritytest
```

Tests with arguments use files from `testdata/`:

```sh
TD=$(pwd)/testdata
$B --selftest "$TD/sample.cpp" /tmp/out.cpp
$B --comparetest "$TD/compare-a.txt" "$TD/compare-b.txt"
$B --autotest "$TD/sample.cpp"
$B --themetest "$TD/sample.cpp"
$B --fiftest "$TD" /tmp/fif-scratch
$B --maptest "$TD/sample.cpp"
$B --foldertest "$TD"
$B --functiontest "$TD/sample.cpp"
$B --macrotest "$TD/sample.cpp" /tmp/macro-out.txt
$B --findtest "$TD/sample.cpp" /tmp/find-out.cpp hello world
$B --regextest "$TD/sample.cpp" /tmp/regex-out.cpp 'pat' 'rep'
$B --encodingtest "$TD/enc-cp1252.txt" /tmp/enc-out.txt
$B --dapclienttest "$(pwd)/build/daptest/main" "$(pwd)/build/daptest/main.c"
```

## Core and Editor Tests (no arguments)

| Switch | Verifies |
|---|---|
| `--selftest <in> <out>` | Scintilla/Lexilla loading, round-trip, saving |
| `--filetest` | Save/modified state, date/time, status bar |
| `--editopstest` | Sorting, duplicates, join, case, trim, tabs |
| `--linoptest` | Line operations |
| `--commenttest` | Comment toggle |
| `--indenttest` | Indentation/dedent |
| `--autoclosetest` | Bracket/quote auto-close |
| `--tagclosetest` | HTML/XML tag auto-close |
| `--bracetest` | Bracket highlight, matching brace jump |
| `--foldtest`, `--foldalltest` | Folding |
| `--bookmarktest` | Bookmarks and bookmark operations |
| `--tabtest` | Tabs, close, reopen |
| `--reopentest` | Recently closed tabs |
| `--cursortest` | Multi-cursor |
| `--occurtest` | Next occurrence / all occurrences |
| `--wordcomptest` | Word completion |
| `--smarttest` | Smart highlighting |
| `--cliptest` | Clipboard history |
| `--comforttest` | Comfort features (auto-indent/close) |
| `--autosavetest` | Auto-save |
| `--baktest` | `.bak` on save |
| `--trimtest` | Trim trailing on save |
| `--externaltest` | External file changes |
| `--encodingtest <in> <out>` | Encoding detection and conversion incl. fallback for unmapped uchardet charsets (e.g. windows-1251) |
| `--reopenenctest` | Reload with encoding |

## Search and Replace

| Switch | Verifies |
|---|---|
| `--findtest <in> <out> <search> <replace>` | Find/replace |
| `--regextest <in> <out> <pat> <rep>` | Boost regex |
| `--findalltest` | Find All / marks |
| `--multifindtest` | Multi-document search |
| `--fiftest <root> <scratch>` | Find/replace in files |
| `--fifexcludetest` | Exclude filters |
| `--fifextendedtest` | Extended search/replace in files (multi-line, whole word, ignore case) |
| `--inseltest` | In Selection |
| `--marktest` | Mark/clear matches |
| `--problemtest` | Syntax diagnostics/squiggles/problem list |

## Compare, Appearance, Printing

| Switch | Verifies |
|---|---|
| `--comparetest <A> <B>` | Diff engine and markers |
| `--diffoverviewtest` | Diff overview geometry/colors/hit-testing |
| `--livecomparetest` | Live update while typing, timer, clear |
| `--twopanetest` | Single-pane default, opened files become tabs in the requested pane (no auto-split, no auto-compare), same file additionally on the right on explicit request (no duplicate in the same pane), collapse, sessions |
| `--swapviewstest` | Swap views, single-pane no-op |
| `--phase2btest` | Compare validation (internal, migrated to plugin), Git branch cache, untracked diff |
| `--paritytest` | Lexer expansion, UDL expansion, horizontal split, print preview, tab reorder, extended search |
| `--themetest <in>` | 12 built-in themes (palettes, dark/light flags, application), caret line color, lexer colors, custom `.theme` files |
| `--lexercolortest` | Lexer color mapping |
| `--fonttest` | Font size for all styles, slider, menu, clamping |
| `--printtest` | Print attributed string (colors, numbers, paper ink) |
| `--printpreviewtest` | Print preview with real page breaks (multi-page, page numbers, frames, no text loss, single page) |

## Sessions, Windows, Integrations

| Switch | Verifies |
|---|---|
| `--sessiontest` | Save/restore session incl. type filtering of corrupt paths/encodings |
| `--closesidestest` | Close tabs left/right, per-editor bookkeeping cleanup (`forgetEditorBookkeeping`) |
| `--namedsessiontest` | Named sessions |
| `--recoverytest` | Crash recovery snapshot incl. file permissions (`0700`/`0600`) and `buffer`/`side`/`encoding` validation (type, path traversal) |
| `--multiwindowtest` | New-window arguments, secondary instance does not write session, real `open -n` launch |
| `--gittest` | Git repo, status, Stage/Unstage Active File & All, Git panel, commit, failure case |
| `--ftptest` | FTP URL/config/escaping, credentials 0600, curl arguments |
| `--sftptest` | Real SFTP implementation: batch scripts/arguments incl. CR/LF protection, pipe deadlock regression (large stdin/stdout) + end-to-end against local sshd (key auth, upload, download, connection test) |
| `--recenttest` | Recent files |
| `--workspacetest` | Multi-root workspace: roots, duplicates, `workspace.paths` persistence, removal |
| `--transfertest` | Tab transfer: window registry incl. token, payload (0600, unsaved buffer), delivery to another window, source tab removal; rejects outside paths, wrong tokens and wrong file permissions |

## Tools, Languages, UI

| Switch | Verifies |
|---|---|
| `--udltest` | UDL lexer (classic; extensions covered in `--paritytest`) |
| `--udlfoldxmltest` | UDL folding (indentation, block comments, toggles), XML import/export round-trip, XXE/DOCTYPE rejection |
| `--launchjsontest` | launch.json (JSONC), variable expansion (`${workspaceFolder}`, `${file}`, …), error cases, workspace lookup |
| `--recordertest` | notification delegate (MacroRecorder) stays alive through the editor's associated object (crash-on-focus fix) |
| `--autotest <sample.cpp>` | Auto-completion, calltips, keywords |
| `--functiontest <in>` | Function list |
| `--maptest <in>` | Document map |
| `--foldertest <dir>` | Folder as workspace |
| `--projecttest` | Project panels |
| `--summarytest` | Summary |
| `--spelltest` | Spell check |
| `--macrotest <in> <out>` | Record/play macro |
| `--macromenutest` | Saved macros in menu |
| `--plugintest` | Plugin system end-to-end: compiles a throwaway `.dylib`, loads it via the plugin host, checks the grouped **Plugins → TestPlugin → Hello** submenu, invokes its menu function (host `NPPM_GETFILENAME`/`NPPM_GETCURRENTFILE` round-trips) and checks `beNotified` forwarding incl. `NPPN_FILECLOSED` on tab close |
| `--prettyxmltest` | Bundled Pretty XML plugin: loads `PrettyXML.dylib` from the app bundle, runs Pretty XML and Compact XML on messy XML and compares the exact output |
| `--jsontooltest` | Bundled JSON Tools plugin: loads `JSONTools.dylib`, checks exact Format/Minify/Sort-Keys output and that Validate leaves valid and invalid JSON untouched |
| `--markdownpreviewtest` | Bundled Markdown Preview plugin: loads `MarkdownPreview.dylib`, checks the exported `MdPreviewHtml` conversion (headings, emphasis, lists, table, fenced code, blockquote, hr; HTML escaped) and opens/closes the preview window headlessly |
| `--csvviewertest` | Bundled CSV Viewer plugin: loads `CsvViewer.dylib`, checks the exported `CsvPreviewText` parser (semicolon detection, quoted fields/doubled quotes, comma) and exact Align Columns output, and toggles the grid window headlessly |
| `--sqlformatertest` | Bundled SQL Formatter plugin: loads `SqlFormatter.dylib`, checks exact Format SQL output (clauses, AND continuation, qualified names, string literal) and Uppercase Keywords preserving strings/comments, via the editor and the exported cores |
| `--hexviewertest` | Bundled Hex Viewer plugin: loads `HexViewer.dylib`, checks the exported helpers (`HexParseByte` valid/invalid, `HexDumpRow` offset/hex/ASCII layout, `HexApplyEdit` bounds) and toggles the editor window headlessly |
| `--colorpickertest` | Bundled Color Picker plugin: loads `ColorPicker.dylib`, checks the exported scanner (`ColorParseToken` #RGBA/invalid, `ColorScanText` line:col/offset/token/normalized hex for hex, rgb() and hsl()) and toggles the preview window headlessly |
| `--texttoolstest` | Bundled Text Tools plugin: loads `TextTools.dylib`, checks the exported transforms (duplicate removal, join, wrap at width, slugify with transliteration, snake/camel/PascalCase word-splitting incl. acronym boundaries) exactly, and drives Remove Duplicate Lines/Slugify through the editor |
| `--todoscannertest` | Bundled TODO Scanner plugin: loads `TodoScanner.dylib`, checks the exported `TodoScanText` core (tags, word boundaries, line numbers) exactly, verifies host `NPPM_GOTOEDITOR` caret placement/out-of-range, and opens the scanner window headlessly |
| `--htmlpreviewtest` | Bundled HTML Preview plugin: loads `HtmlPreview.dylib`, checks the exported `HtmlWrapPage` core (fragment wrapping with charset/body, complete-document passthrough) and toggles the preview window headlessly |
| `--generatorstest` | Bundled Generators plugin: loads `Generators.dylib`, checks the exported cores (UUID v4 format/version/variant, password length+charset per options, exact lorem word count, hex length/charset), verifies Insert UUID into the editor, and toggles the window headlessly |
| `--regexviewertest` | Bundled Regex Tester plugin: loads `RegexTester.dylib`, checks the exported `RegexTestMatches` core exactly (ranges, capture groups, case-insensitive flag, invalid pattern → NULL + `RegexLastError`), and toggles the tester window headlessly |
| `--imagepreviewtest` | Bundled Image Preview plugin: loads `ImagePreview.dylib`, checks the exported helpers (`ImageProbe` magic-byte/extension formats, `ImageDimensions` PNG/GIF/JPEG sizes and failure case), and toggles the preview window headlessly |
| `--outlinetest` | Bundled Outline plugin: loads `Outline.dylib`, checks the exported `OutlineScanText` core exactly (ATX, Setext, HTML headings, fenced-code exclusion, tag stripping), verifies host `NPPM_GETCURRENTEDITORINDEX`, and toggles the window headlessly |
| `--compareplugintest` | Bundled Compare plugin: loads `Compare.dylib`, checks menu registration and the exact unified-diff core output for two files and for three files (each vs. the first) |
| `--tasktest`, `--task2test` | Task runner/parser incl. injection protection for shell auto tasks (paths as positional parameters) |
| `--cargotest` | Cargo detection |
| `--menutest` | Menu structure incl. Help menu (Project Home Page, Check for Updates…, What's New; no About), Tools menu (hash submenus, URL/Base64, ASCII/HEX, IPv4/IPv6, Color) and conversion round-trips, bundled app icon (`CFBundleIconFile`/`AppIcon.icns`), Git under Tools above FTP, Settings menu import/export order and settings JSON round-trip/filtering, Search menu (Find…/Replace…/Find Next/Previous/Replace/Replace All) and find panel, Run dialog variable shell escaping (unquoted/double/single), and Objective-C folding without crashing (`LexObjC` keyword list 3) |
| `--shortcuttest` | Shortcut parser, mapping, registry |
| `--localetest` | German/English |

## Debugger Tests

| Switch | Verifies |
|---|---|
| `--dapclienttest <program> <source> [python]` | DAP client with lldb-dap (or debugpy) |
| `--guitest <file1> <file2>` | Automated GUI smoke test with a real window: icon toolbar (actions + 100% zoom), launch with 2 files + compare, collapse, reopen, horizontal split, print preview, standalone Clipboard History window (460×420, not a tab) |
| `--debugpausetest` | Pause/restart flow and malformed DAP responses (`stackTrace`/`scopes`/`variables`/`threads`) |
| `--watchtest` | Watch table |
| `--bpstoretest` | Persistent breakpoints |

## Full Run (Example)

```sh
for t in --paritytest --phase2btest --gittest --ftptest --menutest --plugintest --prettyxmltest --compareplugintest --localetest \
         --shortcuttest --twopanetest --livecomparetest --fonttest \
         --multiwindowtest --swapviewstest --recoverytest --namedsessiontest \
         --closesidestest --sessiontest --udltest --printtest; do
  r=$(timeout 40 $B $t 2>/dev/null | tail -1)
  case "$r" in *ok=1*) ;; *) echo "FAILED $t: $r" ;; esac
done
```

Note: tests that modify preferences or session keys restore the previous values.
GUI interactions (dialogs, drag and drop, mouse breakpoints, visible windows)
are additionally verified manually.
