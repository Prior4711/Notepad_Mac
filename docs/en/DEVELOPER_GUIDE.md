# Developer Guide – Notepad++

## Overview

Notepad++ is a native macOS clone of Notepad++'s core features built on
**Scintilla 5.7.0** (Cocoa) and **Lexilla 5.6.0**. The entire application lives
in one Objective-C++ file [`../app/main.mm`](../../app/main.mm) (~20,000 lines,
ARC), built via [`../build.sh`](../../build.sh) using `clang++` and `make`. Xcode
is only used for its command-line developer tools.

**Invariants**
- The upstream checkout `notepad-plus-plus/` is never modified.
- The libraries under `src/` (`scintilla`, `lexilla`, `uchardet`,
  `boostregex`) are static copies and are not edited.
- No plugin system (by design).
- All UI text goes through `L(@"English")` with a German translation in the
  central `de` table; add new keys there.

## Build

```sh
./scripts/build.sh
```

Steps:
1. **Lexilla** is built once via `make` into `src/lexilla/bin/liblexilla.a`.
2. **Scintilla** (C++ sources + Cocoa Objective-C++ wrapper) is compiled into
   `build/obj` and linked into `build/libscintilla.a` (incremental).
3. **Boost.Regex glue** (for Notepad++-style regex search via `SCI_OWNREGEX`)
   and **uchardet** are built statically.
4. `assets/icons/notepad.png` is converted with `sips`/`iconutil` into
   `build/AppIcon.icns` and copied to
   `build/Notepad++.app/Contents/Resources/AppIcon.icns`; `Info.plist`
   (`CFBundleIconFile=AppIcon`) is installed.
5. `app/main.mm` is linked with the static libraries and the `Cocoa` and
   `QuartzCore` frameworks into `build/Notepad++.app` and the bundle is
   ad-hoc signed; at runtime `main` sets `NSApp.applicationIconImage` from the
   bundled `AppIcon.icns` so the Dock icon shows the Notepad icon as well.

Flags: `-std=c++20 -O2 -DNDEBUG -DSCI_OWNREGEX -DBOOST_REGEX_STANDALONE`,
minimum macOS 12.0, arm64.

## File Organization (thematic sections in `main.mm`)

| Area | Contents |
|---|---|
| Language table and localization | `LanguageTable()`, `LanguageTitleForPath()`, `LexerNameForPath()`, `L()` |
| Themes and appearance | `ThemeColors`, `ApplyThemeColors()`, `ApplyLexerThemeColors()`, `ApplyAppearance()`, `ApplyLanguageKeywords()`, `SetupEditor()` |
| Encodings | `DecodeDataToString()`, `LoadFileIntoViewEncoding()`, `EncodingName()` |
| Search/replace | `CollectAllMatches()`, `FindInRange()`, regex/in-selection/extended helpers, `findNext:`, `replaceAll:`, `findAllInDocument:` |
| Compare | `ComputeDiffItems()`, `ApplyCompare()`, `ClearCompareMarkers()`, Diff Overview view, `runCompare:`, `refreshCompareLive`, compare options |
| UDL | `UdlLexer` (Lexilla `LexerBase`), `UdlList()`, `ApplyUdlToView()`, UDL dialog |
| External tools | `FindGitExecutable()`, `RunProcessCapture()`, `RunProcessAsync()`, Git and FTP methods |
| AppDelegate | Window, tabs/panes, file operations, menus, panels, debugger, tasks, sessions |
| Tests | static `Run*Test()` functions at the end of the file, dispatch in `main()` |

## Core `AppDelegate` Data Structures

Per pane (left/right):
- `leftTabView` / `rightTabView` (`NSTabView`) – UI tabs.
- `leftEditors` / `rightEditors` – `ScintillaView` per tab (same order).
- `leftPaths` / `rightPaths` – `NSString` or `NSNull` (untitled).
- `leftEncodings` / `rightEncodings` – `NSNumber` (encoding ID).
- `leftEditor` / `rightEditor` – currently selected editor.

Other central fields:
- `window`, `rightPane`, `editorSplit` (NSSplitView), `outerSplit`.
- `compareMenu`, `viewMenu`, `encodingMenu`, `languageMenu`, `settingsMenu`,
  `macroMenu`, `windowMenu`, `themeMenu`, `fontSizeMenu`, `recentMenu`,
  `sessionsMenu`.
- `_diffOps`, `_diffPositions`, `_diffNavIndex`, compare flags.
- Debugger: `DapClient`, breakpoints (`debug.breakpoints`), debug panel.
- `outputTextView`, `outputWindow`, `runningTask` (task runner/output).
- `editorLanguages` – map editor pointer → language title.
- `secondaryInstance` – true for instances started via “New Window”.

### Single-Pane Model
By default the right pane is empty and `rightPane.hidden == YES`
(`shouldShowRightPane` checks `rightEditors.count > 0`). When opening files,
`openPaths:` puts every file as a tab into the requested pane — no
automatic split into the other pane and no automatic comparison (the
legacy `nextOpenGoesToLeftWithPreferred:` placement helper is retained
only for explicit pane decisions/tests). `updatePaneVisibility`
shows/hides the right pane and lays out the split. The former built-in
Tools → Compare functions migrated to the bundled Compare plugin
(**Plugins → Compare → Compare Open Files** compares live editor buffers via
`NPPM_GETEDITORTEXT`/`NPPM_GETEDITORNAME`, with Ignore Case/Whitespace/
Empty Lines toggles in the plugin); the internal compare state and its
`validateMenuItem:` logic remain for compatibility but are no longer
attached to the Tools menu. Sessions containing
only right-pane files are migrated to the left via
`NormalizeSessionDictionary`.

### Split Layout
`resizeSubviewsWithOldSize:` and `layoutEditorSplitForVisible:` respect
`editorSplit.vertical` (vertical = side by side, horizontal = stacked) and
hidden panes. `toggleHorizontalSplit:` flips `horizontalSplit` and persists
`editor.horizontalSplit`.

### Tabs
`addEditorToTabView:...` creates the editor, applies language/theme/keywords,
loads the file, attaches the MacroRecorder to the editor via
`objc_setAssociatedObject` (no separate retain array), and inserts the tab.
When a tab is permanently closed, `forgetEditorBookkeeping:` removes
language/snapshot caches, the scroll-view observer and strong special
references (doc map, search-results editor, macro target); moving tabs between
panes does not trigger this cleanup. `moveTabInTabView:fromIndex:toIndex:` moves
the tab together with parallel arrays;
`reorderSelectedTabInTabView:horizontalDelta:` estimates tab widths and is
called by the local mouse event monitor (`installTabDragMonitor`) when dragging
in the tab bar area.

### Search
Four modes: plain text, regex (Boost via Scintilla), “In Selection” (range
remembered via `_inSel*`), and “Extended” (`DecodeExtendedPattern`).
`effectiveFindQuery`/`effectiveReplaceText` return the actual strings used.

### Compare
`ComputeDiffItems` (LCS with optional moved detection) produces `DiffOp`s;
`ApplyCompare` sets markers (indices 10–13) and character indicators.
`runCompare:` jumps to the first difference; `refreshCompareLive` is scheduled
by a 0.25 s timer from `SCN_MODIFIED` (insert/delete) and preserves
caret/scroll.

### Dialogs and Panels
- Preferences: `showPreferences:`, `applyPrefsLive`,
  `synchronizePrefControls`; font size (`editor.fontSize`, 9–32, default 15) is
  applied to **all** styles 0..`STYLE_MAX` via `ApplyAppearance`.
- UDL dialog: `showUdlDialog:` with fields for four keyword groups, two string
  delimiters, two line comments, block comment, operators.
- Colors: `ColorFromHexString`/`HexStringFromColor` for `NSColorWell`, caret
  line color via `editor.caretLineColor`.

### Git
Commands run `/usr/bin/git` (plus fallbacks) without a shell using
`RunProcessCapture`/`RunProcessAsync`. `GitTopLevel` finds the repo,
`GitRelativePath` the file path. Branch cache (`gitBranchCache`, `gitRootCache`)
feeds the window title; `refreshGitCaches` clears it after Git actions. Diff
vs HEAD opens a temporary comparison editor in the opposite view (empty buffer
labelled `(new file)` when no HEAD blob exists). The **Git** submenu under Tools
(above FTP) contains Show Git Panel (⌥⌘G), Refresh, Stage/Unstage Active File,
Stage/Unstage All, Commit… and Clone Repository…; `ensureGitPanel`/
`refreshGitPanel` show `git status --short --branch`, while
`gitStageCurrent:`/`gitUnstageCurrent:` operate on the active file (unstage uses
`git reset HEAD -- <path>`, or `git rm --cached` before the first commit).

### Plugins
Native Mach-O bundles (`.dylib`) implementing the ABI in `app/NppPlugin.h`
(`setInfo`, `getFuncs` with NULL-`_pFunc` termination, optional
`beNotified`) are discovered in the bundle's `Contents/PlugIns` directory
and in `~/Library/Application Support/NppMac/plugins`; on load, bundled
plugins are also installed into the per-user folder when missing/changed
(`installBundledPluginsIntoUserFolder`), and loading de-duplicates by file
name so a plugin present in both places loads once (bundle copy wins). Loaded with
`dlopen` at launch (and on **Plugins → Reload Plugins**), and unloaded with
`dlclose` on termination/dealloc. `loadPluginAtPath:` resolves the entry
points and calls `setInfo` with `NppData` (AppDelegate as `nppHandle`,
left/right editors as scintilla handles, `PluginSendMessageTrampoline` as
`sendMessage`). `pluginSendMessage:msg:w:l:` routes SCI_* messages to the
addressed `ScintillaView` and answers NPPM_* host messages
(`NPPM_GETCURRENTSCINTILLA`, `NPPM_GETNBOPENFILES`, `NPPM_GETFILENAME`,
`NPPM_GETOPENFILENAMES`, `NPPM_GETEDITORTEXT`, `NPPM_GETEDITORNAME`, and
`NPPM_GETCURRENTFILE` — the focused editor's path directly, without index
juggling; empty for untitled/no editor); editor notifications are forwarded
via `notifyPlugins:` from `handleMacroNotification:`, plus synthetic
`NPPN_FILEOPENED` when a file-backed editor is created and
`NPPN_FILECLOSED` (path in `text`, closing view in `nmhdr.hwndFrom`) after
a file-backed editor leaves its pane — including the last left tab being
reset to an untitled placeholder. Both fire only for file-backed editors,
never for untitled buffers, so plugins can track the open-file set
symmetrically. Registered functions appear in a per-plugin submenu under **Plugins**:
`menuWillOpen:` titles the submenu after the bundle file without `.dylib`
(`Compare.dylib` → **Compare**, `PrettyXML.dylib` → **PrettyXML**), reads
the live `_funcName` on each open (so plugin-side toggles such as the
Compare plugin's `✓ Ignore Case` show correctly), renders an empty-named
function as a separator inside the submenu, and invokes functions on the
main thread. Menu paths are therefore
**Plugins → <plugin> → <function>**, e.g. **Plugins → Compare → Ignore Case**. Windows DLL plugins cannot run — there is no Win32 emulation;
the ABI mirrors the original plugin shapes for rebuilt bundles.
`--plugintest` compiles a throwaway plugin
at runtime and checks load/invoke/notify end-to-end. The bundled Pretty XML
plugin (`plugins/prettyxml/PrettyXMLPlugin.cpp`) pretty-prints or compacts
the current document with a small quote-aware XML tokenizer/tree renderer
(read/replace via SCI_GETTEXT/SCI_SETTEXT); `--prettyxmltest` loads the
built bundle and checks the exact formatted output. The bundled JSON Tools plugin (`plugins/json/JSONToolsPlugin.mm`, ObjC++ for its result panel) parses strictly per RFC 8259 into a DOM that keeps number/string tokens verbatim, then renders Format (2-space)/Minify/Sort-Keys; it operates on the selection when present, else the document, and Validate reports `line:column` and selects the offending character. `--jsontooltest` loads the built bundle and checks exact outputs plus untouched text on validation. The bundled Markdown Preview plugin (`plugins/markdown/MarkdownPreviewPlugin.mm`) converts Markdown to HTML with a self-contained parser (exported core `MdPreviewHtml` for tests), shows it in a WKWebView, and live-refreshes debounced from `beNotified` (SCN_MODIFIED/NPPN_FILEOPENED) while open, using NPPM_GETCURRENTSCINTILLA/NPPM_GETCURRENTFILE for the focused editor; `--markdownpreviewtest` checks the converter and toggles the window headlessly. The bundled CSV Viewer plugin (`plugins/csv/CsvViewerPlugin.mm`) parses delimited text with a quote-aware state machine (exported core `CsvPreviewText` returning TSV-normalized text), auto-detects the delimiter, shows rows in an NSTableView (first row as headers) with the same debounced `beNotified` live refresh, and aligns columns as text; `--csvviewertest` checks parsing/alignment and toggles the window. The bundled SQL Formatter plugin (`plugins/sql/SqlFormatterPlugin.mm`) tokenizes SQL (strings, quoted identifiers, and comments preserved verbatim), then renders clause-per-line layout with keyword uppercasing, or just uppercases keywords in place; cores exported as `SqlFormatText`/`SqlUppercaseKeywords`, covered by `--sqlformatertest`. The bundled Hex Viewer plugin (`plugins/hex/HexViewerPlugin.mm`) keeps its own NSMutableData buffer (independent of the text editors), renders offset/16-hex/ASCII rows in an NSTableView with editable hex cells, and saves via Open/Save panels; its byte helpers are exported (`HexParseByte`, `HexDumpRow`, `HexApplyEdit`) and covered by `--hexviewertest`. The bundled Color Picker plugin (`plugins/color/ColorPickerPlugin.mm`) scans the focused editor for hex/rgb()/rgba()/hsl()/hsla() tokens (exported core `ColorParseToken`/`ColorScanText`), lists them in a swatch table with click-to-jump, and inserts colors from the macOS NSColorPanel as hex at the caret (live-replacing the tracked inserted range); covered by `--colorpickertest`. The bundled Text Tools plugin (`plugins/texttools/TextToolsPlugin.cpp`) provides line/text transforms (dedup, join, wrap, slugify with transliteration, case-style conversion with acronym-aware word splitting) on the selection or document; cores exported as `Text*` functions, covered by `--texttoolstest`. The bundled TODO Scanner plugin (`plugins/todo/TodoScannerPlugin.mm`) scans all open editors via NPPM_GETEDITORTEXT/NPPM_GETEDITORNAME (exported core `TodoScanText`), lists hits in a table with debounced live rescan, and jumps via the host's `NPPM_GOTOEDITOR` (combined index + 1-based line, switch tab + caret); covered by `--todoscannertest`. The bundled HTML Preview plugin (`plugins/html/HtmlPreviewPlugin.mm`) shares the Markdown preview's debounce/live-refresh structure but loads the editor HTML as-is (fragments wrapped via exported `HtmlWrapPage`) into a WKWebView with JavaScript disabled and the file folder as base URL; covered by `--htmlpreviewtest`. The bundled Generators plugin (`plugins/generators/GeneratorsPlugin.mm`) generates UUID v4/passwords/lorem/hex from `arc4random_buf` (cores exported as `Gen*`) in a small options window and inserts at the focused editor's caret; covered by `--generatorstest`. The bundled Regex Tester plugin (`plugins/regex/RegexTesterPlugin.mm`) runs NSRegularExpression (ICU) over the focused editor's text (exported core `RegexTestMatches`/`RegexLastError`), live-follows editor edits while open, and lists matches with capture groups; covered by `--regexviewertest`. The bundled Image Preview plugin (`plugins/image/ImagePreviewPlugin.mm`) shows the focused editor's image file in an NSImageView (Fit/50/100/200 % zoom, scrollable) with debounced live refresh and an Open… override; its magic-byte format probe and PNG/GIF/JPEG dimension reader are exported (`ImageProbe`/`ImageDimensions`), covered by `--imagepreviewtest`. The bundled Outline plugin (`plugins/outline/OutlinePlugin.mm`) scans the focused editor for Markdown ATX/Setext and HTML headings (exported core `OutlineScanText`, fenced-code aware), lists them with debounced live rescan, and jumps via `NPPM_GETCURRENTEDITORINDEX` + `NPPM_GOTOEDITOR`; covered by `--outlinetest`. The bundled Compare
plugin (`plugins/compare/ComparePlugin.mm`, ObjC++ against Cocoa) mirrors
this: it computes line diffs (prefix/suffix trim + LCS backtrack with a
positional fallback for very large middles) into unified-diff hunks with
3 lines of context, renders them Meld-style in three synchronized panes (left file, marker
gutter, right file) in a scrollable window with per-line colors and
intra-line change highlighting, and also exports
`CompareFormatTwoFiles`/`CompareFormatFiles` buffer entry points;
`--compareplugintest` checks registration plus the exact core output for
two- and three-file comparisons.

### FTP/FTPS/SFTP
- **FTP/FTPS:** transfers use `/usr/bin/curl` (`RunProcessAsync`).
- **SFTP:** real implementation via OpenSSH `/usr/bin/sftp` (independent of the
  curl build) with batch commands on stdin (`RunProcessWithInputAsync`), `-b -`,
  `-P`, `-i`/`IdentitiesOnly` for an optional key file (`ftp.identityFile`),
  `StrictHostKeyChecking=accept-new` (or `=yes` with the `ftp.strictHostKeyChecking` preference), `BatchMode=yes` without password.
  `RunProcessWithInputAsync` writes stdin on its own queue while draining
  stdout/stderr concurrently on another queue, so large batches or output cannot
  deadlock on full pipe buffers. With a password, a temporary `SSH_ASKPASS`
  script (0700) plus `SSH_ASKPASS_REQUIRE=force` and `NPP_SFTP_PASSWORD` is used
  and removed afterwards. `SFTPBatchUpload` creates parent directories with
  `-mkdir`; `SFTPBatchDownload`/`SFTPBatchList` handle download/test; file and
  directory names containing CR/LF are rejected before building the batch, and
  `SFTPQuote` additionally strips line breaks.
- Curl credentials are written to a temporary config (0600) and deleted;
  passwords live in `~/Library/Application Support/NppMac/ftp-credentials.json`
  (0600). Pure helper functions (URL/path encoding, config escaping, SFTP
  arguments/batch scripts) are static and individually testable.

### Multi-Window
Each window is its own process instance. `newWindow:`/`openInNewWindow:` launch
`/usr/bin/open -n <bundle> --args --new-window <files…>`. Instances started with
`--new-window` set `secondaryInstance = YES`: no session restore/save, no
recovery snapshot/check, no recovery write on exit. `application:openFiles:`
opens Finder files in the current window.

### Multi-Root Workspace and Tab Transfer
- `folderRoots` holds several `FolderNode` roots; `setWorkspaceRootPaths:`,
  `addWorkspaceRootPaths:` (duplicates are ignored), `removeWorkspaceRootPath:`,
  and `restoreWorkspaceFromPrefs` (prefs `workspace.paths` plus `workspace.path`
  as the first root). `workspaceRootPaths` is used by Go to File/Definition.
- Each instance writes a private entry (`0600` via `WritePrivateFileData`) to
  `.../NppMac/windows/<instanceID>.json` on launch and title change (PID, ID,
  window title, random transfer token) and registers an
  `NSDistributedNotificationCenter` observer
  `local.notepadppmac.tabtransfer.<instanceID>`. Notifications without the
  matching token are ignored.
- “Move Tab to Window…” chooses a live instance from the registry, writes a
  JSON payload (`path`, `label`, `encoding`, `modified`, `text`) with `0600`
  into `.../NppMac/transfer/`, and posts the path plus token. The receiver accepts
  only files that pass `IsValidTransferPayloadPath` (inside the transfer
  directory, `.json`, regular file via `lstat`, owned by the current user, mode
  `0600`) and `IsValidTransferPayloadDictionary` (field types); only such files
  are deleted after reading. “Move Tab to New Window” launches a new instance
  with `--new-window --transfer-payload <file>`; new windows/transfer
  directories are created with `0700`.
- Test overrides: `gWindowRegistryDirOverride`, `gTabTransferDirOverride`;
  regressions in `--transfertest`.

### Debugger and Tasks
- `DapClient` talks over stdio to `lldb-dap` or `python3 -m debugpy.adapter`.
  Rust: Cargo projects via `cargo build` + `cargo metadata`, single files via
  `rustc -g`. Pause sends `threads` + `pause`; Restart relaunches the last file.
  `handleDapResponse:`/`handleDapEvent:` validate all array elements and fields
  (dictionaries, `NSNumber`, `NSString`) and normalize frames/variables before
  UI helpers use them; malformed adapter data is ignored.
- Tasks: JSONC parser accepts VS Code and Zed files; `runTaskDictionary:`
  starts `/usr/bin/env <command> args…` with `ZED_*` environment variables and
  dispatches `NSFileHandle` reader output to the main queue; auto task detection
  for Cargo/npm/Make/CMake/Go. Shell auto tasks pass file/directory paths as
  positional parameters to `/bin/sh -c` instead of inserting them into the
  script text.

### Sessions, Recovery, Autosave
- Session prefs: `session.leftPaths/leftEncodings/leftSelected/rightPaths/…`.
  `NormalizeSessionDictionary` filters paths to non-empty `NSString` and
  encodings/selection values to `NSNumber` (defaults UTF-8/0) before
  `restoreSessionIfAvailable` or named sessions use them.
- Named sessions: `<App Support>/NppMac/sessions/<name>.json`.
- Recovery: `recovery/` (`0700`) with `manifest.json` + `buf_<n>.txt` (all
  `0600` via `WritePrivateFileData`), `gRecoveryDirOverride` for tests;
  `restoreRecoveryManifest:` accepts only `buffer` names matching
  `buf_<digits>.txt` and reads `side`/`encoding` only as `NSNumber` (safe
  defaults left/UTF-8 otherwise); invalid entries are skipped.
  `applicationWillTerminate` clears the directory on clean exit (primary only).
- `autoSaveTick:` (5 s) checks external changes and writes recovery (at most
  every 8 s) and optional auto-save (30 s).

## Extending

### Adding a New Lexer
1. The Lexilla module must exist under `src/lexilla`; check the module
   name via `LexerModule lm…(…, "name", …)` in `lexers/Lex*.cxx`.
2. Add an entry `@[@"Display Name", @"lexername"]` to `LanguageTable()`.
3. Add extension(s) to the `map` in `LanguageTitleForPath()`.
4. Optionally add keywords in `ApplyLanguageKeywords()` (group 0, maybe more).
5. Optionally add colors in `ApplyLexerThemeColors()` using `SCE_*` constants
   from `SciLexer.h` (comment, keyword, number, string, operator).
6. Extend the test in `RunParityTest()` (title/lexer name/`CreateLexer`).

### UDL
`UdlLexer` reads properties (`udl.lineComment`, `udl.lineComment2`,
`udl.blockOpen/Close`, `udl.stringOpen/Close`, `udl.stringOpen2/Close2`,
`udl.operators`, `udl.caseIgnore`) and four keyword lists. Styles 80–90:
comment, line comment, KW1–KW4, number, string1, operator, string2, line
comment 2. `ApplyUdlToView` transfers a dictionary from prefs (`udl.languages`).
`ApplyThemeColors` colors the UDL styles; `ApplyAppearance` bolds KW1–KW4.
Folding (`UdlLexer::Fold`, controlled by `udl.foldIndent`/`udl.foldComments`)
computes levels from indentation (4 columns per tab) and folds multi-line block
comments. `UdlToXMLString`/`UdlFromXMLData` serialize/parse the UDL dictionary
as XML (`<UserLang>` with `<Global>`, `<Comments>`, `<Strings>`, `<Operators>`,
`<KeywordLists>`); the dialog offers import/export as `.udl.xml`.

### Theme
`ThemeColors` struct. `ThemeForName` returns the 12 built-in palettes
(`MakeBuiltinTheme`: Light, GitHub Light, Solarized Light, Gruvbox Light, Dark,
Solarized Dark, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo Night);
for other names it reads `<Name>.theme` with keys such as `bg`, `fg`,
`comment`, `keyword`, `number`, `string`, `operator`, `preproc`, `caret`,
`selBack` from `~/Library/Application Support/NppMac/themes/`.
`AvailableThemeNames` lists the built-in themes plus discovered `.theme` files
for the Theme menu and preferences.

### Settings Import/Export
`SettingsExportPayload` builds `{format:"notepadpp-mac-settings", schema:1,
appVersion, exportedAt, settings:{…}}`; `IsImportableSettingKey` allows only
prefixes `editor.`, `ui.`, `workspace.`, `ftp.`, `debug.`, `shortcut.`, `macro.`,
`spell.`, `update.` plus `udl.languages` and `find.history` (no session, recents
or window keys). `ParseSettingsData` validates types/JSON safety and
`ApplySettingsDictionary` writes the values; `importSettings:`/`exportSettings:`
use `NSOpenPanel`/`NSSavePanel` and apply changes immediately via
`applyPrefsLive`, `buildMenus` and `applyShortcutOverridesToMenu`.

### Adding a Preference
1. Read a key such as `editor.foo` via `Prefs()` (`PrefBool` pattern).
2. Create checkbox/slider in `showPreferences:`, assign a tag.
3. Set state in `synchronizePrefControls`, save in the action handler, call
   `applyPrefsLive`.

### Adding an Action with Shortcut
1. Add the action method to `AppDelegate`.
2. Add a menu item with `menuItemWithTitle:action:keyEquivalent:target:self`.
3. Optionally add an entry to the shortcut registry (`add(@"Title",
   @"selector:", @"key", mods)`) near `RunShortcutTest`; overrides are applied
   via `applyShortcutOverridesToMenu`.
4. Run menu/locale/shortcut tests.

## Testing

See [TESTS.md](TESTS.md). Conventions:
- `scripts/test.sh` currently runs 75 headless tests (including
  `--debugpausetest` and Git/FTP/SFTP when `sshd` is available); `--guitest`
  runs only with `RUN_GUI_TESTS=1`.
- Each `Run*Test()` prints `ok=1`/`ok=0` and returns exit code 0/1; `main()`
  dispatches the test flags before `[app run]`.
- Tests modifying preferences/session keys save and restore them.
- Temporary files use `NSTemporaryDirectory()` with the prefix `nppmac-`.
- Git tests configure `user.email`/`user.name` locally; FTP tests use
  `gFTPCredentialsOverride` and clean up.
- UI-adjacent logic is tested through real `AppDelegate` instances with
  manually assigned tab views/arrays (no visible window).

## Known Pitfalls

- `SCI_SETCARETLINEBACK` expects the color in `wParam`; set visibility after.
- `LoadFileIntoViewEncoding` must re-enable undo after `SCI_CLEARUNDO`.
- `LexObjC::FoldObjCDoc` dereferences keyword list 3 unconditionally;
  `WordList::WordAt(0)` crashes for an empty list. `ApplyLanguageKeywords`
  therefore keeps Objective-C directives in list 3 (and qualifiers in list 4)
  for “Objective-C”; these lists must not be emptied.
- Non-ASCII strings in C++ source should use explicit UTF-8 bytes or
  `L()`/`NSString`.
- Session/preference keys must be saved and restored in tests.
- Tests with arguments need the argument order from `main()` (e.g.
  `--findtest <in> <out> <search> <replace>`).
- The tab drag monitor relies on `NSEvent` coordinates and the visible tab bar
  area; review when changing `NSTabView` layout.
- Secondary instances must never overwrite the primary's session/recovery
  (`secondaryInstance`).

## Release, Updates, and GUI Tests

### Packaging (`scripts/package.sh`)
- Builds via `build.sh`, copies the bundle into a stage, signs ad-hoc or with
  `CODESIGN_IDENTITY` (hardened runtime, timestamp).
- With `NOTARY_PROFILE` (from `xcrun notarytool store-credentials`) it submits a
  temporary ZIP, waits (`--wait`), staples, and validates the ticket.
- Produces `dist/Notepad++-<version>.zip`, `.dmg` (with `/Applications` link),
  and `dist/SHA256SUMS.txt`. `SKIP_BUILD=1` reuses the existing bundle.
- Version comes from `app/Info.plist` (`CFBundleShortVersionString`, currently
  0.4.0).

### Update Check
- `CurrentAppVersion()` reads the bundle version; `VersionComponents`/
  `IsVersionNewer` compare numerically; `ParseUpdateManifest` validates
  `{version, url, notes}`.
- Source: `update.feedURL` preference, otherwise `NPPMacUpdateFeedURL` from
  Info.plist. Feed and package URLs must use `https://` (`UpdateURLIsAllowed`);
  curl runs with `--proto =https --proto-redir =https`. For `--updatetest`,
  `gAllowFileUpdateURLs` additionally permits `file://`.
- The manifest must contain `version`, `url`, and a valid `sha256` (64 hex
  characters) (`ParseUpdateManifest`). After download, `VerifyUpdateFileSHA256`
  checks the file; on mismatch it is deleted and an error is shown.
- “Help → Check for Updates…” downloads a newer package into `~/Downloads` and
  reveals it in Finder; no automatic self-replacement.

### Automated GUI Smoke Test (`--guitest <file1> <file2>`)
- `main()` calls `RunGuiSmokeTest`; it creates a real `NSApplication` and invokes
  `applicationDidFinishLaunching:` on an `AppDelegate`.
- `didFinishLaunching` ignores arguments starting with `--`; `--guitest` sets
  `secondaryInstance` so neither session nor recovery is touched;
  `gRecoveryDirOverride` points to an empty temp directory.
- Verified: visible window with two files (left/right, compare, buttons),
  collapsing the right pane, reopening with compare, horizontal split on/off,
  visible print preview with text.
- Requires a running macOS GUI session (not plain SSH/CI without a window
  server). The window appears briefly.

## Phase Status

- Phases 0, 1, 2a, 2b, 3 and 4 are complete (version 0.4.0).
- Remaining detail limits: see README/user manual (two editor panes only).

## Memory and Thread-Safety Guidelines
- `scripts/build.sh` exports `MACOSX_DEPLOYMENT_TARGET=12.0`; the Lexilla makefile (which does not pass `-mmacosx-version-min` itself) therefore builds for macOS 12.0 too, and a stamp file forces a clean Lexilla rebuild when the target changes.
- `ScintillaView.delegate` is `unsafe_unretained`: the `MacroRecorder` is attached
  to its editor via `objc_setAssociatedObject`, so it lives exactly as long as
  the editor (`app/main.mm`, `addEditorToTabView:...`). There is no separate
  retain array; `forgetEditorBookkeeping:` removes caches, observers and strong
  special references when a tab closes.
- `NSTask.terminationHandler` runs on a background queue: tasks capture an
  immutable start `NSDate` created on the main thread instead of reading the
  nonatomic property from the handler.
- `SCI_SETTEXT` expects a NUL-terminated string (`strlen` inside Scintilla):
  `LoadFileIntoViewWithEncoding` therefore passes `std::string::c_str()`, never
  raw `NSData.bytes`.
- `DetectEncodingID` uses the uchardet charset pointer only before
  `uchardet_delete`; unknown charsets fall back to UTF-8/Windows-1252.
- `RunProcessWithInputAsync` writes stdin on its own queue while draining
  stdout/stderr on another queue (no pipe deadlock with large batches/output).
- Sensitive files (FTP credentials, transfer payloads, registry, recovery
  snapshots) are created privately from the start (`open(..., 0600)` /
  `createFileAtPath:attributes:`); `WritePrivateFileData` enforces `fchmod(0600)`
  even for existing files. Transfer/registry/recovery directories use `0700`.
- `ExpandRunVariables` shell-escapes values according to context (unquoted,
  double/single quotes); auto tasks pass paths as positional parameters. Thus
  filenames or selected text cannot inject shell commands.
- Recovery manifest (`buffer`, `side`, `encoding`), session data from
  `NSUserDefaults`, and DAP responses are type-checked and normalized before
  use; invalid entries are skipped or mapped to safe defaults.
- `NSTimer` instances (clipboard, auto-save, compare refresh) are block-based
  with a `__weak` self and are invalidated in `applicationWillTerminate:`.
- Process, Git, FTP and DAP results are dispatched to the main queue before
  touching UI state.

## Extended Search in Files

`SearchFilesEx`/`ReplaceInFilesEx` accept an optional `extended` parameter
(default `NO`). With `extended && !isRegex`, `SearchFilesExtended`/
`ReplaceInFilesExtended` run: `DecodeExtendedPattern` converts
`\n \r \t \0 \\ \xHH \uHHHH`; matching is literal over the whole file text
(including multi-line), with optional ignore-case and whole-word
(`FifFindLiteral`). Matches report line number and the start-line preview;
replace writes the file back in its detected encoding. The “Find in Files”
dialog provides an **Extended** checkbox for this.
