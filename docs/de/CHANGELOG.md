# Änderungsübersicht (Meilensteine)

## Phase 5 – Version 0.5.0 (aktuell)
- Version 0.5.0 in `Info.plist` (`CFBundleShortVersionString` 0.5.0, `CFBundleVersion` 5); Release-Tag `v0.5.0`, Pakete `Notepad++-0.5.0.zip/.dmg`.
- Mitgeliefertes **Outline**-Plugin (`plugins/outline/`): **Toggle Outline** unter **Plugins → Outline** — Überschriftenliste des fokussierten Editors (Markdown-ATX/Setext außerhalb von Fenced Code plus HTML-`<h1>`–`<h6>`) mit Live-Rescan und Klick-zum-Springen per `NPPM_GOTOEDITOR`; neuer Host-Call `NPPM_GETCURRENTEDITORINDEX`; Scan-Kern als `OutlineScanText` exportiert, geprüft per `--outlinetest`.
- Mitgeliefertes **Image-Preview**-Plugin (`plugins/image/`): **Toggle Image Preview** unter **Plugins → ImagePreview** — zeigt das Bild des fokussierten Editors in einem scrollbareren Fenster (Zoom Fit/50 %/100 %/200 %, Maße in der Statuszeile), folgt Dateiwechseln/-änderungen live (entprellt), mit Open-Image…-Override; Format-/Größenhelfer als `ImageProbe`/`ImageDimensions` exportiert, geprüft per `--imagepreviewtest`.
- Mitgeliefertes **Regex-Tester**-Plugin (`plugins/regex/`): **Toggle Regex Tester** unter **Plugins → RegexTester** — ICU-Regex (NSRegularExpression) gegen den Text des fokussierten Editors mit optionalem Live-Following, i/m/s-Flags, Trefferliste mit Capture-Gruppen und Inline-Fehleranzeige; Kern als `RegexTestMatches`/`RegexLastError` exportiert, geprüft per `--regexviewertest`.
- Mitgeliefertes **Generators**-Plugin (`plugins/generators/`): **Toggle Generators** / **Insert UUID** unter **Plugins → Generators** — UUID v4, Passwörter (Länge/Zeichensatz-Optionen), Lorem ipsum und Zufalls-Hex aus `arc4random_buf`, eingefügt an der Einfügemarke mit Selektionsersatz; Kerne als `Gen*` exportiert, geprüft per `--generatorstest`.
- Mitgeliefertes **HTML-Preview**-Plugin (`plugins/html/`): **Toggle Preview** unter **Plugins → HtmlPreview** rendert das HTML des fokussierten Editors in einem WKWebView (JavaScript deaktiviert, relative Ressourcen über den Dateiordner) mit entprellten Live-Updates; Fragmente erhalten eine minimale Seitenschale (`HtmlWrapPage`), geprüft per `--htmlpreviewtest`.
- Mitgeliefertes **TODO-Scanner**-Plugin (`plugins/todo/`): **Scan for TODOs** unter **Plugins → TodoScanner** listet TODO-/FIXME-/HACK-/XXX-Marker über alle offenen Editoren (Tag, Datei, Zeile, Text) mit Live-Rescan bei offenem Fenster; ein Klick auf eine Zeile springt zur Fundstelle. Scan-Kern als `TodoScanText` exportiert, geprüft per `--todoscannertest`.
- Plugin-API: Host-Call `NPPM_GOTOEDITOR` (kombinierter Editor-Index + 1-basierte Zeile; aktiviert den Tab und setzt die Einfügemarke dorthin) — genutzt vom Klick-zum-Springen des TODO-Scanners und für alle Plugins verfügbar.
- Mitgelieferte Plugins werden jetzt beim Laden auch in `~/Library/Application Support/NppMac/plugins` installiert (aus dem Bundle kopiert, wenn fehlend/geändert, per Dateiname dedupliziert, sodass nichts doppelt geladen wird).

## Phase 4 – Version 0.4.0
- Version 0.4.0 in `Info.plist` (`CFBundleVersion` 4).
- Natives Plugin-System: Mach-O-`.dylib`-Bundles nach der Notepad++-ABI in `app/NppPlugin.h` (`setInfo`/`getFuncs`/`beNotified`, `sendMessage` für SCI_*/NPPM_*) werden aus `Contents/PlugIns` und `~/Library/Application Support/NppMac/plugins` geladen, im neuen **Plugins**-Menü registriert — die Funktionen jedes Plugins gruppiert in einem nach dem Bundle benannten Untermenü (`Compare.dylib` → **Plugins → Compare → …**, `PrettyXML.dylib` → **Plugins → PrettyXML → …**) — und über Editor-Ereignisse benachrichtigt. Windows-DLL-Plugins müssen neu gebaut werden — keine Win32-Emulation. `--plugintest` prüft Laden/Aufruf/Notification durchgängig.
- Mitgeliefertes **Pretty-XML**-Plugin (`plugins/prettyxml/`): **Pretty XML** rückt das aktuelle XML-Dokument ein (quote-sensitiver Formatter; Elemente mit nur Text bleiben inline), **Compact XML** entfernt die Einrückung wieder; geprüft per `--prettyxmltest`.
- Mitgeliefertes **Compare**-Plugin (`plugins/compare/`): **Compare Files…** / **Compare Open Files** zeigen einen farbigen, scrollbareren Unified-Diff (rote Löschungen, grüne Hinzufügungen) für zwei oder mehr Dateien in einem eigenen Fenster; geprüft per `--compareplugintest`. Eine einzelne Datei bei **Compare Files…** wird jetzt gegen die aktuelle Editor-Datei verglichen statt still zu piepen, und zu wenige Dateien erklären sich per Dialog. Die Dateiauswahl erfolgt in einem eigenen Dialog mit expliziter Dateiliste (Add Files…/Remove; Compare ab zwei Dateien). Die Diff-Ansicht ist ein Meld-artiges Drei-Spalten-Layout (Datei 1 | Änderungsmarker | Datei 2) mit synchronisiertem Scrollen und Inline-Hervorhebung. Das frühere eingebaute Menü **Werkzeuge → Compare** wurde entfernt (ins Plugin migriert; **Compare Open Files** vergleicht jetzt live Editor-Puffer per `NPPM_GETEDITORTEXT`, mit migrierten Schaltern für Ignore Case/Whitespace/Empty Lines), und **Datei → Links öffnen…/Rechts öffnen…** wurden durch ein einziges **Öffnen…** ersetzt, das mehrere Dateien als Tabs öffnet. Das Öffnen mehrerer Dateien splittet nicht mehr in linke/rechte Bereiche und startet keinen Vergleich automatisch — Dateien öffnen als Tabs im gewünschten Bereich, und das Vergleichen bleibt beim Plugin (Git Diff vs. HEAD läuft bei geladenem Plugin ebenfalls über dessen Fenster).
- Mitgeliefertes **Text-Tools**-Plugin (`plugins/texttools/`): Remove Duplicate Lines, Join Lines, Wrap Lines (80), Slugify (Akzent-Transliteration) und die Umwandler snake_case/camelCase/PascalCase unter **Plugins → TextTools**, auf Selektion oder ganzes Dokument; Transformationen als `Text*`-Kerne exportiert, geprüft per `--texttoolstest`.
- Mitgeliefertes **Color-Picker**-Plugin (`plugins/color/`): **Insert Color…** / **Toggle Color Preview** unter **Plugins → ColorPicker** — macOS-Farbpanel, das Hex (#RRGGBB/#RRGGBBAA) an der Einfügemarke einfügt (live ersetzend beim Ziehen), und ein Vorschau-Raster aller Hex-/rgb()-/hsl()-Farben im Dokument mit Farbflächen und Klick-zum-Springen; Scanner als `ColorParseToken`/`ColorScanText` exportiert, geprüft per `--colorpickertest`.
- Mitgeliefertes **Hex-Viewer**-Plugin (`plugins/hex/`): **Toggle Hex Viewer** unter **Plugins → HexViewer** — Binäreditor-Fenster (Offset | 16 editierbare Hex-Bytes | ASCII, Open…/Save/Save As…, bis 64 MiB, Änderungsmarkierung); Byte-Helfer als `HexParseByte`/`HexDumpRow`/`HexApplyEdit` exportiert, geprüft per `--hexviewertest`.
- Mitgeliefertes **SQL-Formatter**-Plugin (`plugins/sql/`): **Format SQL** / **Uppercase Keywords** unter **Plugins → SqlFormatter** — tokenizerbasierter Formatter (Klausel-pro-Zeile-Layout, Subquery-/CASE-Einrückung, Operator-Abstände, Keyword-Großschreibung), der Strings, zitierte Bezeichner und Kommentare nie verändert; arbeitet auf Selektion oder ganzem Dokument; Kerne als `SqlFormatText`/`SqlUppercaseKeywords` exportiert, geprüft per `--sqlformatertest`.
- Mitgeliefertes **CSV-Viewer**-Plugin (`plugins/csv/`): **Toggle Table View** / **Align Columns** unter **Plugins → CsvViewer** — Rasterfenster (erste Zeile = Köpfe) mit Live-Updates via `beNotified`, RFC-4180-artiges Parsen zitierter Felder, Trenner-Autoerkennung (Komma/Semikolon/Tab/Pipe) und Text-Ausrichtung der Spalten; Parserkern als `CsvPreviewText` exportiert, geprüft per `--csvviewertest`.
- Mitgeliefertes **Markdown-Preview**-Plugin (`plugins/markdown/`): **Toggle Preview** unter **Plugins → MarkdownPreview** rendert das Markdown des fokussierten Editors in einem WKWebView-Fenster (Überschriften, Hervorhebung, Links/Bilder, Listen, Zitate, Fenced Code, Tabellen, Trennlinien; rohes HTML escaped) und aktualisiert live bei Bearbeitung (entprellt, via `beNotified`); relative Bilder lösen über den Dateiordner auf. Der Konverterkern ist als `MdPreviewHtml` exportiert und per `--markdownpreviewtest` geprüft.
- Mitgeliefertes **JSON-Tools**-Plugin (`plugins/json/`): **Format JSON** / **Minify JSON** / **Sort Keys & Format** / **Validate JSON** unter **Plugins → JSONTools** — strikter RFC-8259-Parser, der Zahlen-/String-Tokens unverändert erhält, auf Selektion oder ganzes Dokument arbeitet und Validierungsfehler als Zeile:Spalte meldet (fehlerhaftes Zeichen wird markiert); geprüft per `--jsontooltest`.
- Plugin-API-Erweiterungen: Notification `NPPN_FILECLOSED` (Dateipfad in `text`, schließende View in `nmhdr.hwndFrom`, via `beNotified` nachdem ein Datei-Editor seinen Bereich verlassen hat — symmetrisch zu `NPPN_FILEOPENED`) und Host-Call `NPPM_GETCURRENTFILE` (Pfad des fokussierten Editors direkt, ohne kombinierte Indexhantierung; geprüft per `--plugintest` `current=`/`closed=`).
- Entferntes mitgeliefertes **Hello**-Beispielplugin (`plugins/example/`); in `Contents/PlugIns` liegen nur noch die funktionalen Plugins PrettyXML und Compare (Plugin-Host und die Wegwerf-Plugin-Prüfung in `--plugintest` bleiben unverändert).
- Plugin-Menü-Gruppierung: Funktionen liegen nicht mehr flach in **Plugins** (wodurch Compare-Schalter wie **Ignore Case** wie eigene Plugins wirkten), sondern im Untermenü ihres Plugins (**Plugins → Compare → Ignore Case**, **Plugins → PrettyXML → Pretty XML**), benannt nach der Bundle-Datei ohne `.dylib`. `--plugintest` prüft die Gruppierung (`grouped=1`).
- CI-Fix: `scripts/build.sh` legt `src/lexilla/bin` vor dem Lexilla-Build an; in frischen Checkouts (GitHub Actions) fehlte das gitignorierte Verzeichnis und der Link-Schritt brach mit `lipo: ... No such file or directory` ab.
- Hilfe-Menü an Notepad++ angepasst: **Projekt-Homepage**, **Nach Updates suchen…** und **Neuerungen** (Reihenfolge per `--menutest` geprüft, `help=1`); „Über Notepad“ bleibt ausschließlich im App-Menü, die separate Tastenkürzel-Übersicht entfällt, die Zuordnung bleibt unter Einstellungen → Tastenkürzel-Zuordnung.
- App-Icon integriert: `assets/icons/notepad.png` wird beim Build per `sips`/`iconutil` zu `AppIcon.icns`, liegt im Bundle unter `Contents/Resources`, ist über `CFBundleIconFile` in `Info.plist` registriert und wird zur Laufzeit als Dock-Icon gesetzt (`--menutest` prüft `icon=1`).
- Tools-Menü erweitert: Hash-Untermenüs MD5/SHA-1/SHA-256/SHA-512 (Auswahl, Dokument, Datei), URL Encode/Decode, Base64 Encode/Decode, ASCII → HEX, HEX → ASCII, IPv4 (Integer/HEX), IPv6 (Lang-/Kurzform) und Color (HEX → RGB, RGB → HEX); reine Konvertierungshelfer sind in `--menutest` getestet.
- Einstellungen-Menü um **Einstellungen importieren…** und **Einstellungen exportieren…** erweitert (JSON-Backup mit Formatkennung, Version und erlaubten Schlüsseln; Session/Recents/Fensterpositionen ausgenommen); Import validiert, fragt nach und wendet Menüs/Theme/Editoren sofort an.
- Kompakte SF-Symbol-Icon-Leiste unter der Titelleiste (Neu, Öffnen, Speichern, Alle speichern, Undo/Redo, Ausschneiden/Kopieren/Einfügen, Suchen/Ersetzen, Zoom, AA/Einstellungen); die frühere Text-/Compare-Leiste ist entfernt.
- Suchen/Ersetzen als schwebendes Panel unter **Suchen → Suchen…** (⌘F) / **Ersetzen…** (⌥⌘F); Compare vollständig unter **Werkzeuge → Compare**.
- **Git**-Untermenü unter Werkzeuge (oberhalb von FTP) mit Show Git Panel (⌥⌘G), Refresh, Stage/Unstage Active File, Stage/Unstage All, Commit… und Clone Repository…; Git-Panel mit Status/Branch.
- 12 integrierte Themes (neu: GitHub Light, Solarized Light, Gruvbox Light, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo Night).
- Fenster: automatisches macOS-Window-Tabbing deaktiviert; Clipboard History und andere Hilfsfenster öffnen eigenständig.
- Gleiche Datei kann zusätzlich im anderen Bereich geöffnet werden; Objective-C-Absturz beim Öffnen von `.m`/`.mm`-Dateien behoben; Build ohne Warnungen in `app/main.mm` (NUL-terminiertes `SCI_SETTEXT`, Lexilla-Deployment-Target 12.0, lokale Pragma-Ausnahmen für beabsichtigte Literal-Verkettung und MD5-Checksumme).
- Sicherheits- und Robustheitsfixes: uchardet-Use-after-free, Shell-Escaping im Run-Dialog, Pipe-Deadlock, private Recovery-Snapshots, Recovery-/Session-/DAP-Eingabevalidierung, Tab-Transfer-Token.

## Phase 3 – Release-Vorbereitung (abgeschlossen)
- Version 0.3.0 in `Info.plist`.
- `scripts/package.sh`: baut, signiert (Developer ID oder ad-hoc), optional
  Notarization über `NOTARY_PROFILE`, erzeugt ZIP, DMG mit Applications-Verknüpfung
  und `SHA256SUMS.txt`.
- Einstellungen (Settings) liegen als Untermenü im App-Menü direkt unter
  „Über Notepad++“ (macOS-Konvention), nicht mehr als eigenes Hauptmenü.
- Compare liegt als Untermenü unter Werkzeuge (zusammen mit Git/FTP).
- Echtes SFTP über OpenSSH `/usr/bin/sftp` (Schlüssel- oder Passwort-Auth,
  Remote-Verzeichnisse, optionales SSH-Schlüsselfeld), unabhängig vom curl-Build.
- UDL-Folding (nach Einrückung und für Blockkommentare, im Dialog abschaltbar)
  sowie XML-Import/Export von UDL-Definitionen (`.udl.xml`).
- Multi-Root-Workspace (mehrere Wurzeln in der Ordner-Sidebar, persistiert als
  `workspace.paths`, Go to File/Definition über alle Wurzeln) und Tab-Transfer
  zwischen Fenstern per Distributed Notifications inkl. ungespeicherter Puffer.
- Tab-Drag: Ziehen im Tab-Bereich sortiert um; Ziehen in den anderen Bereich
  verschiebt das Tab horizontal dorthin (bei zugeklapptem rechten Bereich in die
  rechte Fensterhälfte); Ziehen auf ein anderes Notepad++-Fenster überträgt
  das Tab samt ungespeichertem Puffer.
- Debugger: `.vscode/launch.json` (JSONC) mit `configurations`,
  `program`/`args`/`cwd`/`stopOnEntry`, Typ `lldb`/`debugpy`/`python`,
  Variablen `${workspaceFolder}`, `${file}`, `${fileDirname}`,
  `${fileBasename}`, `${fileBasenameNoExtension}`, `${env:NAME}`; Auswahl per
  Dialog bei mehreren Konfigurationen.
- Erweiterte Suche (`\n`, `\t`, `\xHH`, `\uHHHH`) auch in „In Dateien suchen/
  ersetzen“ inkl. mehrzeiliger Muster, Ignore Case und Whole Word.
- Update-Prüfung unter Hilfe → Nach Updates suchen…: JSON-Manifest
  (`version`, `url`, `notes`) von `update.feedURL`/`NPPMacUpdateFeedURL`,
  Versionsvergleich, Download nach `~/Downloads`.
- Automatisierter GUI-Smoke-Test (`--guitest`): echtes Fenster, Compare,
  Zuklappen/Wiederöffnen, Horizontal Split, Druckvorschau.
- Tests `--updatetest`, `--guitest`; Dokumentation auf Deutsch und Englisch.
- Sicherheit SFTP-Hostkeys: Preference `ftp.strictHostKeyChecking` und Dialogoption „Strikte Host-Key-Prüfung (SFTP)“; Standard bleibt `accept-new` (TOFU), optional `StrictHostKeyChecking=yes`.
- Sicherheit SFTP: Datei-/Verzeichnisnamen mit CR/LF werden abgelehnt; `SFTPQuote` entfernt Zeilenumbrüche zusätzlich als Defense-in-Depth (keine injizierten Batch-Befehle).
- Sicherheit Dateirechte: FTP/SFTP-Passwortdatei und Window-Registry werden direkt mit Modus `0600` erzeugt/geschrieben (kein world-readable-Zwischenfenster, Modus wird auch bei bestehenden Dateien erzwungen); Transfer-/Registry-Verzeichnisse werden mit `0700` angelegt. Recovery-Snapshots (ungespeicherte Puffer und Manifest) werden ebenfalls mit `0600` in einem `0700`-Verzeichnis geschrieben; `--recoverytest` prüft die Rechte.
- Fenster: Automatisches macOS-Window-Tabbing ist deaktiviert; die Zwischenablage-Historie (und andere Hilfsfenster) öffnet als eigenständiges, zentriertes 460×420-Fenster statt als Tab im Editorfenster. `--guitest` prüft Fenstergröße und `NSWindowTabbingModeDisallowed`.
- Themes: neun weitere integrierte Paletten ergänzt – GitHub Light, Solarized Light, Gruvbox Light, Monokai, Dracula, Nord, One Dark, Gruvbox Dark und Tokyo Night (insgesamt 12); sichtbar im Theme-Menü, in den Einstellungen und per `editor.theme`, geprüft durch `--themetest`.
- Git-Menü neu: **Git**-Untermenü unter Werkzeuge oberhalb von FTP mit Show Git Panel (⌥⌘G), Refresh, Stage Active File, Unstage Active File, Stage All, Unstage All, Commit… und Clone Repository…. Das Git-Panel zeigt `git status --short --branch` und bietet Refresh/Stage All/Unstage All/Commit; Clone fragt URL und Zielordner ab und läuft asynchron im Ausgabefenster. `--gittest` prüft Stage/Unstage und Panel, `--menutest` Menü und Reihenfolge oberhalb von FTP.
- Text-Leiste durch Icon-Leiste ersetzt: Die Compare-Schaltflächen und die Find/Replace-Felder sind nicht mehr im Hauptfenster. Stattdessen gibt es eine kompakte Icon-Leiste (SF Symbols) unter der Titelleiste mit Neu, Öffnen, Speichern, Alle speichern | Rückgängig, Wiederherstellen, Ausschneiden, Kopieren, Einfügen | Suchen, Ersetzen | Zoom out, Zoomstufe (100 %, Klick setzt zurück), Zoom in und AA (Einstellungen). Alle Compare-Funktionen liegen unter Werkzeuge → Compare und werden per `validateMenuItem:` passend aktiviert/deaktiviert. Suchen/Ersetzen ist als schwebendes Panel unter Suchen → Suchen… (⌘F) bzw. Ersetzen… (⌥⌘F) verfügbar; Find Next/Previous, Replace und Replace All stehen ebenfalls im Suchen-Menü und funktionieren mit der letzten Suche auch bei geschlossenem Panel. `--menutest` und `--guitest` prüfen Menü, Panel und Icon-Leiste.
- Datei in beiden Bereichen: Eine bereits links geöffnete Datei kann über „Rechts öffnen…“ zusätzlich im rechten Bereich geöffnet werden, statt nur den linken Tab zu fokussieren; erneutes Öffnen im selben Bereich fokussiert weiterhin ohne Duplikat. `--twopanetest` prüft beides.
- Sicherheit Recovery-Manifest: Das `buffer`-Feld wird auf Typ (`NSString`) und exaktes Namensschema `buf_<Ziffern>.txt` geprüft; ungültige oder pfadartige Einträge werden übersprungen und nie gelesen. `side` und `encoding` werden ebenfalls nur als `NSNumber` gelesen (sonst sichere Defaults links bzw. UTF-8). `--recoverytest` deckt falsche Typen und Path-Traversal ab.
- Aufräumen beim Tab-Schließen: `forgetEditorBookkeeping:` entfernt Sprach-/Snapshot-Caches, Scroll-View-Observer und starke Sonderreferenzen (DocMap, Suchergebnis-Editor, Makro-Ziel) für geschlossene Editoren; die redundante `macroRecorders`-Array entfällt (der Recorder wird weiterhin über das Associated Object am Editor gehalten). `--closesidestest` prüft die Bereinigung.
- DAP-Robustheit: Antworten von `stackTrace`, `scopes`, `variables` und `threads` werden elementweise auf Dictionaries/Typen geprüft und in sichere Felder normalisiert; fehlerhafte Adapterdaten führen nicht mehr zu `unrecognized selector`-Abstürzen. `--debugpausetest` (jetzt in `scripts/test.sh`) deckt die Fälle ab.
- Session-Restore-Robustheit: `NormalizeSessionDictionary` filtert Pfade auf nicht-leere `NSString` und Encodings/Auswahlwerte auf `NSNumber` (sichere Defaults UTF-8/0), bevor `restoreSessionIfAvailable` oder benannte Sitzungen sie verwenden; korrupte `NSUserDefaults`-Einträge führen nicht mehr zu Abstürzen. `--sessiontest` prüft Typfilterung und Rechts-nach-links-Migration.
- Sicherheit XML: UDL-Import lehnt `DOCTYPE`/`ENTITY` ab; XML-Parsing (UDL-Import und XML-Syntaxprüfung) läuft mit `NSXMLNodeLoadExternalEntitiesNever` (keine XXE/externen DTDs).
- Sicherheit Auto-Tasks: Datei-/Verzeichnispfade werden bei C/C++/Rust/Java als Positionsparameter an `/bin/sh -c` übergeben statt in den Shell-Befehl interpoliert (keine Kommandoinjektion über Dateinamen).
- Sicherheit Run-Dialog: `$(FULL_CURRENT_PATH)`, `$(CURRENT_WORD)` usw. werden kontextabhängig shell-escaped (unquoted, doppelte und einfache Anführungszeichen), sodass Dateinamen oder markierter Text keine Shell-Befehle einschleusen können; Regressionstest in `--menutest`.
- Nebenläufigkeit: `RunProcessWithInputAsync` schreibt stdin auf einer eigenen Queue und liest stdout/stderr parallel dazu, sodass große Ein-/Ausgaben die Pipe-Puffer nicht gegenseitig blockieren (Pipe-Deadlock-Regression in `--sftptest`).
- Sicherheit Tab-Transfer: Payload-Dateien nur noch 0600 im Transfer-Verzeichnis (reguläre Datei, Eigentümer aktueller Benutzer), Schema-Validierung, Löschen nur nach Prüfung; Fenster-Registry mit 0600 und per-Instanz-Token, Notification ohne/falschem Token wird verworfen.
- Sicherheit Update-Prüfung: Feed-/Paket-URLs nur HTTPS (curl `--proto =https --proto-redir =https`), Manifest-`sha256` verpflichtend, Download wird vor Anzeige verifiziert und bei Abweichung gelöscht.
- Build: `scripts/build.sh` setzt `MACOSX_DEPLOYMENT_TARGET=12.0` auch für den Lexilla-`make`-Lauf und erkennt veraltete Lexilla-Objekte per Stamp-Datei; die Linker-Warnung „was built for newer 'macOS' version … than being linked“ beseitigt. Die `CC_MD5`-Deprecation-Warnung wird lokal um den reinen Checksummen-Aufruf (Tools → Hashwerte) unterdrückt. Die beabsichtigte NSString-Literal-Verkettung in der Keyword-Tabelle wird lokal per Pragma von `-Wobjc-string-concatenation` ausgenommen; der doppelte Lokalisierungsschlüssel „Add Folder…“ und der `nil`-Aufruf im GUI-Test wurden bereinigt (Build ohne Warnungen in `app/main.mm`).
- Fehlerbehebungen: Absturz beim Fokuswechsel durch verwaisten `MacroRecorder`-Delegate behoben (Associated Object am Editor, verwaiste Editor-Caches geleert); Data Race im Task-Termination-Handler beseitigt (Startzeit als unveränderliches `NSDate` gekapselt); `NSTimer`-Retain-Cycles durch block-basierte Timer mit `__weak`-Self und Invalidierung beim Beenden beseitigt; Heap-Overread beim Dateiladen beseitigt (`SCI_SETTEXT` erhält jetzt einen NUL-terminierten UTF-8-Puffer statt `NSData.bytes`); Use-after-free des uchardet-Charset-Zeigers in der Encoding-Erkennung beseitigt (Zeiger wird vor `uchardet_delete` nicht mehr verwendet, Regressionstest für nicht gemappte Zeichensätze); Absturz beim Öffnen von Objective-C/Objective-C++-Dateien (z. B. `app/main.mm`) behoben – `LexObjC::FoldObjCDoc` greift auf Keyword-Liste 3 zu, die jetzt mit Objective-C-Direktiven gefüllt wird.

## Phase 2b – Integration und Feinschliff (abgeschlossen)
- Standardmäßig ein Editorbereich; zweite Datei öffnet rechts und startet den
  Vergleich automatisch. Rechter Bereich klappt beim Schließen des letzten Tabs
  ein; Sessions mit nur rechten Dateien werden nach links migriert.
- Live-Vergleich beim Tippen (0,25 s entprellt, Cursor/Scroll bleiben erhalten);
  Vergleich bleibt bei Tab-Wechsel, Tab-Schließen und Swap Views aktiv.
- Schriftgröße für alle Syntax-Stile (Standard 15 pt), Regler 9–32 pt,
  Einstellungen → Schriftgröße mit Presets/Größer/Kleiner, Zeilennummern-Spalte
  wächst mit.
- Multi-Instanz/Multi-Window: Datei → Neues Fenster (⌥⌘N), In neuem Fenster
  öffnen… (⇧⌥⌘O); Zusatzinstanzen schreiben keine Session/Recovery.
- Git-Integration unter Werkzeuge: Status, Diff gegen HEAD (inkl. neuer Dateien),
  Stage, Discard, Commit-Dialog, Pull/Push/Fetch, Historie, Blame; Branch im
  Fenstertitel.
- FTP/FTPS-Integration unter Werkzeuge: Einstellungen, Upload/Download,
  Verbindungstest über curl; Zugangsdaten in Datei mit Rechten 0600.
- Compare-Buttons in der Einzelansicht deaktiviert; Branding ohne „Phase 1“.
- Dokumentation erstellt (`docs/`).

## Paritätslücken geschlossen
- **Lexer-Ausbau:** 72 Sprachprofile mit echten Lexilla-Lexern, Keywordsätzen
  und Theme-Farben für neue Lexer.
- **UDL:** vier Keyword-Gruppen, zwei String-Begrenzer, zwei Zeilenkommentare,
  Blockkommentare, Operatoren, Ignore-Case.
- **Horizontales Teilen:** Ansicht → Horizontal teilen (persistiert).
- **Druckvorschau:** eigenes Vorschaufenster mit Syntaxfarben und Zeilennummern;
  echte Seitenumbrüche über `PaginateAttributedString` (NSLayoutManager mit
  mehreren Textcontainern), mehrere Seiten mit Seitenzahlen, `PrintPaginatedView`
  druckt dieselben Seiten.
- **Tab-Reorder:** Drag im Tab-Bereich, Tab + Parallelarrays bleiben synchron.
- **Erweiterte Suche:** `\n`, `\r`, `\t`, `\0`, `\\`, `\xHH`, `\uHHHH` in der
  Suchleiste.

## Phase 2a – Funktionsausbau
- Suchen/Ersetzen in Dateien mit Exclude-Filtern, Trefferlisten, Markierungen.
- Encodings (17), Reload mit Kodierung, EOL-Umwandlung, Statusleiste.
- Compare mit Zeichen-Diff, Moved-Erkennung, Diff Overview, Sync Scroll.
- Themes (Light/Dark/Solarized Dark + eigene), Lexer-Farben, Cursorzeile.
- Preferences, Sessions, benannte Sessions, Crash-Recovery, externe Änderungen,
  Auto-Save, `.bak`, Trim Trailing.
- Zeilen-/Case-/Kommentar-/Einrückungsoperationen, Folding, Bookmarks,
  Auto-Close, Auto-Indent, Klammernsprung, Multi-Cursor, Spaltenmodus.
- Funktionsliste, Dokumentkarte, Ordner-Workspace, Projekte, Zwischenablage-
  Verlauf, Zeichenpanel, Shortcut Mapper, Kommando-Palette, Gehe zu Datei/Symbol.
- Debugger (DAP: lldb-dap/debugpy) inkl. Breakpoints, Watch, Pause, Restart.
- Task-Runner (`tasks.json`, Auto-Tasks), Syntaxprüfung mit Squiggles,
  Rechtschreibung, Druck mit Syntaxfarben, Makros, UDL-Grundgerüst.

## Phase 0/1 – Prototyp und Editor-Kern
- Build über `clang++`/`make`, Scintilla/Lexilla/uchardet/Boost.Regex statisch.
- Tabs, Zwei-Bereich-Split, Öffnen/Speichern/Speichern unter, Suchen/Ersetzen,
  Encodings, Compare-Grundfunktion, Themes, erste Preferences.
