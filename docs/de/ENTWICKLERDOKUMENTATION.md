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
4. `app/main.mm` wird mit den statischen Bibliotheken und den Frameworks
   `Cocoa` und `QuartzCore` zum Bundle `build/Notepad++.app` gebündelt,
   `Info.plist` kopiert und ad-hoc signiert.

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
(`shouldShowRightPane` prüft `rightEditors.count > 0`). Beim Öffnen wählt
`nextOpenGoesToLeftWithPreferred:` den Bereich: erste Datei links, zweite
rechts, danach die explizit gewünschte Seite. `updatePaneVisibility` blendet den
rechten Bereich ein/aus, setzt die Compare-Buttons und layoutet den Split.
Sessions mit nur rechten Dateien werden durch `NormalizeSessionDictionary` nach
links migriert.

### Split-Layout
`resizeSubviewsWithOldSize:` und `layoutEditorSplitForVisible:` berücksichtigen
`editorSplit.vertical` (vertikal = nebeneinander, horizontal = übereinander) und
ausgeblendete Bereiche. `toggleHorizontalSplit:` setzt `horizontalSplit` und
speichert `editor.horizontalSplit`.

### Tabs
`addEditorToTabView:...` erzeugt Editor, wendet Sprache/Theme/Keywords an, lädt
die Datei, registriert den MacroRecorder und fügt das Tab ein.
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
HEAD-Blob leer, Label `(neue Datei)`).

### FTP/FTPS/SFTP
- **FTP/FTPS:** Übertragung über `/usr/bin/curl` (`RunProcessAsync`).
- **SFTP:** echte Implementierung über OpenSSH `/usr/bin/sftp` (unabhängig vom
  curl-Build) mit Batch-Kommandos auf stdin (`RunProcessWithInputAsync`),
  `-b -`, `-P`, `-i`/`IdentitiesOnly` für optionale Schlüsseldatei
  (`ftp.identityFile`), `StrictHostKeyChecking=accept-new` (bzw. `=yes` bei Preference `ftp.strictHostKeyChecking`), `BatchMode=yes` ohne
  Passwort. Mit Passwort wird ein temporäres `SSH_ASKPASS`-Skript (0700) plus
  `SSH_ASKPASS_REQUIRE=force` und `NPP_SFTP_PASSWORD` genutzt und danach
  gelöscht. `SFTPBatchUpload` legt Elternverzeichnisse per `-mkdir` an,
  `SFTPBatchDownload`/`SFTPBatchList` für Download/Test.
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

### Debugger und Tasks
- `DapClient` spricht über stdio mit `lldb-dap` bzw. `python3 -m debugpy.adapter`.
  Rust: Cargo-Projekte über `cargo build` + `cargo metadata`, Einzeldateien über
  `rustc -g`. Pause sendet `threads` + `pause`, Restart startet die letzte Datei.
- Tasks: JSONC-Parser akzeptiert VS-Code- und Zed-Dateien; `runTaskDictionary:`
  startet `/usr/bin/env <command> args…` mit `ZED_*`-Umgebungsvariablen und
  Ausgabe-Reader-Threats; Auto-Task-Erkennung für Cargo/npm/Make/CMake/Go.

### Sitzungen, Recovery, Autosave
- Session-Prefs: `session.leftPaths/leftEncodings/leftSelected/rightPaths/…`.
- Benannte Sessions: `<App Support>/NppMac/sessions/<name>.json`.
- Recovery: `recovery/manifest.json` + Bufferdateien, `gRecoveryDirOverride`
  für Tests; `applicationWillTerminate` löscht das Verzeichnis nach sauberem
  Beenden (nur Hauptinstanz).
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
`ThemeColors`-Feld; `ThemeForName`/`ParseThemeFile` lesen Schlüssel wie `bg`,
`fg`, `comment`, `keyword`, `number`, `string`, `operator`, `preproc`, `caret`,
`selBack` aus `~/Library/Application Support/NppMac/themes/<Name>.theme`.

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
- Strings mit Nicht-ASCII in C++-Quelltexten über explizite UTF-8-Bytes oder
  `L()`/`NSString` lösen.
- Session-/Preference-Schlüssel müssen in Tests gesichert werden.
- Tests mit Argumenten benötigen die Reihenfolge aus `main()` (z. B.
  `--findtest <in> <out> <search> <replace>`).
- Der Tab-Drag-Monitor nutzt `NSEvent`-Koordinaten und den sichtbaren
  Tab-Bereich; bei Layoutänderungen an `NSTabView` prüfen.
- Zusätzliche Instanzen dürfen niemals Session/Recovery der Hauptinstanz
  überschreiben (`secondaryInstance`).

## Release, Updates und GUI-Tests (Phase 3)

### Paketierung (`scripts/package.sh`)
- Baut über `build.sh`, kopiert das Bundle in eine Stage, signiert ad-hoc oder
  mit `CODESIGN_IDENTITY` (Hardened Runtime, Timestamp).
- Mit `NOTARY_PROFILE` (aus `xcrun notarytool store-credentials`) wird ein
  temporäres ZIP eingereicht, `--wait` abgewartet, das Ticket gestapelt und
  validiert.
- Erzeugt `dist/Notepad++-<Version>.zip`, `.dmg` (mit `/Applications`-Link)
  und `dist/SHA256SUMS.txt`. `SKIP_BUILD=1` nutzt das vorhandene Bundle.
- Version kommt aus `app/Info.plist` (`CFBundleShortVersionString`, aktuell
  0.3.0).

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

- Phasen 0, 1, 2a, 2b und 3 sind abgeschlossen (Stand 0.3.0).
- Verbleibende Detailgrenzen: siehe README/Anwenderhandbuch (nur zwei
  Editorbereiche).

## Speicher- und Thread-Sicherheit (Leitlinien)
- `ScintillaView.delegate` ist `unsafe_unretained`: Der `MacroRecorder` wird per
  `objc_setAssociatedObject` an den Editor gebunden und lebt so lange wie der
  Editor (`app/main.mm`, `addEditorToTabView:...`).
- `NSTask.terminationHandler` läuft auf einer Hintergrund-Queue: Bei Tasks wird
  die Startzeit als unveränderliches `NSDate` auf dem Main-Thread gekapselt und
  im Block verwendet, nicht die nicht-atomare Property gelesen.
- Sensible Dateien (FTP-Zugangsdaten, Transfer-Payloads, Registry) werden mit `open(..., 0600)`/`createFileAtPath:attributes:` direkt privat angelegt; `WritePrivateFileData` erzwingt `fchmod(0600)` auch bei bestehenden Dateien.
- `NSTimer` (Clipboard, Auto-Save, Compare-Refresh) sind block-basiert mit
  `__weak`-Self und werden in `applicationWillTerminate:` invalidiert.
- Prozess- und Git/FTP-Ergebnisse werden vor UI-Zugriffen auf die Main-Queue
  dispatcht.

## Erweiterte Suche in Dateien

`SearchFilesEx`/`ReplaceInFilesEx` nehmen optional `extended` (Default `NO`).
Bei `extended && !isRegex` laufen `SearchFilesExtended`/`ReplaceInFilesExtended`:
`DecodeExtendedPattern` wandelt `\n \r \t \0 \\ \xHH \uHHHH` um; gesucht wird
literal über den gesamten Dateitext (auch mehrzeilig), optional Ignore-Case und
Whole-Word (`FifFindLiteral`). Treffer werden mit Zeilennummer und Vorschau der
Startzeile gemeldet; Ersetzen schreibt die Datei in ihrer erkannten Kodierung
zurück. Der Dialog „In Dateien suchen“ hat dafür eine Checkbox **Erweitert**.
