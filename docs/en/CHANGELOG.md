# Changelog (Milestones)

## Phase 5 – Version 0.5.0 (current)
- Version 0.5.0 in `Info.plist` (`CFBundleShortVersionString` 0.5.0, `CFBundleVersion` 5); release tag `v0.5.0`, packages `Notepad++-0.5.0.zip/.dmg`.
- Bundled **Outline** plugin (`plugins/outline/`): **Toggle Outline** under **Plugins → Outline** — heading list of the focused editor (Markdown ATX/Setext outside fenced code plus HTML `<h1>`–`<h6>`) with live rescan and click-to-jump via `NPPM_GOTOEDITOR`; new host call `NPPM_GETCURRENTEDITORINDEX`; scan core exported as `OutlineScanText`, covered by `--outlinetest`.
- Bundled **Image Preview** plugin (`plugins/image/`): **Toggle Image Preview** under **Plugins → ImagePreview** — shows the focused editor's image in a scrollable window (Fit/50 %/100 %/200 % zoom, dimensions in the status line), live-follows file switches/edits (debounced), with an Open Image… override; format/size helpers exported as `ImageProbe`/`ImageDimensions`, covered by `--imagepreviewtest`.
- Bundled **Regex Tester** plugin (`plugins/regex/`): **Toggle Regex Tester** under **Plugins → RegexTester** — ICU regex (NSRegularExpression) against the focused editor's text with optional live-following, i/m/s flags, match list with capture groups, and inline error reporting; core exported as `RegexTestMatches`/`RegexLastError`, covered by `--regexviewertest`.
- Bundled **Generators** plugin (`plugins/generators/`): **Toggle Generators** / **Insert UUID** under **Plugins → Generators** — UUID v4, passwords (length/charset options), lorem ipsum and random hex from `arc4random_buf`, inserted at the caret replacing the selection; cores exported as `Gen*`, covered by `--generatorstest`.
- Bundled **HTML Preview** plugin (`plugins/html/`): **Toggle Preview** under **Plugins → HtmlPreview** renders the focused editor's HTML in a WKWebView (JavaScript disabled, relative resources via the file's folder) with debounced live updates; fragments are wrapped in a minimal page shell (`HtmlWrapPage`), covered by `--htmlpreviewtest`.
- Bundled **TODO Scanner** plugin (`plugins/todo/`): **Scan for TODOs** under **Plugins → TodoScanner** lists TODO/FIXME/HACK/XXX markers across all open editors (tag, file, line, text) with live rescan while the window is open; clicking a row jumps to the occurrence. Scan core exported as `TodoScanText`, covered by `--todoscannertest`.
- Plugin API: `NPPM_GOTOEDITOR` host call (combined editor index + 1-based line; activates the tab and moves the caret there) — used by the TODO Scanner's click-to-jump and available to all plugins.
- Bundled plugins are now also installed into `~/Library/Application Support/NppMac/plugins` on load (copied from the bundle when missing/changed, de-duplicated by file name so nothing loads twice).

## Phase 4 – Version 0.4.0
- Version 0.4.0 in `Info.plist` (`CFBundleVersion` 4).
- Native plugin system: Mach-O `.dylib` bundles implementing the Notepad++-style ABI in `app/NppPlugin.h` (`setInfo`/`getFuncs`/`beNotified`, `sendMessage` for SCI_*/NPPM_*) are loaded from `Contents/PlugIns` and `~/Library/Application Support/NppMac/plugins`, registered under the new **Plugins** menu — each plugin's functions grouped in a submenu named after its bundle (`Compare.dylib` → **Plugins → Compare → …**, `PrettyXML.dylib` → **Plugins → PrettyXML → …**) — and notified of editor events. Windows DLL plugins must be rebuilt — no Win32 emulation. `--plugintest` covers load/invoke/notify end-to-end.
- Bundled **Pretty XML** plugin (`plugins/prettyxml/`): **Pretty XML** indents the current XML document (quote-aware formatter; text-only elements stay inline), **Compact XML** removes indentation again; covered by `--prettyxmltest`.
- Bundled **Compare** plugin (`plugins/compare/`): **Compare Files…** / **Compare Open Files** show a colored, scrollable unified diff (red deletions, green additions) for two or more files in their own window; covered by `--compareplugintest`. Selecting a single file in **Compare Files…** now compares it against the current editor file instead of silently beeping, and too-few-files cases explain themselves in an alert. File selection happens in a dedicated dialog with an explicit file list (Add Files…/Remove; Compare enables from two files). The diff view is a Meld-style three-column layout (file 1 | change markers | file 2) with synchronized scrolling and intra-line highlighting. The former built-in **Tools → Compare** menu was removed (migrated into this plugin; **Compare Open Files** now compares live editor buffers via `NPPM_GETEDITORTEXT`, with migrated Ignore Case/Whitespace/Empty Lines toggles), and **File → Open Left…/Open Right…** were replaced by a single **Open…** that opens multiple files as tabs. Opening several files no longer splits into left/right panes or starts a comparison automatically — files open as tabs in the requested pane and comparing stays with the plugin (Git Diff vs. HEAD likewise goes through the plugin window when it is loaded).
- Bundled **Text Tools** plugin (`plugins/texttools/`): Remove Duplicate Lines, Join Lines, Wrap Lines (80), Slugify (accent transliteration), and snake_case/camelCase/PascalCase converters under **Plugins → TextTools**, working on the selection or whole document; transforms exported as `Text*` cores, covered by `--texttoolstest`.
- Bundled **Color Picker** plugin (`plugins/color/`): **Insert Color…** / **Toggle Color Preview** under **Plugins → ColorPicker** — macOS color panel inserting hex (#RRGGBB/#RRGGBBAA) at the caret (live-replacing while dragging) and a preview grid of all hex/rgb()/hsl() colors in the document with swatches and click-to-jump; scanner exported as `ColorParseToken`/`ColorScanText`, covered by `--colorpickertest`.
- Bundled **Hex Viewer** plugin (`plugins/hex/`): **Toggle Hex Viewer** under **Plugins → HexViewer** — binary editor window (offset | 16 editable hex bytes | ASCII, Open…/Save/Save As…, up to 64 MiB, modified marker); byte helpers exported as `HexParseByte`/`HexDumpRow`/`HexApplyEdit`, covered by `--hexviewertest`.
- Bundled **SQL Formatter** plugin (`plugins/sql/`): **Format SQL** / **Uppercase Keywords** under **Plugins → SqlFormatter** — tokenizer-based formatter (clause-per-line layout, subquery/CASE indentation, operator spacing, keyword uppercasing) that never touches strings, quoted identifiers, or comments; works on the selection or whole document; cores exported as `SqlFormatText`/`SqlUppercaseKeywords`, covered by `--sqlformatertest`.
- Bundled **CSV Viewer** plugin (`plugins/csv/`): **Toggle Table View** / **Align Columns** under **Plugins → CsvViewer** — grid window (first row = headers) with live updates via `beNotified`, RFC-4180-style quoted-field parsing, delimiter auto-detection (comma/semicolon/tab/pipe), and plain-text column alignment; parse core exported as `CsvPreviewText`, covered by `--csvviewertest`.
- Bundled **Markdown Preview** plugin (`plugins/markdown/`): **Toggle Preview** under **Plugins → MarkdownPreview** renders the focused editor's Markdown in a WKWebView window (headings, emphasis, links/images, lists, blockquotes, fenced code, tables, hrs; raw HTML escaped) and live-updates on edit (debounced, via `beNotified`); relative images resolve against the file's folder. The converter core is exported as `MdPreviewHtml` and covered by `--markdownpreviewtest`.
- Bundled **JSON Tools** plugin (`plugins/json/`): **Format JSON** / **Minify JSON** / **Sort Keys & Format** / **Validate JSON** under **Plugins → JSONTools** — strict RFC 8259 parser that preserves number/string tokens verbatim, works on the selection or whole document, and reports validation errors as line:column with the offending character selected; covered by `--jsontooltest`.
- Plugin API extensions: `NPPN_FILECLOSED` notification (file path in `text`, closing view in `nmhdr.hwndFrom`, delivered via `beNotified` after a file-backed editor leaves its pane — symmetric to `NPPN_FILEOPENED`) and `NPPM_GETCURRENTFILE` host call (focused editor's path directly, no combined-index juggling; covered by `--plugintest` `current=`/`closed=`).
- Removed the bundled **Hello** example plugin (`plugins/example/`); only the functional PrettyXML and Compare plugins ship in `Contents/PlugIns` (the plugin host itself and its `--plugintest` throwaway-plugin check are unchanged).
- Plugin menu grouping: functions are no longer flat in **Plugins** (which made Compare toggles such as **Ignore Case** look like separate plugins); they sit under their plugin's submenu (**Plugins → Compare → Ignore Case**, **Plugins → PrettyXML → Pretty XML**), titled after the bundle file without `.dylib`. `--plugintest` now checks the grouping (`grouped=1`).
- CI fix: `scripts/build.sh` creates `src/lexilla/bin` before building Lexilla; in fresh checkouts (GitHub Actions) the gitignored directory was missing and the link step failed with `lipo: ... No such file or directory`.
- Help menu aligned with Notepad++: **Project Home Page**, **Check for Updates…** and **What's New** (order checked by `--menutest`, `help=1`); “About Notepad” remains only in the application menu, the separate keyboard-shortcuts overview entry was removed from Help, shortcut assignment remains under Settings → Shortcut Mapper.
- App icon integrated: `assets/icons/notepad.png` is converted by `sips`/`iconutil` to `AppIcon.icns` during the build, bundled under `Contents/Resources`, registered via `CFBundleIconFile` in `Info.plist`, and set as the Dock icon at runtime (`--menutest` checks `icon=1`).
- Tools menu extended: hash submenus MD5/SHA-1/SHA-256/SHA-512 (selection, document, file), URL encode/decode, Base64 encode/decode, ASCII → HEX, HEX → ASCII, IPv4 (integer/hex), IPv6 (expanded/compressed) and Color (HEX → RGB, RGB → HEX); pure conversion helpers are covered by `--menutest`.
- Settings menu extended with **Import Settings…** and **Export Settings…** (JSON backup with format marker, schema version and allowed keys; session/recents/window positions excluded); import validates, asks for confirmation and applies menus/theme/editors immediately.
- Compact SF Symbols icon toolbar under the title bar (New, Open, Save, Save All, Undo/Redo, Cut/Copy/Paste, Find/Replace, Zoom, AA/Preferences); the previous text/compare bar is gone.
- Find/Replace is a floating panel under **Search → Find…** (⌘F) / **Replace…** (⌥⌘F); Compare lives entirely under **Tools → Compare**.
- **Git** submenu under Tools (above FTP) with Show Git Panel (⌥⌘G), Refresh, Stage/Unstage Active File, Stage/Unstage All, Commit… and Clone Repository…; Git panel with status/branch.
- 12 built-in themes (new: GitHub Light, Solarized Light, Gruvbox Light, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo Night).
- Windows: automatic macOS window tabbing disabled; Clipboard History and other auxiliary windows open standalone.
- The same file can be opened additionally in the other pane; Objective-C crash when opening `.m`/`.mm` files fixed; warning-free build of `app/main.mm` (NUL-terminated `SCI_SETTEXT`, Lexilla deployment target 12.0, local pragma exceptions for intentional literal concatenation and MD5 checksum).
- Security and robustness fixes: uchardet use-after-free, Run dialog shell escaping, pipe deadlock, private recovery snapshots, recovery/session/DAP input validation, tab-transfer token.

## Phase 3 – Release Preparation (completed)
- Version 0.3.0 in `Info.plist`.
- `scripts/package.sh`: builds, signs (Developer ID or ad-hoc), optionally notarizes
  via `NOTARY_PROFILE`, creates ZIP, DMG with Applications link, and
  `SHA256SUMS.txt`.
- Settings now live as a submenu in the application menu directly below
  “About Notepad++” (macOS convention), no longer as a top-level menu.
- Compare is now a submenu under Tools (together with Git/FTP).
- Real SFTP via OpenSSH `/usr/bin/sftp` (key or password auth, remote
  directories, optional SSH key field), independent of the curl build.
- UDL folding (by indentation and for block comments, toggleable in the dialog)
  and XML import/export of UDL definitions (`.udl.xml`).
- Multi-root workspace (several roots in the folder sidebar, persisted as
  `workspace.paths`, Go to File/Definition across all roots) and tab transfer
  between windows via distributed notifications, including unsaved buffers.
- Tab drag: dragging inside the tab bar reorders; dragging into the other pane
  moves the tab there (right half opens a collapsed right pane); dragging onto
  another Notepad++ window transfers the tab with its unsaved buffer.
- Debugger: `.vscode/launch.json` (JSONC) with `configurations`,
  `program`/`args`/`cwd`/`stopOnEntry`, type `lldb`/`debugpy`/`python`,
  variables `${workspaceFolder}`, `${file}`, `${fileDirname}`,
  `${fileBasename}`, `${fileBasenameNoExtension}`, `${env:NAME}`; picker dialog
  when several configurations exist.
- Extended search (`\n`, `\t`, `\xHH`, `\uHHHH`) is now also available in
  “Find/Replace in Files”, including multi-line patterns, ignore case, whole word.
- Update check under Help → Check for Updates…: JSON manifest (`version`, `url`,
  `notes`) from `update.feedURL`/`NPPMacUpdateFeedURL`, version comparison,
  download to `~/Downloads`.
- Automated GUI smoke test (`--guitest`): real window, compare, collapse/reopen,
  horizontal split, print preview.
- Tests `--updatetest`, `--guitest`; documentation in German and English.
- SFTP host keys: new `ftp.strictHostKeyChecking` preference and dialog option “Strict host key checking (SFTP)”; default remains `accept-new` (TOFU), optionally `StrictHostKeyChecking=yes`.
- SFTP security: file/directory names containing CR/LF are rejected; `SFTPQuote` additionally strips line breaks as defense in depth (no injected batch commands).
- File permissions: the FTP/SFTP credential file and window registry are created/written directly with mode `0600` (no world-readable window, mode enforced for existing files too); transfer/registry directories are created with `0700`. Recovery snapshots (unsaved buffers and manifest) are now also written with `0600` inside a `0700` directory; `--recoverytest` checks the permissions.
- Windows: automatic macOS window tabbing is disabled; Clipboard History (and other auxiliary windows) opens as a standalone centered 460×420 window instead of a tab in the editor window. `--guitest` checks the window size and `NSWindowTabbingModeDisallowed`.
- Themes: nine additional built-in palettes added – GitHub Light, Solarized Light, Gruvbox Light, Monokai, Dracula, Nord, One Dark, Gruvbox Dark and Tokyo Night (12 total); available in the Theme menu, preferences and via `editor.theme`, checked by `--themetest`.
- New Git menu: **Git** submenu under Tools above FTP with Show Git Panel (⌥⌘G), Refresh, Stage Active File, Unstage Active File, Stage All, Unstage All, Commit… and Clone Repository…. The Git panel shows `git status --short --branch` with Refresh/Stage All/Unstage All/Commit; Clone prompts for URL and destination parent folder and runs asynchronously in the output window. `--gittest` checks stage/unstage and the panel, `--menutest` checks the menu and its position above FTP.
- Text toolbar replaced by an icon toolbar: the Compare buttons and Find/Replace fields are gone from the main window. A compact SF Symbols toolbar now sits under the title bar with New, Open, Save, Save All | Undo, Redo, Cut, Copy, Paste | Find, Replace | Zoom Out, zoom level (100%, click to reset), Zoom In, and AA (Preferences). All compare functions live under Tools → Compare and are enabled/disabled via `validateMenuItem:`. Find/Replace is a floating panel under Search → Find… (⌘F) / Replace… (⌥⌘F); Find Next/Previous, Replace and Replace All are also in the Search menu and work with the last query even when the panel is closed. `--menutest` and `--guitest` check the menu, panel and icon toolbar.
- Same file in both panes: a file already open on the left can be opened additionally on the right via “Open Right…”, instead of only focusing the left tab; reopening in the same pane still focuses it without a duplicate. `--twopanetest` checks both.
- Recovery manifest security: the `buffer` field is validated for type (`NSString`) and the exact name pattern `buf_<digits>.txt`; invalid or path-like entries are skipped and never read. `side` and `encoding` are also read only as `NSNumber` (safe defaults left / UTF-8 otherwise). `--recoverytest` covers wrong types and path traversal.
- Cleanup on tab close: `forgetEditorBookkeeping:` removes language/snapshot caches, the scroll-view observer and strong special references (doc map, search-results editor, macro target) for closed editors; the redundant `macroRecorders` array is gone (the recorder is still owned via the editor's associated object). `--closesidestest` checks the cleanup.
- DAP robustness: `stackTrace`, `scopes`, `variables` and `threads` responses are validated element by element for dictionaries/types and normalized into safe fields; malformed adapter data no longer causes `unrecognized selector` crashes. `--debugpausetest` (now in `scripts/test.sh`) covers these cases.
- Session restore robustness: `NormalizeSessionDictionary` filters paths to non-empty `NSString` and encodings/selection values to `NSNumber` (safe defaults UTF-8/0) before `restoreSessionIfAvailable` or named sessions use them; corrupt `NSUserDefaults` entries no longer crash. `--sessiontest` checks type filtering and right-to-left migration.
- XML security: UDL import rejects `DOCTYPE`/`ENTITY`; XML parsing (UDL import and XML syntax check) uses `NSXMLNodeLoadExternalEntitiesNever` (no XXE/external DTDs).
- Auto-task security: file/directory paths for C/C++/Rust/Java are passed as positional parameters to `/bin/sh -c` instead of being interpolated into the shell command (no command injection via filenames).
- Run dialog security: `$(FULL_CURRENT_PATH)`, `$(CURRENT_WORD)` etc. are shell-escaped according to context (unquoted, double and single quotes), so filenames or selected text cannot inject shell commands; regression test in `--menutest`.
- Concurrency: `RunProcessWithInputAsync` now writes stdin on its own queue while draining stdout/stderr concurrently, so large input/output cannot block each other's pipe buffers (pipe deadlock regression in `--sftptest`).
- Tab transfer security: payload files are 0600 inside the transfer directory only (regular file, owned by current user), schema validation, deletion only after validation; window registry uses 0600 and a per-instance token, notifications with missing/wrong tokens are dropped.
- Update security: feed/package URLs must use HTTPS (curl `--proto =https --proto-redir =https`), manifest requires `sha256`, and downloads are verified before being shown and discarded on mismatch.
- Build: `scripts/build.sh` exports `MACOSX_DEPLOYMENT_TARGET=12.0` for the Lexilla `make` run as well and tracks stale Lexilla objects with a stamp file; this removes the linker warning “was built for newer 'macOS' version … than being linked”. The `CC_MD5` deprecation warning is suppressed locally around the checksum-only call (Tools → Hash values). Intentional NSString literal concatenation in the keyword table is locally exempted from `-Wobjc-string-concatenation`; the duplicate localization key “Add Folder…” and the `nil` argument in the GUI test were cleaned up (build with no warnings in `app/main.mm`).
- Bug fixes: crash on focus change caused by a dangling `MacroRecorder` delegate (associated object on the editor, stale editor caches cleared); data race in the task termination handler (start time captured as an immutable `NSDate`); `NSTimer` retain cycles removed via block-based timers with weak self and invalidation on termination; heap over-read when loading files fixed (`SCI_SETTEXT` now receives a NUL-terminated UTF-8 buffer instead of `NSData.bytes`); use-after-free of the uchardet charset pointer in encoding detection fixed (the pointer is no longer used after `uchardet_delete`, with a regression test for unmapped charsets); crash when opening Objective-C/Objective-C++ files (e.g. `app/main.mm`) fixed – `LexObjC::FoldObjCDoc` dereferences keyword list 3, which is now populated with Objective-C directives.

## Phase 2b – Integration and Polish (completed)
- Single editor pane by default; a second file opens on the right and starts the
  comparison automatically. Closing the last right tab collapses the pane;
  sessions containing only right-pane files are migrated to the left.
- Live comparison while typing (0.25 s debounce, caret/scroll preserved);
  comparison stays active across tab switches, tab closing, and Swap Views.
- Font size applies to all syntax styles (default 15 pt), slider 9–32 pt,
  Settings → Font Size with presets/Larger/Smaller, line-number margin grows.
- Multi-instance/multi-window: File → New Window (⌥⌘N), Open in New Window…
  (⇧⌥⌘O); additional instances never overwrite session or recovery of the primary.
- Git integration under Tools: status, diff vs HEAD (including new files),
  stage, discard, commit dialog, pull/push/fetch, history, blame; branch shown
  in the window title.
- FTP/FTPS integration under Tools: settings, upload/download, connection test
  via curl; credentials stored in a 0600 file.
- Compare buttons disabled in single-pane mode; branding without “Phase 1”.
- Documentation created (`docs/`).

## Parity Gaps Closed
- **Lexer expansion:** 72 language profiles with real Lexilla lexers, keyword
  sets, and theme colors for new lexers.
- **UDL:** four keyword groups, two string delimiters, two line comment tokens,
  block comments, operators, ignore case.
- **Horizontal split:** View → Horizontal Split (persisted).
- **Print preview:** dedicated preview window with syntax colors and line numbers;
  real page breaks via `PaginateAttributedString` (NSLayoutManager with multiple
  text containers), multiple pages with page numbers, `PrintPaginatedView` prints
  the same pages.
- **Tab reorder:** drag inside the tab strip; tab and parallel arrays stay in sync.
- **Extended search:** `\n`, `\r`, `\t`, `\0`, `\\`, `\xHH`, `\uHHHH` in the find bar.

## Phase 2a – Feature Expansion
- Find/replace in files with exclude filters, result lists, marks.
- Encodings (17), reload with encoding, EOL conversion, status bar.
- Compare with character diff, moved detection, Diff Overview, Sync Scroll.
- Themes (Light/Dark/Solarized Dark + custom), lexer colors, caret line.
- Preferences, sessions, named sessions, crash recovery, external changes,
  auto-save, `.bak`, trim trailing.
- Line/case/comment/indent operations, folding, bookmarks, auto-close,
  auto-indent, brace matching, multi-cursor, column mode.
- Function list, document map, folder workspace, projects, clipboard history,
  character panel, shortcut mapper, command palette, go to file/symbol.
- Debugger (DAP: lldb-dap/debugpy) incl. breakpoints, watch, pause, restart.
- Task runner (`tasks.json`, auto tasks), syntax checks with squiggles, spell
  check, printing with syntax colors, macros, basic UDL support.

## Phase 0/1 – Prototype and Editor Core
- Build with `clang++`/`make`, static Scintilla/Lexilla/uchardet/Boost.Regex.
- Tabs, two-pane split, open/save/save as, find/replace, encodings, basic
  compare, themes, first preferences.
