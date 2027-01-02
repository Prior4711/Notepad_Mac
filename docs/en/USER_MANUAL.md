# User Manual – Notepad++

Status: Phase 5 (version 0.5.0; functional clone of Notepad++'s core features,
without a plugin system). The UI is available in German and English
(Settings → Interface Language).

## 1. Installation and Launch

The app is built as a local bundle and started directly:

```sh
./scripts/build.sh
"./build/Notepad++.app/Contents/MacOS/Notepad++"
```

- **No arguments:** restores the last session, otherwise opens an empty editor.
- **One file:** a single editor pane using the full width.
- **Two files:** both open as tabs in the editor; comparing them is the
  Compare plugin's job (**Plugins → Compare → Compare Open Files**, see §6).
- More files: **File → Open…** (⌘O, several files open as tabs in the
  editor), or drag and drop onto the window.
- **New Window** (⌥⌘N) starts an independent app instance; **Open in New
  Window…** (⇧⌥⌘O) opens the selected files in a new instance.

## 2. Interface

- **Menu bar:** application menu (About Notepad++, **Settings**, Quit),
  File, Edit, Search, View, Encoding, Language, Go, Run, Tools (including
  **Git** above FTP), Macro, Plugins, Window, Help (Project Home Page,
  Check for Updates…, What's New).
- **Icon toolbar under the title bar:** New, Open, Save, Save All | Undo, Redo,
  Cut, Copy, Paste | Find, Replace | Zoom Out, zoom level (100%, click to reset),
  Zoom In, AA (Preferences). Tooltips show each action. Find/Replace is also
  available as a panel under **Search → Find…** (⌘F) and **Search → Replace…**
  (⌥⌘F); comparing files lives in the **Compare plugin** under
  **Plugins → Compare → Compare Open Files**.
- **Tabs:** one tab strip per pane; drag horizontally to reorder. Dragging into the
  other pane moves the tab there (right half opens a collapsed right pane), and
  dropping onto another Notepad++ window transfers the tab with its unsaved
  buffer. Right-click offers context commands (Move Tab Left/Right, Move to
  Window/New Window, Close Others, …).
- **Status bar at the bottom:** line/column/selection, lines, characters, EOL,
  encoding, language, INS/OVR, Read-Only, marks.
- **Window title:** file name and – if the file is inside a Git repository –
  the current branch, e.g. `main.c (main) — Notepad++`.

## 3. Editing

- Standard editing: undo/redo, cut/copy/paste, select all, find/replace.
- **Line operations:** duplicate (⌘D), delete, move up/down, sort ascending/
  descending (also numeric), remove duplicates (also consecutive), remove empty
  lines, join lines, insert blank line above/below.
- **Case conversion:** UPPERCASE, lowercase, Title Case, Sentence case, Invert
  Case.
- **Whitespace:** trim leading/trailing whitespace, TAB → SPACE, leading
  SPACE → TAB.
- **Comments:** single line (⌘/) and block (⇧⌘/), language-aware.
- **Column mode:** rectangle selection via ⌥-drag; Column Editor for numbered/
  incremental insertions.
- **Multi-cursor:** Add Next Occurrence (⇧⌘D), Select All Occurrences (⌥⌘A),
  Add Cursor Above/Below (⌥⌘↑/↓).
- **More:** indentation (auto-indent, auto-dedent), bracket and HTML/XML tag
  auto-close, bracket matching, Go to Matching Brace (⌘B), smart highlighting,
  folding (fold/unfold all, toggle at caret), read-only, overtype, zoom
  (⌘=/⌘-/⌘0), bookmarks.
- **Word completion:** ⌃Space; also triggered automatically after typing two
  characters.

## 4. Search and Replace

- **Find/Replace panel:** **Search → Find…** (⌘F) opens the floating panel with
  find/replace fields, history, Find Next/Previous, Replace/Replace All, Match
  Case, Regex (Boost syntax), Whole Word, In Selection, and **Extended**;
  **Search → Replace…** (⌥⌘F) opens the same panel focused on the replace
  field. Find Next (⌘G) and Find Previous (⇧⌘G) also work with the panel closed,
  using the last query.
- **Extended:** converts `\n`, `\r`, `\t`, `\0`, `\\`, `\xHH`, `\uHHHH` in both
  search and replacement terms (active only when Regex is off).
- **Regex:** Boost regex with `$1` backreferences in replacements.
- **Find All:** in the current document (⇧⌘A) or in all open documents; result
  list with double-click jump.
- **Find/Replace in Files:** ⇧⌘F / ⇧⌘H, with exclude filters (`; , space`
  separate patterns; patterns without `/` match names at any level; patterns
  with `/` match relative paths with `*`/`?`) and **Extended** (including
  multi-line patterns with `\n` in search and replacement).
- **Mark All Matches / Clear Marks.**

## 5. Encodings and Line Endings

- 17 encodings, BOM/UTF-16 detection, uchardet for unknown files.
- **Encoding → Convert to** changes the stored encoding.
- **Encoding → Reload with Encoding** reinterprets the file bytes without
  converting or saving.
- **Convert EOL:** Unix (LF), Windows (CRLF), Mac (CR).

## 6. Compare

Comparing files lives in the bundled **Compare plugin** (see §9, Plugins);
the former built-in **Tools → Compare** menu was removed. With the plugin:

- **Plugins → Compare → Compare Open Files** compares the currently open editor
  buffers (unsaved changes included) in the Meld-style three-column view:
  file 1 left, change markers in the middle gutter, file 2 right, with
  synchronized scrolling and intra-line highlighting. Exactly two open
  files produce a single pair view; more files are each compared against
  the first.
- **Plugins → Compare → Compare Files…** picks two or more files from disk in the
  compare dialog (see §9).
- Options migrated from the old menu are toggles in the **Plugins → Compare** submenu:
  **Ignore Case**, **Ignore Whitespace**, and **Ignore Empty Lines**
  (checkmarked when active; they affect the next comparison).

## 7. Views

- Default: one pane. The second pane appears on demand on the right.
- **View → Horizontal Split:** stacks the panes vertically (state is persisted).
- **Function List**, **Document Map**, **Folder as Workspace** (multiple root
  folders supported), **Projects**, **Clipboard History**, **Character Panel**.
- **Move/Clone Tab to Other View** by drag or context menu; tab context menu
  **Move Tab to Window…** or **Move Tab to New Window** (transfers unsaved
  buffers too).

## 8. Sessions and Recovery

- Automatic session: open files/selection are saved on exit and restored on
  launch without arguments.
- **File → Sessions:** Save Session As…, load, delete.
- **Crash recovery:** unsaved tabs are buffered periodically; after a crash the
  app offers Restore/Discard on launch. The snapshot is stored privately in
  `recovery/` (`0700`), buffers and manifest are written with mode `0600`, and
  malformed manifest entries are validated and skipped.
- **External changes:** files changed on disk by other programs are reloaded
  automatically if unmodified, or with a prompt if modified.
- **Auto-Save** (30 s, optional), **Trim Trailing on Save**, **.bak on Save**,
  **Save As**, **Save a Copy As**, **Rename**, **Save All**, **Reopen Closed
  Tab** (up to 20).

## 9. Tools

### Git (Tools → Git)
The Git submenu lives under **Tools** above **FTP**:
- **Show Git Panel** (⌥⌘G): opens the Git panel with `git status --short
  --branch` (branch and changed files) and buttons for Refresh, Stage All,
  Unstage All, and Commit…
- **Refresh**: refreshes Git caches, status, and the Git panel.
- **Stage Active File** / **Unstage Active File**: stages or unstages the active
  editor's file (also works in a repository without a first commit).
- **Stage All** / **Unstage All**: stages or unstages all changes.
- **Commit…** (with optional “Stage all changes first”) and **Clone
  Repository…** (enter repository URL, choose parent folder; `git clone` runs
  asynchronously and reports in the output window).
- Output appears in the output window; the active branch is shown in the window
  title.

### FTP/FTPS/SFTP (Tools → FTP)
- **FTP Settings…:** protocol (FTP, FTPS (TLS), SFTP), host, port, user,
  password, remote directory, optional **SSH key file (SFTP)**, certificate
  verification option for FTPS.
- **SFTP** uses OpenSSH `/usr/bin/sftp` (independent of the curl build) with key
  or password authentication. The default is `accept-new` (host keys are
  accepted on first connect and later changes are rejected). With **Strict host
  key checking (SFTP)** or the `ftp.strictHostKeyChecking` preference,
  `StrictHostKeyChecking=yes` is used: unknown hosts are rejected until their
  key is present in `known_hosts`.
- **Upload Current File** (saves first, creates remote directories),
  **Download Current File** (loads into the editor buffer; the user decides when
  to save), **Test Connection** (directory listing).
- Passwords are stored in `~/Library/Application Support/NppMac/ftp-credentials.json`
  with permissions `0600`, not in the preferences.

### Debugger
- **Run → Start Debugger** (F4) for C/C++/ObjC/Rust (lldb-dap; Rust also via
  Cargo) and Python (debugpy).
- **launch.json:** if `.vscode/launch.json` exists in the workspace (or globally
  in `~/Library/Application Support/NppMac/launch.json`), the first or
  dialog-selected configuration is used (`type` lldb/debugpy/python, `program`,
  `args`, `cwd`, `stopOnEntry`; variables `${workspaceFolder}`, `${file}`,
  `${fileDirname}`, `${fileBasename}`, `${fileBasenameNoExtension}`,
  `${env:NAME}`).
- Continue (F5), Step Over (F10), Step Into (F11), Step Out (⇧F11), Pause,
  Restart, Stop; breakpoints (F9, conditional ⇧F9, click in the gutter),
  persistent across restarts.
- Debug panel: stack, variables, watch table, evaluate, stdout/stderr.

### Tasks and Diagnostics
- **Spawn Task…** (⇧⌘R), **Run Current File** (⌘R), **Rerun Last Task** (⌥⌘R),
  **Check Current File** (syntax check without saving, squiggles and problem
  list F8/⇧F8).
- `tasks.json` globally in `~/Library/Application Support/NppMac/tasks.json` and
  per workspace in `.zed/tasks.json` / `.vscode/tasks.json` (JSONC, VS Code
  format).
- Variables: `$ZED_FILE`, `$ZED_DIRNAME`, `$ZED_FILENAME`, `$ZED_STEM`,
  `$ZED_EXTENSION`, `$ZED_RELATIVE_FILE`, `$ZED_RELATIVE_DIR`,
  `$ZED_WORKTREE_ROOT`, `$ZED_SELECTED_TEXT`, `$LINE`, `$COLUMN` (plus `$FILE`,
  `$DIR`, `$FILE_NAME`, `$WORKSPACE`).
- Auto tasks for Cargo, package.json, Makefile, CMakeLists.txt, go.mod.
- **Run → Run Command…** starts a shell command with variables such as
  `$(FULL_CURRENT_PATH)`, `$(CURRENT_DIRECTORY)`, `$(FILE_NAME)`,
  `$(CURRENT_WORD)`, `$(CURRENT_LINE)` and `$(CURRENT_COLUMN)`. Values are
  shell-escaped according to context (unquoted, double or single quotes), so
  filenames or selected text cannot inject shell commands. Placeholders may be
  quoted as in the dialog example `"$(FULL_CURRENT_PATH)"`.
- Output panel with stdin input field and Stop button.

### Tools menu: hashes, encoding, network and colors
- **MD5, SHA-1, SHA-256, SHA-512** (submenu each): **From Selection**, **From
  Document**, **From File…**; the result is shown with “Copy to Clipboard”.
- **URL Encode / URL Decode** and **Base64 Encode / Base64 Decode**: transform
  the current selection and replace it with the result.
- **ASCII → HEX / HEX → ASCII**: converts the selection to UTF-8 bytes as
  two-digit hex values (space-separated) and back; decoding ignores spaces and
  separators.
- **IPv4:** IPv4 → Integer, Integer → IPv4, IPv4 → HEX, HEX → IPv4.
- **IPv6:** IPv6 → Expanded (8 groups of 4 digits) and IPv6 → Compressed
  (RFC 5952 short form).
- **Color:** HEX → RGB (`#FF8000` → `rgb(255, 128, 0)`, also `#RGB`) and
  RGB → HEX (`rgb(255, 128, 0)` → `#FF8000`).
- Invalid input or a missing selection is reported as “Invalid input” or
  “Select text first”; the document remains unchanged.

### Other Tools
- **Spell check** (NSSpellChecker; languages Automatic/English/German),
  **date/time**, **copy path to clipboard**, **Open in Terminal**,
  **Show in Finder**.

### Plugins (Plugins menu)
Native plugins are Mach-O bundles (`.dylib`) implementing the
Notepad++-style API from `app/NppPlugin.h` (`setInfo`, `getFuncs`,
`beNotified`, and host calls via `sendMessage` for SCI_* and NPPM_*
messages). Drop them into `~/Library/Application Support/NppMac/plugins`
(**Plugins → Open Plugins Folder…**) or the app bundle's `Contents/PlugIns`
folder, then use **Plugins → Reload Plugins**. At launch the app also
installs the bundled plugins into that user folder (when missing/changed),
so they are present there too; each plugin still loads only once. Registered plugin functions appear in a per-plugin submenu named after
the bundle file without its `.dylib` extension (e.g. `Compare.dylib` →
**Plugins → Compare**, `PrettyXML.dylib` → **Plugins → PrettyXML**);
editor events are forwarded to `beNotified` (including `NPPN_FILEOPENED`/
`NPPN_FILECLOSED` when a file-backed editor is created/removed), and plugins
can ask the host for the current file directly via `NPPM_GETCURRENTFILE`. The Compare toggles
**Ignore Case**, **Ignore Whitespace**, and **Ignore Empty Lines** are
functions of the Compare plugin in its submenu — not separate plugins.
Windows DLL plugins cannot run on macOS and must be rebuilt. **Pretty XML**
is bundled with the app (**Plugins → PrettyXML → Pretty XML** indents the
current XML document; **Plugins → PrettyXML → Compact XML** removes the
indentation). **JSON Tools** (**Plugins → JSONTools → Format JSON** /
**Minify JSON** / **Sort Keys & Format** / **Validate JSON**) formats,
minifies, key-sorts, and validates JSON in the selection (or whole
document); validation errors are reported with line:column and the
offending character is selected. Number/string tokens are preserved
verbatim. **Markdown Preview** (**Plugins → MarkdownPreview → Toggle Preview**)
shows the focused editor's Markdown rendered in its own window and updates
live while you type (relative images resolve against the file's folder;
raw HTML is escaped, and scroll position is not synced with the editor). **CSV Viewer**
(**Plugins → CsvViewer → Toggle Table View**) shows the focused editor's CSV/TSV as a grid
(first row = column headers) and updates live while typing; **Align Columns** pads the
document/selection to a plain-text table. The delimiter (comma, semicolon, tab, pipe) is
auto-detected, and quoted fields (with doubled quotes) are handled. **SQL Formatter**
(**Plugins → SqlFormatter → Format SQL** / **Uppercase Keywords**) lays SQL out
clause-per-line (SELECT/FROM/WHERE/JOIN/GROUP BY/ORDER BY/AND/OR/subqueries/CASE)
with keywords uppercased, working on the selection or whole document; strings,
quoted identifiers, and comments are left untouched. **Hex Viewer**
(**Plugins → HexViewer → Toggle Hex Viewer**) is a small binary editor in
its own window: Open… loads a file (up to 64 MiB), rows show offset |
16 hex bytes | ASCII, hex cells are editable (two-digit values), and
Save / Save As… write back to disk (modified files are marked `*`). **Color Picker**
(**Plugins → ColorPicker → Insert Color…** / **Toggle Color Preview**) opens the
macOS color panel and inserts the picked color into the editor as hex
(#RRGGBB, with alpha as #RRGGBBAA), replacing the previously inserted
value while dragging; the preview lists every hex/rgb()/hsl() color in the
document with a swatch, and clicking a row jumps to the occurrence. **HTML Preview**
(**Plugins → HtmlPreview → Toggle Preview**) renders the focused editor's
HTML in its own window and updates live while typing (relative CSS/images
resolve against the file's folder; JavaScript is disabled in the preview).
Fragments without an `<html>` tag get a minimal page shell. **Generators**
(**Plugins → Generators → Toggle Generators** / **Insert UUID**) creates
random values (system CSPRNG via `arc4random_buf`): UUID v4, passwords
(length and uppercase/digits/symbols options), lorem ipsum (word count),
and random hex — **Insert** places the result at the caret, replacing the
selection; **Insert UUID** inserts a fresh UUID immediately. **Regex Tester**
(**Plugins → RegexTester → Toggle Regex Tester**) tries an ICU regular
expression against the focused editor's text (selection or document,
with optional live-following) and lists each match with its capture
groups; flags for case-insensitivity, multiline `^$`, and dot-matches-
newline are available, and pattern errors are shown inline. **Image Preview**
(**Plugins → ImagePreview → Toggle Image Preview**) shows the focused
editor's image file in its own window (zoom Fit/50 %/100 %/200 %, scrollable)
with a live follow of file switches and edits; **Open Image…** previews any
file (PNG/JPEG/GIF/TIFF/WebP/SVG). **Outline** (**Plugins → Outline → Toggle Outline**)
lists the focused editor's headings (Markdown ATX/Setext outside fenced code,
plus HTML `<h1>`–`<h6>`) with level and line; it rescans live while open and
clicking a row jumps to the heading. **TODO Scanner**
(**Plugins → TodoScanner → Scan for TODOs**) lists TODO/FIXME/HACK/XXX markers
across all open editors (tag, file, line, text), rescans live while open,
and clicking a row jumps to the occurrence. **HTML Preview**
(**Plugins → HtmlPreview → Toggle Preview**) renders the focused editor's
HTML in its own window and updates live while typing (relative CSS/images
resolve against the file's folder; JavaScript is disabled in the preview).
Fragments without an `<html>` tag get a minimal page shell. **Generators**
(**Plugins → Generators → Toggle Generators** / **Insert UUID**) creates
random values (system CSPRNG via `arc4random_buf`): UUID v4, passwords
(length and uppercase/digits/symbols options), lorem ipsum (word count),
and random hex — **Insert** places the result at the caret, replacing the
selection; **Insert UUID** inserts a fresh UUID immediately. **Regex Tester**
(**Plugins → RegexTester → Toggle Regex Tester**) tries an ICU regular
expression against the focused editor's text (selection or document,
with optional live-following) and lists each match with its capture
groups; flags for case-insensitivity, multiline `^$`, and dot-matches-
newline are available, and pattern errors are shown inline. **Image Preview**
(**Plugins → ImagePreview → Toggle Image Preview**) shows the focused
editor's image file in its own window (zoom Fit/50 %/100 %/200 %, scrollable)
with a live follow of file switches and edits; **Open Image…** previews any
file (PNG/JPEG/GIF/TIFF/WebP/SVG). **Outline** (**Plugins → Outline → Toggle Outline**)
lists the focused editor's headings (Markdown ATX/Setext outside fenced code,
plus HTML `<h1>`–`<h6>`) with level and line; it rescans live while open and
clicking a row jumps to the heading. **Text Tools**
(**Plugins → TextTools → …**) are small helpers for the selection (or whole
document): Remove Duplicate Lines (first occurrence wins), Join Lines
(single spaces, blank lines dropped), Wrap Lines (80) word-wraps paragraphs,
Slugify (transliterates accents such as ä→ae, ß→ss; collapses to a
`-`-separated slug), and snake_case / camelCase / PascalCase converters. The bundled **Compare** plugin
(**Plugins → Compare → Compare Files…** or **Compare Open Files**) shows a colored,
Meld-style three-column diff in its own window (file 1 left, change
markers in the middle gutter, file 2 right; deleted lines red, added
lines green, synchronized scrolling); with more than two files each is
compared against the first.
**Compare Files…** opens a dialog with an explicit file list: **Add
Files…** picks files, **Remove** deletes listed entries, and **Compare**
enables from two files. A single listed file is compared against the file
in the active editor.
Plugins are trusted native code and run with the app's permissions.

## 10. Macros

- **Macro → Start/Stop Recording**, **Playback Last Macro**, **Save Macro As…**,
  run saved macros directly from the Macro menu, **Delete Saved Macro…**.

## 11. Printing and Print Preview

- **File → Print Preview…** shows the document as real pages (paper size minus
  36 pt margins): multiple white pages with gaps, page numbers (“Page X of Y”),
  syntax colours and line numbers; content wraps at line boundaries.
  **Print…** uses the same pagination.
- **Print…** (⌥⌘P) prints with syntax colours, line numbers, and colours
  darkened for white paper.

## 12. Settings

**Settings → Preferences…** (⌘,):
- Font, **font size 9–32 pt** (default 15), tab width.
- Theme (12 built-in: **Light, GitHub Light, Solarized Light, Gruvbox Light,
  Dark, Solarized Dark, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo
  Night**; custom `.theme` files in
  `~/Library/Application Support/NppMac/themes/`).
- Options: use tabs, word wrap, line numbers, show EOL/whitespace,
  auto-completion, calltips, highlight current line, auto-close brackets, trim
  trailing, `.bak`, detect external changes, smart highlighting, auto-save,
  indent guides, auto-indent.
- Caret line colour (colour well, resettable to default).
- **Settings → Font Size** with presets and Larger/Smaller.
- **Settings → Theme**, **Interface Language**, **Shortcut Mapper…**,
  **Open Themes Folder…**.
- **Settings → Export Settings…** saves the settings as a JSON file (editor
  options, font/theme, UI language, workspace, FTP configuration, debug
  breakpoints/watches, shortcuts, macros, spell language, update URL, UDL
  definitions, find history). Session, recent files and window positions are not
  exported. **Import Settings…** reads such a file, validates the allowed keys
  and asks before overwriting existing values; UI, menus, theme and editors are
  refreshed immediately afterwards.

## 13. Data Directory

`~/Library/Application Support/NppMac/`

| File/Folder | Contents |
|---|---|
| `tasks.json` | global tasks |
| `themes/` | custom `.theme` files |
| `sessions/` | named sessions (`<name>.json`) |
| `recovery/` | crash recovery snapshot (directory `0700`, files `0600`) |
| `ftp-credentials.json` | FTP passwords (permissions 0600) |

## 14. Keyboard Shortcuts

A complete list is available in [SHORTCUTS.md](SHORTCUTS.md) and under
**Settings → Shortcut Mapper…**. The most important ones:

| Shortcut | Action |
|---|---|
| ⌘N / ⌥⌘N | New file / New window |
| ⌘O / ⇧⌥⌘O | Open… / Open in new window |
| ⌘S / ⇧⌘S | Save / Save As |
| ⌘W | Close tab |
| ⌘Z / ⇧⌘Z | Undo / Redo |
| ⌘F / ⌘G / ⇧⌘G | Find / Find next / Find previous |
| ⌘L | Go to line |
| ⌘P / ⇧⌘O | Go to file / symbol |
| ⌘D / ⇧⌘D / ⌥⌘A | Duplicate line / next occurrence / all occurrences |
| ⌥⌘↑ / ⌥⌘↓ | Add cursor above / below |
| ⌘B / ⇧⌘B | Matching brace / bookmark |
| ⌘/ / ⇧⌘/ | Line / block comment |
| ⌘= / ⌘- / ⌘0 | Zoom in / out / reset |
| ⌘R / ⇧⌘R / ⌥⌘R | Run file / Spawn task / Rerun last task |
| ⌃⇥ / ⌃⇧⇥ | Next / previous tab |
| ⇧⌘T | Reopen closed tab |
| ⌥⌘P | Print |
| F4 / F5 / F9 / F10 / F11 | Debugger start / continue / breakpoint / step over / step into |

## 15. Known Limitations

- Plugins: only native macOS bundles implementing `app/NppPlugin.h`;
  original Windows DLL plugins must be rebuilt (no Windows API emulation).
- 72 lexers instead of ~80+; keyword sets cover the main languages, not every
  language variant completely.
- Two editor panes only.
- Debugger lacks Go/dlv, exception breakpoints, threads/registers.
- Updates: “Check for Updates…” downloads the package to `~/Downloads`; replacing
  the app is manual. Set the update source via the `update.feedURL` preference or
  `NPPMacUpdateFeedURL` (HTTPS only; manifest with `version`, `url`, `sha256`,
  optional `notes`). The package is verified against `sha256` before it is shown
  and discarded on mismatch.
- Distribution: `./scripts/package.sh` creates ZIP/DMG; without a Developer ID it is
  ad-hoc signed, and notarization requires `CODESIGN_IDENTITY` and
  `NOTARY_PROFILE`.
- The automated GUI smoke test covers window, compare, split, and print preview;
  other dialogs and mouse gestures remain manually verified.
