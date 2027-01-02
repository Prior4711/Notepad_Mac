# Tests und Prüfungen

Alle Tests sind Headless-Kommandozeilenschalter im selben Binary. Sie bauen
keine sichtbare Oberfläche auf (Ausnahme: `--multiwindowtest` startet einen
kurzlebigen Kindprozess, der sofort wieder endet) und geben eine Ergebniszeile
mit `ok=1` bzw. `ok=0` aus. Exit-Code 0 = bestanden.

```sh
B="./build/Notepad++.app/Contents/MacOS/Notepad++"
$B --twopanetest
$B --paritytest
```

Tests mit Argumenten nutzen Dateien aus `testdata/`:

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

## Kern- und Editor-Tests (ohne Argumente)

| Schalter | Prüft |
|---|---|
| `--selftest <in> <out>` | Scintilla/Lexilla laden, runden, speichern |
| `--filetest` | Speichern/Geändert-Status, Datum/Uhrzeit, Statuszeile |
| `--editopstest` | Sortieren, Duplikate, Join, Case, Trim, Tabs |
| `--linoptest` | Zeilenoperationen |
| `--commenttest` | Kommentar-Toggle |
| `--indenttest` | Einrückung/Dedent |
| `--autoclosetest` | Klammern-/Anführungszeichen-Autoclose |
| `--tagclosetest` | HTML/XML-Tag-Autoclose |
| `--bracetest` | Klammern-Hervorhebung, Sprung zur Klammer |
| `--foldtest`, `--foldalltest` | Folding |
| `--bookmarktest` | Lesezeichen und Lesezeichen-Operationen |
| `--tabtest` | Tabs, Schließen, Wiederöffnen |
| `--reopentest` | Zuletzt geschlossene Tabs |
| `--cursortest` | Multi-Cursor |
| `--occurtest` | Nächster Treffer / alle Treffer |
| `--wordcomptest` | Wortvervollständigung |
| `--smarttest` | Smart Highlighting |
| `--cliptest` | Zwischenablage-Verlauf |
| `--comforttest` | Komfortfunktionen (Auto-Indent/Close) |
| `--autosavetest` | Auto-Save |
| `--baktest` | `.bak` beim Speichern |
| `--trimtest` | Trim Trailing beim Speichern |
| `--externaltest` | Externe Dateiänderungen |
| `--encodingtest <in> <out>` | Kodierungserkennung und -konvertierung inkl. Fallback für nicht gemappte uchardet-Charsets (z. B. windows-1251) |
| `--reopenenctest` | Neu laden mit Kodierung |
| `--selftest` | siehe oben |

## Suchen und Ersetzen

| Schalter | Prüft |
|---|---|
| `--findtest <in> <out> <search> <replace>` | Suchen/Ersetzen |
| `--regextest <in> <out> <pat> <rep>` | Boost-Regex |
| `--findalltest` | Find All / Markierungen |
| `--multifindtest` | Suche über mehrere Dokumente |
| `--fiftest <root> <scratch>` | In Dateien suchen/ersetzen |
| `--fifexcludetest` | Ausschlussfilter |
| `--fifextendedtest` | Erweiterte Suche/Ersetzen in Dateien (mehrzeilig, Whole Word, Ignore Case) |
| `--inseltest` | In Selection |
| `--marktest` | Treffer markieren/löschen |
| `--problemtest` | Syntaxdiagnosen/Squiggles/Problemliste |

## Vergleich, Darstellung, Druck

| Schalter | Prüft |
|---|---|
| `--comparetest <A> <B>` | Diff-Engine und Markierungen |
| `--diffoverviewtest` | Diff Overview Geometrie/Farben/Hit-Testing |
| `--livecomparetest` | Live-Aktualisierung beim Tippen, Timer, Clear |
| `--twopanetest` | Ein-Bereich-Standard, geöffnete Dateien werden Tabs im gewünschten Bereich (kein Auto-Split, kein Auto-Compare), gleiche Datei auf ausdrücklichen Wunsch zusätzlich rechts öffnen (ohne Duplikat im selben Bereich), Zuklappen, Sessions |
| `--swapviewstest` | Ansichten tauschen, Einzelansicht-No-op |
| `--phase2btest` | Compare-Validierung (intern, ins Plugin migriert), Git-Branch-Cache, untracked Diff |
| `--paritytest` | Lexer-Ausbau, UDL-Erweiterung, horizontaler Split, Druckvorschau, Tab-Reorder, erweiterte Suche |
| `--themetest <in>` | 12 integrierte Themes (Paletten, Dark/Light-Flags, Anwendung), Cursorzeilenfarbe, Lexer-Farben, eigene `.theme`-Dateien |
| `--lexercolortest` | Lexer-Farbzuordnung |
| `--fonttest` | Schriftgröße für alle Stile, Slider, Menü, Klemmen |
| `--printtest` | Druck-Attributstring (Farben, Nummern, Papier-Ink) |
| `--printpreviewtest` | Druckvorschau mit echten Seitenumbrüchen (mehrseitig, Seitenzahlen, Frames, Textverlust, Einzelseite) |

## Sitzungen, Fenster, Integrationen

| Schalter | Prüft |
|---|---|
| `--sessiontest` | Sitzung speichern/laden inkl. Typfilterung korrupter Pfade/Encodings |
| `--closesidestest` | Tabs links/rechts schließen, Tab-Bereinigung (`forgetEditorBookkeeping`) |
| `--namedsessiontest` | Benannte Sitzungen |
| `--recoverytest` | Crash-Recovery-Snapshot inkl. Dateirechte (`0700`/`0600`) und Validierung von `buffer`/`side`/`encoding` (Typ, Path-Traversal) |
| `--multiwindowtest` | Neues-Fenster-Argumente, Sekundärinstanz ohne Session-Schreiben, echter `open -n`-Start |
| `--gittest` | Git-Repo, Status, Stage/Unstage Active File & All, Git-Panel, Commit, Fehlerfall |
| `--ftptest` | FTP-URL/Config/Escaping, Credentials 0600, curl-Argumente |
| `--sftptest` | Echte SFTP-Implementierung: Batch-Skripte/Argumente inkl. CR/LF-Abwehr, Pipe-Deadlock-Regression (großes stdin/stdout) + End-to-End gegen lokalen sshd (Schlüssel-Auth, Upload, Download, Verbindungstest) |
| `--recenttest` | Zuletzt verwendete Dateien |
| `--workspacetest` | Multi-Root-Workspace: Wurzeln, Duplikate, Persistenz `workspace.paths`, Entfernen |
| `--transfertest` | Tab-Transfer: Fenster-Registry inkl. Token, Payload (0600, ungespeicherter Puffer), Zustellung an anderes Fenster, Quell-Tab-Entfernung; Abwehr fremder Pfade, falscher Tokens und falscher Dateirechte |

## Werkzeuge, Sprachen, UI

| Schalter | Prüft |
|---|---|
| `--udltest` | UDL-Lexer (Klassiker + Erweiterungen in `--paritytest`) |
| `--udlfoldxmltest` | UDL-Folding (Einrückung, Blockkommentare, abschaltbar), XML-Import/Export-Roundtrip, XXE-/DOCTYPE-Abwehr |
| `--launchjsontest` | launch.json (JSONC), Variablen-Expansion (`${workspaceFolder}`, `${file}`, …), Fehlerfälle, Workspace-Suche |
| `--recordertest` | Notification-Delegate (MacroRecorder) bleibt über das Associated Object am Editor erhalten (Fix für Crash beim Fokuswechsel) |
| `--autotest <sample.cpp>` | Auto-Completion, Calltips, Keywords |
| `--functiontest <in>` | Funktionsliste |
| `--maptest <in>` | Dokumentkarte |
| `--foldertest <dir>` | Ordner als Workspace |
| `--projecttest` | Projekt-Panels |
| `--summarytest` | Zusammenfassung |
| `--spelltest` | Rechtschreibung |
| `--macrotest <in> <out>` | Makro aufnehmen/abspielen |
| `--macromenutest` | Gespeicherte Makros im Menü |
| `--plugintest` | Plugin-System durchgängig: kompiliert ein Wegwerf-Plugin (`.dylib`), lädt es über den Plugin-Host, prüft das gruppierte Untermenü **Plugins → TestPlugin → Hello**, ruft seine Menüfunktion auf (Host-Roundtrips per `NPPM_GETFILENAME`/`NPPM_GETCURRENTFILE`) und prüft die `beNotified`-Weiterleitung inkl. `NPPN_FILECLOSED` beim Schließen |
| `--prettyxmltest` | Mitgeliefertes Pretty-XML-Plugin: lädt `PrettyXML.dylib` aus dem App-Bundle, führt Pretty XML und Compact XML auf unordentlichem XML aus und vergleicht die exakte Ausgabe |
| `--jsontooltest` | Mitgeliefertes JSON-Tools-Plugin: lädt `JSONTools.dylib`, prüft die exakte Ausgabe von Format/Minify/Sort Keys und dass Validate gültiges und ungültiges JSON unverändert lässt |
| `--markdownpreviewtest` | Mitgeliefertes Markdown-Preview-Plugin: lädt `MarkdownPreview.dylib`, prüft die exportierte `MdPreviewHtml`-Konvertierung (Überschriften, Hervorhebung, Listen, Tabelle, Fenced Code, Zitat, Trennlinie; HTML escaped) und öffnet/schließt das Vorschaufenster kopflos |
| `--csvviewertest` | Mitgeliefertes CSV-Viewer-Plugin: lädt `CsvViewer.dylib`, prüft den exportierten Parser `CsvPreviewText` (Semikolon-Erkennung, zitierte Felder/verdoppelte Quotes, Komma) und die exakte Align-Columns-Ausgabe und schaltet das Rasterfenster kopflos um |
| `--sqlformatertest` | Mitgeliefertes SQL-Formatter-Plugin: lädt `SqlFormatter.dylib`, prüft die exakte Format-SQL-Ausgabe (Klauseln, AND-Fortsetzung, qualifizierte Namen, String-Literal) und Uppercase Keywords mit erhaltenen Strings/Kommentaren, über den Editor und die exportierten Kerne |
| `--hexviewertest` | Mitgeliefertes Hex-Viewer-Plugin: lädt `HexViewer.dylib`, prüft die exportierten Helfer (`HexParseByte` gültig/ungültig, `HexDumpRow`-Layout Offset/Hex/ASCII, `HexApplyEdit`-Grenzen) und schaltet das Editorfenster kopflos um |
| `--colorpickertest` | Mitgeliefertes Color-Picker-Plugin: lädt `ColorPicker.dylib`, prüft den exportierten Scanner (`ColorParseToken` #RGBA/ungültig, `ColorScanText` Zeile:Spalte/Offset/Token/normalisiertes Hex für Hex, rgb() und hsl()) und schaltet das Vorschaufenster kopflos um |
| `--texttoolstest` | Mitgeliefertes Text-Tools-Plugin: lädt `TextTools.dylib`, prüft die exportierten Transformationen exakt (Duplikate entfernen, Verbinden, Umbruch bei Breite, Slugify mit Transliteration, snake/camel/PascalCase-Worttrennung inkl. Akronym-Grenzen) und führt Remove Duplicate Lines/Slugify über den Editor aus |
| `--todoscannertest` | Mitgeliefertes TODO-Scanner-Plugin: lädt `TodoScanner.dylib`, prüft den exportierten Kern `TodoScanText` exakt (Tags, Wortgrenzen, Zeilennummern), verifiziert die Caret-Position von Host-Call `NPPM_GOTOEDITOR` inkl. Out-of-Range und öffnet das Scannerfenster kopflos |
| `--htmlpreviewtest` | Mitgeliefertes HTML-Preview-Plugin: lädt `HtmlPreview.dylib`, prüft den exportierten Kern `HtmlWrapPage` (Fragment-Wrapping mit Charset/Body, Durchreichen kompletter Dokumente) und schaltet das Vorschaufenster kopflos um |
| `--generatorstest` | Mitgeliefertes Generators-Plugin: lädt `Generators.dylib`, prüft die exportierten Kerne (UUID-v4-Format/Version/Variante, Passwortlänge+Zeichensatz je Option, exakte Lorem-Wortanzahl, Hex-Länge/-Zeichensatz), verifiziert Insert UUID in den Editor und schaltet das Fenster kopflos um |
| `--regexviewertest` | Mitgeliefertes Regex-Tester-Plugin: lädt `RegexTester.dylib`, prüft den exportierten Kern `RegexTestMatches` exakt (Bereiche, Capture-Gruppen, Case-insensitive-Flag, ungültiges Pattern → NULL + `RegexLastError`) und schaltet das Testerfenster kopflos um |
| `--imagepreviewtest` | Mitgeliefertes Image-Preview-Plugin: lädt `ImagePreview.dylib`, prüft die exportierten Helfer (`ImageProbe` Magic-Bytes-/Endungsformate, `ImageDimensions` PNG-/GIF-/JPEG-Größen und Fehlerfall) und schaltet das Vorschaufenster kopflos um |
| `--outlinetest` | Mitgeliefertes Outline-Plugin: lädt `Outline.dylib`, prüft den exportierten Kern `OutlineScanText` exakt (ATX, Setext, HTML-Überschriften, Fenced-Code-Ausschluss, Tag-Stripping), verifiziert Host-Call `NPPM_GETCURRENTEDITORINDEX` und schaltet das Fenster kopflos um |
| `--compareplugintest` | Mitgeliefertes Compare-Plugin: lädt `Compare.dylib`, prüft die Menüregistrierung und die exakte Unified-Diff-Kernausgabe für zwei und für drei Dateien (jeweils gegen die erste) |
| `--tasktest`, `--task2test` | Task-Runner/Parser inkl. Injection-Schutz für Shell-Auto-Tasks (Pfade als Positionsparameter) |
| `--cargotest` | Cargo-Erkennung |
| `--menutest` | Menüstruktur inkl. Hilfe-Menü (Project Home Page, Check for Updates…, What's New; ohne About), Tools-Menü (Hash-Untermenüs, URL/Base64, ASCII/HEX, IPv4/IPv6, Color) und Konvertierungs-Roundtrips, App-Icon im Bundle (`CFBundleIconFile`/`AppIcon.icns`), Git unter Werkzeuge oberhalb von FTP, Einstellungen-Menü mit Import/Export-Reihenfolge und Settings-JSON-Roundtrip/Filterung, Suchmenü (Find…/Replace…/Find Next/Previous/Replace/Replace All) und Such-Panel, Shell-Escaping der Run-Dialog-Variablen (unquoted/doppelt/einfach) sowie Objective-C-Folding ohne Absturz (`LexObjC` Keyword-Liste 3) |
| `--shortcuttest` | Kürzel-Parser, Zuordnung, Registry |
| `--localetest` | Deutsch/Englisch |

## Debugger-Tests

| Schalter | Prüft |
|---|---|
| `--dapclienttest <program> <source> [python]` | DAP-Client mit lldb-dap (oder debugpy) |
| `--updatetest` | Update-Versionsvergleich, Manifest-Parser, curl-Abruf und Download über `file://` |
| `--guitest <file1> <file2>` | Automatisierter GUI-Smoke-Test mit echtem Fenster: Icon-Leiste (Aktionen + Zoom 100 %), Start mit 2 Dateien + Compare, Zuklappen, Wiederöffnen, Horizontal Split, Druckvorschau, eigenständiges Clipboard-History-Fenster (460×420, kein Tab) |
| `--debugpausetest` | Pause/Restart-Ablauf sowie fehlerhafte DAP-Antworten (`stackTrace`/`scopes`/`variables`/`threads`) |
| `--watchtest` | Watch-Tabelle |
| `--bpstoretest` | Persistente Breakpoints |

## Vollständiger Durchlauf (Beispiel)

```sh
for t in --paritytest --phase2btest --gittest --ftptest --menutest --plugintest --prettyxmltest --compareplugintest --localetest \
         --shortcuttest --twopanetest --livecomparetest --fonttest \
         --multiwindowtest --swapviewstest --recoverytest --namedsessiontest \
         --closesidestest --sessiontest --udltest --printtest; do
  r=$(timeout 40 $B $t 2>/dev/null | tail -1)
  case "$r" in *ok=1*) ;; *) echo "FEHLER $t: $r" ;; esac
done
```

Hinweis: Tests, die Preferences oder Session-Keys schreiben, stellen die
vorherigen Werte wieder her. GUI-Interaktionen (Dialoge, Drag & Drop,
Maus-Breakpoints, sichtbare Fenster) werden zusätzlich manuell geprüft.
