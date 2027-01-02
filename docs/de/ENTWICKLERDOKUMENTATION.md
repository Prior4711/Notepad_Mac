# Entwicklerdokumentation – Notepad++

## Überblick

Notepad++ ist ein nativer macOS-Klon der Kernfunktionen von Notepad++ auf
Basis von **Scintilla 5.7.0** (Cocoa) und **Lexilla 5.6.0**. Die gesamte
Anwendung liegt in einer einzigen Objective-C++-Datei
[`../app/main.mm`](../../app/main.mm) (~20.000 Zeilen, ARC), gebaut über
[`../build.sh`](../../build.sh) mit `clang++` und `make`. Xcode wird nur als
Werkzeug für die Kommandozeilen-Entwicklerwerkzeuge verwendet.

**Invarianten**
- Der Upstream-Checkout `notepad-plus-plus/` wird nie verändert.
- Die Bibliotheken unter `src/` (`scintilla`, `lexilla`, `uchardet`,
  `boostregex`) sind statische Kopien und werden nicht editiert.
- Es gibt kein Plugin-System (Vorgabe).
- Alle UI-Texte laufen über `L(@"English")` mit einer deutschen Übersetzung in
  der zentralen `de`-Tabelle; neue Schlüssel dort ergänzen.

## Build

```sh
./scripts/build.sh
```

Ablauf:
1. **Lexilla** wird einmalig per `make` als `src/lexilla/bin/liblexilla.a` gebaut.
2. **Scintilla** (C++-Quellen + Cocoa-ObjC++-Wrapper) wird nach `build/obj`
   kompiliert und zu `build/libscintilla.a` gelinkt (nur geänderte Dateien).
3. **Boost.Regex-Glue** (für Notepad++-artige Regex-Suche über `SCI_OWNREGEX`)
   und **uchardet** werden statisch gebaut.
4. `assets/icons/notepad.png` wird per `sips`/`iconutil` zu
   `build/AppIcon.icns` konvertiert und nach
   `build/Notepad++.app/Contents/Resources/AppIcon.icns` kopiert;
   `Info.plist` (`CFBundleIconFile=AppIcon`) wird übernommen.
5. `app/main.mm` wird mit den statischen Bibliotheken und den Frameworks
   `Cocoa` und `QuartzCore` zum Bundle `build/Notepad++.app` gebündelt und
   ad-hoc signiert; zur Laufzeit setzt `main` `NSApp.applicationIconImage` aus
   der gebündelten `AppIcon.icns`, damit auch das Dock-Symbol das Notepad-Icon
   zeigt.

Flags: `-std=c++20 -O2 -DNDEBUG -DSCI_OWNREGEX -DBOOST_REGEX_STANDALONE`,
Minimum macOS 12.0, arm64.

## Dateiorganisation (thematisch in `main.mm`)

| Bereich | Inhalt |
|---|---|
| Sprachentabelle und Lokalisierung | `LanguageTable()`, `LanguageTitleForPath()`, `LexerNameForPath()`, `L()` |
| Themes und Darstellung | `ThemeColors`, `ApplyThemeColors()`, `ApplyLexerThemeColors()`, `ApplyAppearance()`, `ApplyLanguageKeywords()`, `SetupEditor()` |
| Kodierungen | `DecodeDataToString()`, `LoadFileIntoViewEncoding()`, `EncodingName()` |
| Suche/Ersetzen | `CollectAllMatches()`, `FindInRange()`, Regex-, In-Selection- und Erweiterte-Hilfen, `findNext:`, `replaceAll:`, `findAllInDocument:` |
| Vergleich | `ComputeDiffItems()`, `ApplyCompare()`, `ClearCompareMarkers()`, Diff-Overview-View, `runCompare:`, `refreshCompareLive`, Compare-Optionen |
| UDL | `UdlLexer` (Lexilla-`LexerBase`), `UdlList()`, `ApplyUdlToView()`, UDL-Dialog |
| Externe Werkzeuge | `FindGitExecutable()`, `RunProcessCapture()`, `RunProcessAsync()`, Git- und FTP-Methoden |
| AppDelegate | Fenster, Tabs/Bereiche, Dateioperationen, Menüs, Panels, Debugger, Tasks, Sessions |
| Tests | statische `Run*Test()`-Funktionen am Dateiende, Dispatch in `main()` |

## Zentrale Datenstrukturen im `AppDelegate`

Pro Bereich (links/rechts):
- `leftTabView` / `rightTabView` (`NSTabView`) – UI-Tabs.
- `leftEditors` / `rightEditors` – `ScintillaView` je Tab (gleiche Reihenfolge).
- `leftPaths` / `rightPaths` – `NSString` oder `NSNull` (unbenannt).
- `leftEncodings` / `rightEncodings` – `NSNumber` (Encoding-ID).
- `leftEditor` / `rightEditor` – aktuell ausgewählter Editor.

Weitere zentrale Felder:
- `window`, `rightPane`, `editorSplit` (NSSplitView), `outerSplit`.
- `compareMenu`, `viewMenu`, `encodingMenu`, `languageMenu`, `settingsMenu`,
  `macroMenu`, `windowMenu`, `themeMenu`, `fontSizeMenu`, `recentMenu`,
  `sessionsMenu`.
- `_diffOps`, `_diffPositions`, `_diffNavIndex`, Compare-Flags.
- Debugger: `DapClient`, Breakpoints (`debug.breakpoints`), Debug-Panel.
- `outputTextView`, `outputWindow`, `runningTask` (Task-Runner/Ausgabe).
- `editorLanguages` – Map Editor-Pointer → Sprachtitel.
- `secondaryInstance` – true für per „Neues Fenster" gestartete Instanzen.

### Ein-Bereich-Modell
Standardmäßig ist der rechte Bereich leer und `rightPane.hidden == YES`
(`shouldShowRightPane` prüft `rightEditors.count > 0`). Beim Öffnen legt
`openPaths:` jede Datei als Tab in den gewünschten Bereich — kein
automatischer Split in den anderen Bereich und kein automatischer
Vergleich (der Legacy-Helfer `nextOpenGoesToLeftWithPreferred:` bleibt nur
für explizite Bereichsentscheidungen/Tests erhalten). `updatePaneVisibility` blendet den
rechten Bereich ein/aus und layoutet den Split. Die früheren eingebauten
Werkzeuge→Compare-Funktionen sind ins mitgelieferte Compare-Plugin
migriert (**Plugins → Compare → Compare Open Files** vergleicht live Editor-Puffer
per `NPPM_GETEDITORTEXT`/`NPPM_GETEDITORNAME`, mit Schaltern für Ignore
Case/Whitespace/Empty Lines im Plugin); der interne Compare-Zustand und
seine `validateMenuItem:`-Logik bleiben zur Kompatibilität erhalten, sind
aber nicht mehr an das Werkzeuge-Menü angehängt.
Sessions mit nur rechten Dateien werden durch `NormalizeSessionDictionary` nach
links migriert.

### Split-Layout
`resizeSubviewsWithOldSize:` und `layoutEditorSplitForVisible:` berücksichtigen
`editorSplit.vertical` (vertikal = nebeneinander, horizontal = übereinander) und
ausgeblendete Bereiche. `toggleHorizontalSplit:` setzt `horizontalSplit` und
speichert `editor.horizontalSplit`.

### Tabs
`addEditorToTabView:...` erzeugt Editor, wendet Sprache/Theme/Keywords an, lädt
die Datei, registriert den MacroRecorder per `objc_setAssociatedObject` am
Editor (kein separates Retain-Array) und fügt das Tab ein. Beim endgültigen
Schließen räumt `forgetEditorBookkeeping:` Sprach-/Snapshot-Caches,
Scroll-View-Observer und starke Sonderreferenzen (DocMap, Suchergebnis-Editor,
Makro-Ziel) auf; reine Tab-Verschiebungen zwischen Bereichen lösen das nicht aus.
`moveTabInTabView:fromIndex:toIndex:` verschiebt Tab + Parallelarrays;
`reorderSelectedTabInTabView:horizontalDelta:` schätzt Tab-Breiten und wird vom
lokalen Maus-Event-Monitor (`installTabDragMonitor`) beim Ziehen im Tab-Bereich
aufgerufen.

### Suche
Vier Betriebsarten: Klartext, Regex (Boost über Scintilla), „In Selection"
(Bereich wird über `_inSel*` gemerkt) und „Erweitert"
(`DecodeExtendedPattern`). `effectiveFindQuery`/`effectiveReplaceText` liefern
die tatsächlich verwendete Zeichenkette.

### Compare
`ComputeDiffItems` (LCS mit Optional Moved-Erkennung) erzeugt `DiffOp`s,
`ApplyCompare` setzt Marker (Indizes 10–13) und Zeichen-Indikatoren. `runCompare:`
springt zum ersten Unterschied; `refreshCompareLive` wird per 0,25-s-Timer aus
`SCN_MODIFIED` (Insert/Delete) geplant und erhält Cursor/Scrollposition.

### Dialoge und Panels
- Preferences: `showPreferences:`, `applyPrefsLive`, `synchronizePrefControls`;
  Schriftgröße (`editor.fontSize`, 9–32, Default 15) wird über
  `ApplyAppearance` auf **alle** Styles 0..`STYLE_MAX` angewandt.
- UDL-Dialog: `showUdlDialog:` mit Feldern für vier Keyword-Gruppen, zwei
  String-Begrenzer, zwei Zeilenkommentare, Blockkommentar, Operatoren.
- Farben: `ColorFromHexString`/`HexStringFromColor` für `NSColorWell`,
  Cursorzeilenfarbe via `editor.caretLineColor`.

### Git
Aufrufe über `/usr/bin/git` (Fallbacks) ohne Shell mit `RunProcessCapture` /
`RunProcessAsync`. `GitTopLevel` ermittelt das Repo, `GitRelativePath` den
Dateipfad. Branch-Cache (`gitBranchCache`, `gitRootCache`) speist den
Fenstertitel; `refreshGitCaches` leert ihn nach Git-Aktionen. Diff gegen HEAD
öffnet einen temporären Vergleichseditor in der Gegenansicht (bei fehlendem
HEAD-Blob leer, Label `(neue Datei)`). Das **Git**-Untermenü unter Werkzeuge
(oberhalb von FTP) enthält Show Git Panel (⌥⌘G), Refresh, Stage/Unstage Active
File, Stage/Unstage All, Commit… und Clone Repository…;
`ensureGitPanel`/`refreshGitPanel` zeigen
`git status --short --branch`, `gitStageCurrent:`/`gitUnstageCurrent:` wirken
auf die aktive Datei (Unstage nutzt `git reset HEAD -- <pfad>`, ohne HEAD
`git rm --cached`).

### Plugins
Native Mach-O-Bundles (`.dylib`) nach der ABI in `app/NppPlugin.h`
(`setInfo`, `getFuncs` mit NULL-`_pFunc`-Terminator, optionales
`beNotified`) werden in `Contents/PlugIns` des Bundles und in
`~/Library/Application Support/NppMac/plugins` gesucht; beim Laden werden mitgelieferte Plugins
zusätzlich in den Benutzerordner installiert, wenn sie dort fehlen oder abweichen
(`installBundledPluginsIntoUserFolder`), und das Laden dedupliziert nach Dateiname,
sodass ein Plugin in beiden Ordnern nur einmal geladen wird (Bundle-Kopie gewinnt). Beim Start (und über
**Plugins → Plugins neu laden**) per `dlopen` geladen und bei Beendigung/
`dealloc` per `dlclose` entladen. `loadPluginAtPath:` löst die Entry-Points
auf und ruft `setInfo` mit `NppData` (AppDelegate als `nppHandle`,
linker/rechter Editor als Scintilla-Handles, `PluginSendMessageTrampoline`
als `sendMessage`). `pluginSendMessage:msg:w:l:` routet SCI_*-Nachrichten an
die adressierte `ScintillaView` und beantwortet NPPM_*-Host-Nachrichten
(`NPPM_GETCURRENTSCINTILLA`, `NPPM_GETNBOPENFILES`, `NPPM_GETFILENAME`,
`NPPM_GETOPENFILENAMES`); Editor-Notifications gehen über
`notifyPlugins:` aus `handleMacroNotification:` weiter, plus synthetisches
`NPPN_FILEOPENED` beim Erstellen eines Datei-Editors und
`NPPN_FILECLOSED` (Pfad in `text`, schließende View in `nmhdr.hwndFrom`),
nachdem ein Datei-Editor seinen Bereich verlassen hat — auch wenn der
letzte linke Tab auf einen unbenannten Platzhalter zurückgesetzt wird.
Beide feuern nur für Datei-Editoren, nie für unbenannte Puffer, sodass
Plugins die offene Dateimenge symmetrisch verfolgen können. Als Host-Calls
stehen u. a. `NPPM_GETCURRENTFILE` (Pfad des fokussierten Editors direkt,
leer bei unbenannt/keinem Editor) neben `NPPM_GETFILENAME` etc. zur Verfügung. Registrierte Funktionen erscheinen in einem eigenen Untermenü pro Plugin
unter **Plugins**: `menuWillOpen:` betitelt das Untermenü nach der
Bundle-Datei ohne `.dylib` (`Compare.dylib` → **Compare**,
`PrettyXML.dylib` → **PrettyXML**), liest bei jedem Öffnen den Live-`_funcName`
(so erscheinen pluginseitige Schalter wie `✓ Ignore Case` korrekt), rendert
eine Funktion mit leerem Namen als Trenner im Untermenü und ruft Funktionen
auf dem Main-Thread auf. Menüpfade sind also
**Plugins → <Plugin> → <Funktion>**, z. B. **Plugins → Compare → Ignore Case**. Windows-DLL-Plugins laufen nicht — keine Win32-Emulation;
die ABI spiegelt die originalen Plugin-Formen für neu gebaute Bundles. `--plugintest` kompiliert ein
Wegwerf-Plugin zur Laufzeit und prüft Laden/Aufruf/Notification durchgängig.
Das mitgelieferte Pretty-XML-Plugin (`plugins/prettyxml/PrettyXMLPlugin.cpp`)
formatiert oder kompaktiert das aktuelle Dokument mit einem kleinen,
quote-sensitiven XML-Tokenizer/Tree-Renderer (Lesen/Ersetzen per
SCI_GETTEXT/SCI_SETTEXT); `--prettyxmltest` lädt das gebaute Bundle und
prüft die exakte Ausgabe. Das mitgelieferte JSON-Tools-Plugin (`plugins/json/JSONToolsPlugin.mm`, ObjC++ für sein Ergebnisfenster) parst strikt nach RFC 8259 in ein DOM, das Zahlen-/String-Tokens unverändert erhält, und rendert danach Format (2-Space)/Minify/Sort Keys; es arbeitet auf der Selektion, sonst auf dem ganzen Dokument, und Validate meldet `Zeile:Spalte` sowie markiert das fehlerhafte Zeichen. `--jsontooltest` lädt das gebaute Bundle und prüft exakte Ausgaben plus unveränderten Text bei Validierung. Das mitgelieferte Markdown-Preview-Plugin (`plugins/markdown/MarkdownPreviewPlugin.mm`) konvertiert Markdown mit einem eigenen Parser zu HTML (exportierter Kern `MdPreviewHtml` für Tests), zeigt es in einem WKWebView und aktualisiert entprellt aus `beNotified` (SCN_MODIFIED/NPPN_FILEOPENED) solange es offen ist, jeweils für den fokussierten Editor per NPPM_GETCURRENTSCINTILLA/NPPM_GETCURRENTFILE; `--markdownpreviewtest` prüft den Konverter und schaltet das Fenster kopflos um. Das mitgelieferte CSV-Viewer-Plugin (`plugins/csv/CsvViewerPlugin.mm`) parst getrennten Text mit einer quote-bewussten State Machine (exportierter Kern `CsvPreviewText` mit TSV-normalisierter Ausgabe), erkennt den Trenner automatisch, zeigt Zeilen in einem NSTableView (erste Zeile als Köpfe) mit demselben entprellten `beNotified`-Live-Refresh und richtet Spalten als Text aus; `--csvviewertest` prüft Parsen/Ausrichtung und schaltet das Fenster um. Das mitgelieferte SQL-Formatter-Plugin (`plugins/sql/SqlFormatterPlugin.mm`) tokenisiert SQL (Strings, zitierte Bezeichner und Kommentare bleiben wortgetreu erhalten) und rendert danach ein Klausel-pro-Zeile-Layout mit Keyword-Großschreibung oder schreibt nur die Keywords groß; Kerne als `SqlFormatText`/`SqlUppercaseKeywords` exportiert, geprüft per `--sqlformatertest`. Das mitgelieferte Hex-Viewer-Plugin (`plugins/hex/HexViewerPlugin.mm`) hält einen eigenen NSMutableData-Puffer (unabhängig von den Texteditoren), rendert Offset-/16-Hex-/ASCII-Zeilen in einem NSTableView mit editierbaren Hex-Zellen und speichert über Open-/Save-Panels; seine Byte-Helfer sind exportiert (`HexParseByte`, `HexDumpRow`, `HexApplyEdit`) und per `--hexviewertest` geprüft. Das mitgelieferte Color-Picker-Plugin (`plugins/color/ColorPickerPlugin.mm`) scannt den fokussierten Editor nach Hex-/rgb()-/rgba()-/hsl()-/hsla()-Tokens (exportierter Kern `ColorParseToken`/`ColorScanText`), listet sie in einer Tabelle mit Farbflächen und Klick-zum-Springen und fügt Farben aus dem macOS-NSColorPanel als Hex an der Einfügemarke ein (live ersetzend im verfolgten Einfügebereich); geprüft per `--colorpickertest`. Das mitgelieferte Text-Tools-Plugin (`plugins/texttools/TextToolsPlugin.cpp`) bietet Zeilen-/Text-Transformationen (Dedup, Verbinden, Umbrechen, Slugify mit Transliteration, Case-Umwandlung mit akronymbewusster Worttrennung) auf Selektion oder Dokument; Kerne als `Text*`-Funktionen exportiert, geprüft per `--texttoolstest`. Das mitgelieferte TODO-Scanner-Plugin (`plugins/todo/TodoScannerPlugin.mm`) scannt alle offenen Editoren per NPPM_GETEDITORTEXT/NPPM_GETEDITORNAME (exportierter Kern `TodoScanText`), listet Treffer in einer Tabelle mit entprelltem Live-Rescan und springt per Host-Call `NPPM_GOTOEDITOR` (kombinierter Index + 1-basierte Zeile, Tabwechsel + Caret); geprüft per `--todoscannertest`. Das mitgelieferte HTML-Preview-Plugin (`plugins/html/HtmlPreviewPlugin.mm`) teilt die Entprell-/Live-Refresh-Struktur der Markdown-Vorschau, lädt das Editor-HTML aber unverändert (Fragmente gewrappt via exportiertem `HtmlWrapPage`) in einen WKWebView mit deaktiviertem JavaScript und dem Dateiordner als Basis-URL; geprüft per `--htmlpreviewtest`. Das mitgelieferte Generators-Plugin (`plugins/generators/GeneratorsPlugin.mm`) erzeugt UUID v4/Passwörter/Lorem/Hex aus `arc4random_buf` (Kerne als `Gen*` exportiert) in einem kleinen Optionsfenster und fügt an der Einfügemarke des fokussierten Editors ein; geprüft per `--generatorstest`. Das mitgelieferte Regex-Tester-Plugin (`plugins/regex/RegexTesterPlugin.mm`) führt NSRegularExpression (ICU) über den Text des fokussierten Editors aus (exportierter Kern `RegexTestMatches`/`RegexLastError`), folgt Editor-Änderungen live bei offenem Fenster und listet Treffer mit Capture-Gruppen; geprüft per `--regexviewertest`. Das mitgelieferte Image-Preview-Plugin (`plugins/image/ImagePreviewPlugin.mm`) zeigt die Bilddatei des fokussierten Editors in einer NSImageView (Zoom Fit/50/100/200 %, scrollbar) mit entprelltem Live-Refresh und Open…-Override; sein Magic-Byte-Format-Probe und der PNG-/GIF-/JPEG-Größenleser sind exportiert (`ImageProbe`/`ImageDimensions`), geprüft per `--imagepreviewtest`. Das mitgelieferte Outline-Plugin (`plugins/outline/OutlinePlugin.mm`) scannt den fokussierten Editor nach Markdown-ATX-/Setext- und HTML-Überschriften (exportierter Kern `OutlineScanText`, Fenced-Code-aware), listet sie mit entprelltem Live-Rescan und springt per `NPPM_GETCURRENTEDITORINDEX` + `NPPM_GOTOEDITOR`; geprüft per `--outlinetest`. Das mitgelieferte Compare-Plugin
(`plugins/compare/ComparePlugin.mm`, ObjC++ gegen Cocoa) spiegelt das: Es
berechnet Zeilen-Diffs (Präfix/Suffix-Trim + LCS-Backtracking mit
Positions-Fallback für sehr große Mittelstücke) als Unified-Diff-Hunks mit
3 Kontextzeilen, rendert sie Meld-artig in drei synchronisierten Bereichen (linke Datei,
Marker-Spalte, rechte Datei) in einem scrollbareren Fenster mit
Hintergrundfarben pro Zeile und Inline-Hervorhebung geänderter Stellen
und exportiert außerdem die
Buffer-Entry-Points `CompareFormatTwoFiles`/`CompareFormatFiles`;
`--compareplugintest` prüft Registrierung plus exakte Kernausgabe für
Vergleiche mit zwei und drei Dateien.

### FTP/FTPS/SFTP
- **FTP/FTPS:** Übertragung über `/usr/bin/curl` (`RunProcessAsync`).
- **SFTP:** echte Implementierung über OpenSSH `/usr/bin/sftp` (unabhängig vom
  curl-Build) mit Batch-Kommandos auf stdin (`RunProcessWithInputAsync`),
  `-b -`, `-P`, `-i`/`IdentitiesOnly` für optionale Schlüsseldatei
  (`ftp.identityFile`), `StrictHostKeyChecking=accept-new` (bzw. `=yes` bei Preference `ftp.strictHostKeyChecking`), `BatchMode=yes` ohne
  Passwort. `RunProcessWithInputAsync` schreibt stdin auf einer eigenen Queue
  und liest stdout/stderr parallel auf einer anderen Queue, damit große Batches
  oder Ausgaben die Pipe-Puffer nicht gegenseitig blockieren. Mit Passwort wird
  ein temporäres `SSH_ASKPASS`-Skript (0700) plus
  `SSH_ASKPASS_REQUIRE=force` und `NPP_SFTP_PASSWORD` genutzt und danach
  gelöscht. `SFTPBatchUpload` legt Elternverzeichnisse per `-mkdir` an,
  `SFTPBatchDownload`/`SFTPBatchList` für Download/Test; Datei- und
  Verzeichnisnamen mit CR/LF werden vor dem Batchbau abgelehnt, `SFTPQuote`
  entfernt Zeilenumbrüche zusätzlich.
- Zugangsdaten werden als temporäre curl-Config (0600) geschrieben und gelöscht;
  Passwörter liegen in `~/Library/Application Support/NppMac/ftp-credentials.json`
  (0600). Reine Hilfsfunktionen (URL-/Pfadkodierung, Config-Escaping,
  SFTP-Argumente/Batch-Skripte) sind statisch und einzeln testbar.

### Multi-Window
Jedes Fenster ist eine eigene Prozessinstanz. `newWindow:`/`openInNewWindow:`
starten `/usr/bin/open -n <bundle> --args --new-window <dateien…>`. Instanzen
mit `--new-window` setzen `secondaryInstance = YES`: kein Session-Restore/-Save,
kein Recovery-Snapshot/Check, kein Schreiben der Recovery bei Beenden.
`application:openFiles:` öffnet Finder-Dateien im aktuellen Fenster.

### Multi-Root-Workspace und Tab-Transfer
- `folderRoots` hält mehrere `FolderNode`-Wurzeln; `setWorkspaceRootPaths:`,
  `addWorkspaceRootPaths:` (Duplikate werden ignoriert), `removeWorkspaceRootPath:`
  und `restoreWorkspaceFromPrefs` (Prefs `workspace.paths` plus `workspace.path`
  als erste Wurzel). `workspaceRootPaths` wird von Go to File/Definition genutzt.
- Jede Instanz schreibt bei Start und Titeländerung einen privaten Eintrag
  (`0600` über `WritePrivateFileData`) nach
  `.../NppMac/windows/<instanceID>.json` (PID, ID, Fenstertitel, zufälliges
  Transfer-Token) und registriert einen `NSDistributedNotificationCenter`-Observer
  `local.notepadppmac.tabtransfer.<instanceID>`. Nachrichten ohne passendes Token
  werden ignoriert.
- „Tab in anderes Fenster verschieben…“ wählt eine lebende Instanz aus der
  Registry, schreibt eine JSON-Payload (`path`, `label`, `encoding`, `modified`,
  `text`) mit `0600` nach `.../NppMac/transfer/` und sendet Pfad plus Token.
  Der Empfänger akzeptiert nur Dateien, die `IsValidTransferPayloadPath`
  (innerhalb des Transfer-Verzeichnisses, `.json`, reguläre Datei per `lstat`,
  Eigentümer aktueller Benutzer, Modus `0600`) und
  `IsValidTransferPayloadDictionary` (Feldtypen) bestehen; nur solche Dateien
  werden nach dem Einlesen gelöscht. „Tab in neues Fenster verschieben“ startet
  eine neue Instanz mit `--new-window --transfer-payload <datei>`; die neuen
  Fenster/Transfer-Verzeichnisse werden mit `0700` angelegt.
- Test-Overrides: `gWindowRegistryDirOverride`, `gTabTransferDirOverride`;
  Regressionen in `--transfertest`.

### Debugger und Tasks
- `DapClient` spricht über stdio mit `lldb-dap` bzw. `python3 -m debugpy.adapter`.
  Rust: Cargo-Projekte über `cargo build` + `cargo metadata`, Einzeldateien über
  `rustc -g`. Pause sendet `threads` + `pause`, Restart startet die letzte Datei.
  `handleDapResponse:`/`handleDapEvent:` prüfen alle Array-Elemente und Felder
  (Dictionaries, `NSNumber`, `NSString`) und normalisieren Frames/Variablen,
  bevor UI-Helfer sie verwenden; fehlerhafte Adapterdaten werden ignoriert.
- Tasks: JSONC-Parser akzeptiert VS-Code- und Zed-Dateien; `runTaskDictionary:`
  startet `/usr/bin/env <command> args…` mit `ZED_*`-Umgebungsvariablen; die
  Ausgabe wird über `NSFileHandle`-Reader auf die Main-Queue dispatcht.
  Auto-Task-Erkennung für Cargo/npm/Make/CMake/Go; Shell-Auto-Tasks übergeben
  Datei-/Verzeichnispfade als Positionsparameter an `/bin/sh -c` statt sie in den
  Skripttext einzusetzen.

### Sitzungen, Recovery, Autosave
- Session-Prefs: `session.leftPaths/leftEncodings/leftSelected/rightPaths/…`.
  `NormalizeSessionDictionary` filtert Pfade auf nicht-leere `NSString` und
  Encodings/Auswahlwerte auf `NSNumber` (Defaults UTF-8/0), bevor
  `restoreSessionIfAvailable` oder benannte Sitzungen sie verwenden.
- Benannte Sessions: `<App Support>/NppMac/sessions/<name>.json`.
- Recovery: `recovery/` (`0700`) mit `manifest.json` + `buf_<n>.txt` (alle
  `0600` über `WritePrivateFileData`), `gRecoveryDirOverride` für Tests;
  `restoreRecoveryManifest:` akzeptiert nur `buffer`-Namen im Schema
  `buf_<Ziffern>.txt` und liest `side`/`encoding` nur als `NSNumber` (sonst
  sichere Defaults links/UTF-8); ungültige Einträge werden übersprungen.
  `applicationWillTerminate` löscht das Verzeichnis nach sauberem Beenden (nur
  Hauptinstanz).
- `autoSaveTick:` (5 s) prüft externe Änderungen und schreibt Recovery
  (max. alle 8 s) und optional Auto-Save (30 s).

## Erweitern

### Neuen Lexer hinzufügen
1. Lexilla-Modul muss in `src/lexilla` vorhanden sein; Modulnamen z. B.
   über `LexerModule lm…(…, "name", …)` in `lexers/Lex*.cxx` prüfen.
2. Eintrag `@[@"Anzeigename", @"lexername"]` in `LanguageTable()`.
3. Endung(en) in der `map` von `LanguageTitleForPath()` ergänzen.
4. Optional Keywords in `ApplyLanguageKeywords()` hinterlegen (Gruppe 0, ggf.
   weitere Gruppen).
5. Optional Farben in `ApplyLexerThemeColors()` mit den `SCE_*`-Konstanten aus
   `SciLexer.h` ergänzen (Kommentar, Keyword, Zahl, String, Operator).
6. Test in `RunParityTest()` (Titel/Lexername/`CreateLexer`) und ggf.
   Style-Prüfung erweitern.

### UDL
`UdlLexer` liest Properties (`udl.lineComment`, `udl.lineComment2`,
`udl.blockOpen/Close`, `udl.stringOpen/Close`, `udl.stringOpen2/Close2`,
`udl.operators`, `udl.caseIgnore`) und vier Keyword-Listen. Styles 80–90:
Kommentar, Zeilenkommentar, KW1–KW4, Zahl, String1, Operator, String2,
Zeilenkommentar2. `ApplyUdlToView` überträgt ein Dictionary aus den Prefs
(`udl.languages`). `ApplyThemeColors` färbt die UDL-Styles; `ApplyAppearance`
setzt Fettdruck für KW1–KW4. Folding (`UdlLexer::Fold`, gesteuert über
`udl.foldIndent`/`udl.foldComments`) berechnet Ebenen aus Einrückung (4 Spalten
pro Tab) und faltet mehrzeilige Blockkommentare. `UdlToXMLString`/
`UdlFromXMLData` serialisieren/parsen das UDL-Dictionary als XML (`<UserLang>`
mit `<Global>`, `<Comments>`, `<Strings>`, `<Operators>`, `<KeywordLists>`);
der Dialog bietet Import/Export als `.udl.xml`.

### Theme
`ThemeColors`-Feld. `ThemeForName` liefert die 12 integrierten Paletten
(`MakeBuiltinTheme`: Light, GitHub Light, Solarized Light, Gruvbox Light, Dark,
Solarized Dark, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo Night);
für andere Namen liest es `<Name>.theme` mit Schlüsseln wie `bg`, `fg`,
`comment`, `keyword`, `number`, `string`, `operator`, `preproc`, `caret`,
`selBack` aus `~/Library/Application Support/NppMac/themes/`.
`AvailableThemeNames` listet die integrierten und gefundenen `.theme`-Dateien
für das Theme-Menü und die Einstellungen.

### Einstellungen importieren/exportieren
`SettingsExportPayload` erzeugt `{format:"notepadpp-mac-settings", schema:1,
appVersion, exportedAt, settings:{…}}`; `IsImportableSettingKey` erlaubt nur
Präfixe `editor.`, `ui.`, `workspace.`, `ftp.`, `debug.`, `shortcut.`, `macro.`,
`spell.`, `update.` sowie `udl.languages` und `find.history` (keine Session-,
Recents- oder Fenster-Keys). `ParseSettingsData` prüft Typen/JSON-Sicherheit,
`ApplySettingsDictionary` schreibt die Werte; `importSettings:`/`exportSettings:`
nutzen `NSOpenPanel`/`NSSavePanel` und wenden Änderungen per `applyPrefsLive`,
`buildMenus` und `applyShortcutOverridesToMenu` sofort an.

### Neues Preference-Feld
1. Key z. B. `editor.foo` in `Prefs()` lesen (`PrefBool`/`PrefFontSize`-Muster).
2. Checkbox/Slider in `showPreferences:` anlegen, Tag vergeben.
3. In `synchronizePrefControls` Zustand setzen, im Action-Handler speichern und
   `applyPrefsLive` aufrufen.

### Neue Aktion mit Kürzel
1. Action-Methode im `AppDelegate`.
2. Menüpunkt mit `menuItemWithTitle:action:keyEquivalent:target:self`.
3. Optional Eintrag in der Shortcut-Registry (`add(@"Titel", @"selector:", @"taste", mods)`)
   in `RunShortcutTest`-Nähe; Tastaturkürzel werden über
   `applyShortcutOverridesToMenu` angewandt.
4. Menü-/Locale-/Shortcut-Tests prüfen.

## Testing

Siehe [TESTS.md](TESTS.md). Konventionen:
- `scripts/test.sh` führt aktuell 75 Headless-Tests aus (inklusive
  `--debugpausetest` und Git/FTP/SFTP, sofern `sshd` vorhanden);
  `--guitest` läuft nur mit `RUN_GUI_TESTS=1`.
- Jede `Run*Test()`-Funktion gibt `ok=1`/`ok=0` aus und liefert 0/1 als
  Exit-Code; `main()` dispatcht vor `[NSApplication sharedApplication]` bzw.
  `[app run]`.
- Tests, die Preferences/Session-Keys verändern, sichern und restaurieren sie.
- Temporäre Dateien unter `NSTemporaryDirectory()` mit Präfix `nppmac-`.
- Git-Tests konfigurieren `user.email`/`user.name` lokal; FTP-Tests nutzen
  `gFTPCredentialsOverride` und räumen auf.
- UI-nahe Logik wird über echte `AppDelegate`-Instanzen mit manuell gesetzten
  Tab-Views/Arrays getestet (kein sichtbares Fenster).

## Bekannte Fallstricke

- `SCI_SETCARETLINEBACK` erwartet die Farbe in `wParam`; Sichtbarkeit danach
  setzen.
- `LoadFileIntoViewEncoding` muss nach `SCI_CLEARUNDO` das Undo wieder
  aktivieren.
- `LexObjC::FoldObjCDoc` dereferenziert Keyword-Liste 3 bedingungslos;
  `WordList::WordAt(0)` stürzt bei leerer Liste ab. `ApplyLanguageKeywords` hält
  für „Objective-C“ deshalb Objective-C-Direktiven in Liste 3 (und Qualifier in
  Liste 4); diese Listen dürfen nicht geleert werden.
- Strings mit Nicht-ASCII in C++-Quelltexten über explizite UTF-8-Bytes oder
  `L()`/`NSString` lösen.
- Session-/Preference-Schlüssel müssen in Tests gesichert werden.
- Tests mit Argumenten benötigen die Reihenfolge aus `main()` (z. B.
  `--findtest <in> <out> <search> <replace>`).
- Der Tab-Drag-Monitor nutzt `NSEvent`-Koordinaten und den sichtbaren
  Tab-Bereich; bei Layoutänderungen an `NSTabView` prüfen.
- Zusätzliche Instanzen dürfen niemals Session/Recovery der Hauptinstanz
  überschreiben (`secondaryInstance`).

## Release, Updates und GUI-Tests

### Paketierung (`scripts/package.sh`)
- Baut über `build.sh`, kopiert das Bundle in eine Stage, signiert ad-hoc oder
  mit `CODESIGN_IDENTITY` (Hardened Runtime, Timestamp).
- Mit `NOTARY_PROFILE` (aus `xcrun notarytool store-credentials`) wird ein
  temporäres ZIP eingereicht, `--wait` abgewartet, das Ticket gestapelt und
  validiert.
- Erzeugt `dist/Notepad++-<Version>.zip`, `.dmg` (mit `/Applications`-Link)
  und `dist/SHA256SUMS.txt`. `SKIP_BUILD=1` nutzt das vorhandene Bundle.
- Version kommt aus `app/Info.plist` (`CFBundleShortVersionString`, aktuell
  0.4.0).

### Update-Prüfung
- `CurrentAppVersion()` liest die Bundle-Version;
  `VersionComponents`/`IsVersionNewer` vergleichen numerisch;
  `ParseUpdateManifest` validiert `{version, url, notes}`.
- Quelle: Preference `update.feedURL`, sonst `NPPMacUpdateFeedURL` aus
  Info.plist. Feed- und Paket-URLs müssen `https://` verwenden
  (`UpdateURLIsAllowed`); curl läuft mit `--proto =https --proto-redir =https`.
  Für `--updatetest` erlaubt `gAllowFileUpdateURLs` zusätzlich `file://`.
- Das Manifest muss `version`, `url` und ein gültiges `sha256` (64 Hex-Zeichen)
  enthalten (`ParseUpdateManifest`). Nach dem Download prüft
  `VerifyUpdateFileSHA256` die Datei; bei Abweichung wird sie gelöscht und eine
  Fehlermeldung angezeigt.
- „Hilfe → Nach Updates suchen…“ lädt ein neueres Paket nach `~/Downloads` und
  zeigt es im Finder; kein automatisches Selbst-Ersetzen.

### Automatisierter GUI-Smoke-Test (`--guitest <file1> <file2>`)
- `main()` ruft `RunGuiSmokeTest`; dieses erzeugt eine echte `NSApplication` und
  ruft `applicationDidFinishLaunching:` auf einem `AppDelegate` auf.
- `didFinishLaunching` ignoriert Argumente mit `--`-Präfix; `--guitest` setzt
  `secondaryInstance`, damit weder Session noch Recovery berührt werden;
  `gRecoveryDirOverride` zeigt auf ein leeres Temp-Verzeichnis.
- Geprüft werden: sichtbares Fenster mit zwei Dateien (links/rechts, Compare,
  Buttons), Zuklappen des rechten Bereichs, Wiederöffnen mit Compare, Horizontal
  Split an/aus, sichtbare Druckvorschau mit Text.
- Voraussetzung: laufende macOS-GUI-Session (kein reines SSH/CI ohne Window
  Server). Das Fenster erscheint kurz.

## Phasenstand

- Phasen 0, 1, 2a, 2b, 3 und 4 sind abgeschlossen (Stand 0.4.0).
- Verbleibende Detailgrenzen: siehe README/Anwenderhandbuch (nur zwei
  Editorbereiche).

## Speicher- und Thread-Sicherheit (Leitlinien)
- `scripts/build.sh` exportiert `MACOSX_DEPLOYMENT_TARGET=12.0`; dadurch baut auch die Lexilla-Makefile (ohne eigenes `-mmacosx-version-min`) für macOS 12.0, und eine Stamp-Datei erzwingt einen sauberen Lexilla-Rebuild bei geändertem Target.
- `ScintillaView.delegate` ist `unsafe_unretained`: Der `MacroRecorder` wird per
  `objc_setAssociatedObject` an den Editor gebunden und lebt so lange wie der
  Editor (`app/main.mm`, `addEditorToTabView:...`). Ein separates Retain-Array
  existiert nicht; `forgetEditorBookkeeping:` räumt Caches, Observer und starke
  Sonderreferenzen beim Schließen eines Tabs auf.
- `NSTask.terminationHandler` läuft auf einer Hintergrund-Queue: Bei Tasks wird
  die Startzeit als unveränderliches `NSDate` auf dem Main-Thread gekapselt und
  im Block verwendet, nicht die nicht-atomare Property gelesen.
- `SCI_SETTEXT` erwartet einen NUL-terminierten String (`strlen` in Scintilla):
  `LoadFileIntoViewWithEncoding` übergibt deshalb `std::string::c_str()`, nie
  rohe `NSData.bytes`.
- `DetectEncodingID` verwendet den uchardet-Charset-Zeiger nur vor
  `uchardet_delete`; unbekannte Charsets fallen auf UTF-8/Windows-1252 zurück.
- `RunProcessWithInputAsync` schreibt stdin auf einer eigenen Queue, während
  stdout/stderr auf einer anderen Queue gelesen werden (kein Pipe-Deadlock bei
  großen Batches/Ausgaben).
- Sensible Dateien (FTP-Zugangsdaten, Transfer-Payloads, Registry,
  Recovery-Snapshots) werden mit `open(..., 0600)`/`createFileAtPath:attributes:`
  direkt privat angelegt; `WritePrivateFileData` erzwingt `fchmod(0600)` auch bei
  bestehenden Dateien. Transfer-/Registry-/Recovery-Verzeichnisse werden mit
  `0700` angelegt.
- `ExpandRunVariables` escaped Variablenwerte kontextabhängig (unquoted,
  doppelte/einfache Anführungszeichen); Auto-Tasks übergeben Pfade als
  Positionsparameter. So können Dateinamen oder markierter Text keine
  Shell-Befehle einschleusen.
- Recovery-Manifest (`buffer`, `side`, `encoding`), Session-Daten aus
  `NSUserDefaults` und DAP-Antworten werden vor der Verwendung typgeprüft und
  normalisiert; ungültige Einträge werden übersprungen oder auf sichere Defaults
  abgebildet.
- `NSTimer` (Clipboard, Auto-Save, Compare-Refresh) sind block-basiert mit
  `__weak`-Self und werden in `applicationWillTerminate:` invalidiert.
- Prozess-, Git-, FTP- und DAP-Ergebnisse werden vor UI-Zugriffen auf die
  Main-Queue dispatcht.

## Erweiterte Suche in Dateien

`SearchFilesEx`/`ReplaceInFilesEx` nehmen optional `extended` (Default `NO`).
Bei `extended && !isRegex` laufen `SearchFilesExtended`/`ReplaceInFilesExtended`:
`DecodeExtendedPattern` wandelt `\n \r \t \0 \\ \xHH \uHHHH` um; gesucht wird
literal über den gesamten Dateitext (auch mehrzeilig), optional Ignore-Case und
Whole-Word (`FifFindLiteral`). Treffer werden mit Zeilennummer und Vorschau der
Startzeile gemeldet; Ersetzen schreibt die Datei in ihrer erkannten Kodierung
zurück. Der Dialog „In Dateien suchen“ hat dafür eine Checkbox **Erweitert**.
