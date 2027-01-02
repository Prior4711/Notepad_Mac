# Benutzerhandbuch – Notepad++

Stand: Phase 5 (Version 0.5.0; funktionaler Klon der Kernfunktionen von
Notepad++, ohne Plugin-System). Die Oberfläche ist auf Deutsch und Englisch
verfügbar
(Einstellungen → Oberflächensprache).

## 1. Installation und Start

Die App wird als lokales Bundle gebaut und direkt gestartet:

```sh
./scripts/build.sh
"./build/Notepad++.app/Contents/MacOS/Notepad++"
```

- **Ohne Argument:** letzte Sitzung wird wiederhergestellt, sonst ein leerer
  Editor.
- **Mit einer Datei:** ein Editorbereich über die volle Breite.
- **Mit zwei Dateien:** beide öffnen als Tabs im Editor; ihr Vergleich ist
  Aufgabe des Compare-Plugins (**Plugins → Compare → Compare Open Files**, siehe §6).
- Weitere Dateien: **Datei → Öffnen…** (⌘O, mehrere Dateien öffnen als Tabs
  im Editor) oder Drag & Drop auf das Fenster.
- **Neues Fenster** (⌥⌘N) öffnet eine eigenständige Instanz; **In neuem Fenster
  öffnen…** (⇧⌥⌘O) startet die gewählten Dateien in einer neuen Instanz.

## 2. Oberfläche

- **Menüleiste:** App-Menü (Über Notepad++, **Einstellungen**, Beenden),
  Datei, Bearbeiten, Suchen, Ansicht, Kodierung, Sprache, Gehe zu, Ausführen,
  Werkzeuge (mit **Git** oberhalb von FTP), Makro, Plugins, Fenster, Hilfe
  (Projekt-Homepage, Nach Updates suchen…, Neuerungen).
- **Icon-Leiste unter der Titelleiste:** Neu, Öffnen, Speichern, Alle speichern |
  Rückgängig, Wiederherstellen, Ausschneiden, Kopieren, Einfügen | Suchen,
  Ersetzen | Zoom out, Zoomstufe (100 %, Klick setzt zurück), Zoom in, AA
  (Einstellungen). Tooltips zeigen die jeweilige Aktion.
  Suchen/Ersetzen ist zusätzlich als Panel unter **Suchen → Suchen…** (⌘F) bzw.
  **Suchen → Ersetzen…** (⌥⌘F) erreichbar; das Vergleichen von Dateien
  lebt im **Compare**-Plugin unter **Plugins → Compare → Compare Open Files**.
- **Tabs:** ein Tab-Streifen pro Bereich; Tabs per Drag horizontal umsortieren.
  Ziehen in den anderen Bereich verschiebt das Tab dorthin (bei zugeklapptem
  rechten Bereich in die rechte Fensterhälfte), Ziehen auf ein anderes
  Notepad++-Fenster überträgt es samt ungespeichertem Puffer. Rechtsklick bietet
  Kontextbefehle (Move Tab Left/Right, Move to Window/New Window, Close Others, …).
- **Statusleiste unten:** Zeile/Spalte/Auswahl, Zeilen, Zeichen, EOL, Kodierung,
  Sprache, INS/OVR, Read-Only, Markierungen.
- **Fenstertitel:** Dateiname und – falls die Datei in einem Git-Repository
  liegt – der aktuelle Branch, z. B. `main.c (main) — Notepad++`.

## 3. Bearbeiten

- Standard-Editorfunktionen: Undo/Redo, Ausschneiden/Kopieren/Einfügen,
  Alles auswählen, Suchen/Ersetzen.
- **Zeilenoperationen:** Duplizieren (⌘D), Löschen, nach oben/unten verschieben,
  auf-/absteigend sortieren (auch numerisch), Duplikate entfernen (auch
  aufeinanderfolgende), leere Zeilen entfernen, Zeilen verbinden, Leerzeile
  oberhalb/unterhalb einfügen.
- **Groß-/Kleinschreibung:** UPPERCASE, lowercase, Title Case, Sentence case,
  Invert Case.
- **Leerzeichen:** führende/abschließende Leerzeichen entfernen, TAB → SPACE,
  führende SPACE → TAB.
- **Kommentare:** Einzelzeile (⌘/) und Block (⇧⌘/) – sprachabhängig.
- **Spaltenmodus:** Rechteckauswahl per ⌥-Ziehen; Spalten-Editor für
  durchnummerierte/fortlaufende Einfügungen.
- **Mehrfachcursor:** Nächster Treffer (⇧⌘D), alle Treffer (⌥⌘A), Cursor
  darüber/darunter (⌥⌘↑/↓).
- **Weitere:** Einrückung (Auto-Indent, Auto-Dedent), Klammern- und
  Tag-Autovervollständigung, Klammern-Hervorhebung, Go to Matching Brace (⌘B),
  Smart Highlighting, Folding (alle zu-/aufklappen, am Cursor umschalten),
  Read-Only, Overtype, Zoom (⌘=/⌘-/⌘0), Lesezeichen.
- **Wortvervollständigung:** ⌃Space; beim Tippen nach 2 Zeichen automatisch.

## 4. Suchen und Ersetzen

- **Suchen/Ersetzen-Panel:** **Suchen → Suchen…** (⌘F) öffnet das schwebende
  Panel mit Suchen/Ersetzen, Verlauf, Find Next/Previous, Replace/Replace All,
  Match Case, Regex (Boost-Syntax), Whole Word, In Selection und **Erweitert**;
  **Suchen → Ersetzen…** (⌥⌘F) öffnet dasselbe Panel mit Fokus im
  Ersetzen-Feld. Find Next (⌘G) und Find Previous (⇧⌘G) funktionieren auch bei
  geschlossenem Panel mit der zuletzt verwendeten Suche.
- **Erweitert:** wandelt `\n`, `\r`, `\t`, `\0`, `\\`, `\xHH`, `\uHHHH` in
  Suchen und Ersetzen um (nur aktiv, wenn Regex aus ist).
- **Regex:** Boost-Regex mit `$1`-Rückreferenzen in der Ersetzung.
- **Find All:** im aktuellen Dokument (⇧⌘A) oder in allen offenen Dokumenten;
  Trefferliste mit Doppelklick-Sprung.
- **In Dateien suchen/ersetzen:** ⇧⌘F bzw. ⇧⌘H, mit Ausschlussfiltern
  (`; , Leerzeichen` trennen; Muster ohne `/` matchen Namen auf jeder Ebene,
  mit `/` relative Pfade mit `*`/`?`) sowie **Erweitert** (auch mehrzeilige
  Muster mit `\n` in Suche und Ersetzung).
- **Alle Treffer markieren** / **Markierungen löschen**.

## 5. Kodierungen und Zeilenenden

- 17 Kodierungen, BOM-/UTF-16-Erkennung, uchardet für unbekannte Dateien.
- **Kodierung → Konvertieren in** ändert die gespeicherte Kodierung.
- **Kodierung → Mit Kodierung neu laden** interpretiert die Datei neu, ohne sie
  umzuwandeln.
- **Zeilenende umwandeln:** Unix (LF), Windows (CRLF), Mac (CR).

## 6. Vergleich (Compare)

Das Vergleichen von Dateien lebt im mitgelieferten **Compare**-Plugin
(siehe §9, Plugins); das frühere eingebaute Menü **Werkzeuge → Compare**
wurde entfernt. Mit dem Plugin:

- **Plugins → Compare → Compare Open Files** vergleicht die aktuell geöffneten
  Editor-Puffer (inkl. ungespeicherter Änderungen) in der Meld-artigen
  Drei-Spalten-Ansicht: Datei 1 links, Änderungsmarker in der mittleren
  Spalte, Datei 2 rechts, mit synchronisiertem Scrollen und
  Inline-Hervorhebung. Genau zwei geöffnete Dateien ergeben eine
  Paaransicht; mehr Dateien werden je gegen die erste verglichen.
- **Plugins → Compare → Compare Files…** wählt zwei oder mehr Dateien von der Platte
  im Compare-Dialog (siehe §9).
- Die aus dem alten Menü migrierten Optionen sind Schalter im
  **Plugins → Compare**-Untermenü: **Ignore Case**, **Ignore Whitespace** und
  **Ignore Empty Lines** (mit Häkchen markiert, wenn aktiv; sie wirken auf
  den nächsten Vergleich).

## 7. Ansichten

- Standard: ein Bereich. Zweiter Bereich erscheint bei Bedarf rechts.
- **Ansicht → Horizontal teilen:** stapelt die Bereiche übereinander (Zustand
  wird gespeichert).
- **Funktionsliste**, **Dokumentkarte**, **Ordner als Workspace** (mehrere
  Wurzelordner möglich), **Projekte**, **Zwischenablage-Verlauf**, **Zeichenpanel**.
- **Tab verschieben/klonen:** per Drag oder Kontextmenü in den anderen Bereich
  verschieben/klonen; per Tab-Kontextmenü **Tab in anderes Fenster verschieben…**
  oder **Tab in neues Fenster verschieben** (überträgt auch ungespeicherte Inhalte).

## 8. Sitzungen und Wiederherstellung

- Automatische Sitzung: offene Dateien/Auswahl werden beim Beenden gespeichert
  und beim Start ohne Argumente wiederhergestellt.
- **Datei → Sitzungen:** Sitzung speichern unter…, laden, löschen.
- **Crash-Recovery:** ungespeicherte Tabs werden regelmäßig gesichert; nach
  einem Absturz bietet die App beim Start Wiederherstellen/Verwerfen an. Der
  Snapshot liegt privat in `recovery/` (`0700`), die Buffer und das Manifest
  werden mit Rechten `0600` geschrieben; manipulierte oder beschädigte
  Manifest-Einträge werden validiert und ungültige Einträge übersprungen.
- **Externe Änderungen:** Datei wird bei Änderung auf der Platte automatisch neu
  geladen (wenn ungeändert) oder mit Rückfrage (wenn geändert).
- **Auto-Save** (30 s, optional), **Trim Trailing on Save**, **.bak beim
  Speichern**, **Speichern unter**, **Kopie speichern**, **Umbenennen**,
  **Alle speichern**, **Zuletzt geschlossene Tabs** (bis 20).

## 9. Werkzeuge

### Git (Werkzeuge → Git)
Das Git-Untermenü liegt unter **Werkzeuge** oberhalb von **FTP**:
- **Show Git Panel** (⌥⌘G): öffnet das Git-Panel mit `git status --short
  --branch` (Branch und geänderte Dateien) sowie Schaltflächen für Refresh,
  Stage All, Unstage All und Commit…
- **Refresh**: aktualisiert Git-Caches, Status und Git-Panel.
- **Stage Active File** / **Unstage Active File**: merkt die Datei des aktiven
  Editors vor bzw. nimmt sie aus dem Index zurück (funktioniert auch in einem
  Repository ohne ersten Commit).
- **Stage All** / **Unstage All**: merkt alle Änderungen vor bzw. nimmt alle
  zurück.
- **Commit…** (mit optionalem „Zuerst alle Änderungen vormerken“) und
  **Clone Repository…** (Repository-URL eingeben, Zielordner wählen; `git clone`
  läuft asynchron und zeigt die Ausgabe im Ausgabefenster).
- Ausgaben erscheinen im Ausgabefenster; der Branch steht im Fenstertitel.

### FTP/FTPS/SFTP (Werkzeuge → FTP)
- **FTP-Einstellungen…:** Protokoll (FTP, FTPS (TLS), SFTP), Host, Port,
  Benutzer, Passwort, Remote-Verzeichnis, **SSH-Schlüsseldatei (SFTP)** optional,
  Zertifikatsprüfung für FTPS.
- **SFTP** nutzt OpenSSH `/usr/bin/sftp` (unabhängig vom curl-Build) mit
  Schlüssel- oder Passwort-Authentifizierung. Standard ist `accept-new`
  (Host-Schlüssel werden beim ersten Verbinden akzeptiert, spätere Änderungen
  abgelehnt). Mit **Strikte Host-Key-Prüfung (SFTP)** bzw. Preference
  `ftp.strictHostKeyChecking` wird `StrictHostKeyChecking=yes` verwendet:
  unbekannte Hosts werden dann abgelehnt, bis ihr Schlüssel in `known_hosts` steht.
- **Aktuelle Datei hochladen** (speichert vorher, legt Remote-Verzeichnisse an),
  **Aktuelle Datei herunterladen** (lädt in den Editor-Puffer, Speichern
  entscheidet der Benutzer), **Verbindung testen** (Listing).
- Passwörter liegen in `~/Library/Application Support/NppMac/ftp-credentials.json`
  mit Rechten `0600`, nicht in den Preferences.

### Debugger
- **Ausführen → Debugger starten** (F4) für C/C++/ObjC/Rust (lldb-dap, Rust
  auch Cargo) und Python (debugpy).
- **launch.json:** Liegt `.vscode/launch.json` im Workspace (oder global unter
  `~/Library/Application Support/NppMac/launch.json`), wird die erste bzw. per
  Dialog gewählte Konfiguration verwendet (`type` lldb/debugpy/python,
  `program`, `args`, `cwd`, `stopOnEntry`; Variablen `${workspaceFolder}`,
  `${file}`, `${fileDirname}`, `${fileBasename}`, `${fileBasenameNoExtension}`,
  `${env:NAME}`).
- Continue (F5), Step Over (F10), Step Into (F11), Step Out (⇧F11), Pause,
  Restart, Stop; Breakpoints (F9, bedingt ⇧F9, Mausklick in den Rand),
  Breakpoints werden dauerhaft gespeichert.
- Debug-Panel: Stack, Variablen, Watch-Tabelle, Evaluate, Stdout/Stderr.

### Tasks und Diagnose
- **Task starten…** (⇧⌘R), **Aktuelle Datei ausführen** (⌘R), **Letzten Task
  wiederholen** (⌥⌘R), **Aktuelle Datei prüfen** (Syntaxprüfung ohne Speichern,
  Squiggles und Problemliste F8/⇧F8).
- `tasks.json` global unter `~/Library/Application Support/NppMac/tasks.json`
  sowie Workspace `.zed/tasks.json` / `.vscode/tasks.json` (JSONC, VS-Code-Format).
- Variablen: `$ZED_FILE`, `$ZED_DIRNAME`, `$ZED_FILENAME`, `$ZED_STEM`,
  `$ZED_EXTENSION`, `$ZED_RELATIVE_FILE`, `$ZED_RELATIVE_DIR`,
  `$ZED_WORKTREE_ROOT`, `$ZED_SELECTED_TEXT`, `$LINE`, `$COLUMN` (plus `$FILE`,
  `$DIR`, `$FILE_NAME`, `$WORKSPACE`).
- Auto-Tasks für Cargo, package.json, Makefile, CMakeLists.txt, go.mod.
- **Ausführen → Befehl ausführen…** startet einen Shell-Befehl mit Variablen wie
  `$(FULL_CURRENT_PATH)`, `$(CURRENT_DIRECTORY)`, `$(FILE_NAME)`,
  `$(CURRENT_WORD)`, `$(CURRENT_LINE)` und `$(CURRENT_COLUMN)`. Die Werte werden
  kontextabhängig shell-escaped (unquoted, in doppelten oder einfachen
  Anführungszeichen), sodass Dateinamen oder markierter Text keine Shell-Befehle
  einschleusen. Platzhalter können wie im Dialogbeispiel
  `"$(FULL_CURRENT_PATH)"` gequotet werden.
- Ausgabefenster mit Eingabefeld (stdin senden) und Stop.

### Tools-Menü: Hashwerte, Kodierung, Netzwerk und Farben
- **MD5, SHA-1, SHA-256, SHA-512** (jeweils Untermenü): **From Selection**,
  **From Document**, **From File…**; das Ergebnis erscheint mit
  „Copy to Clipboard“.
- **URL Encode / URL Decode** und **Base64 Encode / Base64 Decode**: wandeln die
  aktuelle Auswahl um bzw. ersetzen sie durch das Ergebnis.
- **ASCII → HEX / HEX → ASCII**: wandelt die Auswahl in UTF-8-Bytes als
  zweistellige Hex-Werte (durch Leerzeichen getrennt) um und zurück; beim
  Dekodieren werden Leerzeichen und Trennzeichen ignoriert.
- **IPv4:** IPv4 → Integer, Integer → IPv4, IPv4 → HEX, HEX → IPv4.
- **IPv6:** IPv6 → Expanded (8 Vierergruppen) und IPv6 → Compressed (RFC-5952-
  Kurzform).
- **Color:** HEX → RGB (`#FF8000` → `rgb(255, 128, 0)`, auch `#RGB`) und
  RGB → HEX (`rgb(255, 128, 0)` → `#FF8000`).
- Ungültige Eingaben oder fehlende Auswahl werden mit „Ungültige Eingabe“ bzw.
  „Zuerst Text auswählen“ gemeldet; das Dokument bleibt unverändert.

### Weitere Werkzeuge
- **Rechtschreibprüfung** (NSSpellChecker, Sprachen Automatisch/Englisch/Deutsch),
  **Datum/Uhrzeit**, **Pfad in Zwischenablage**, **Im Terminal öffnen**,
  **Im Finder zeigen**.

### Plugins (Plugins-Menü)
Native Plugins sind Mach-O-Bundles (`.dylib`) mit der Notepad++-API aus
`app/NppPlugin.h` (`setInfo`, `getFuncs`, `beNotified` sowie Host-Aufrufe per
`sendMessage` für SCI_*- und NPPM_*-Nachrichten). Sie gehören in
`~/Library/Application Support/NppMac/plugins` (**Plugins → Plugins-Ordner
öffnen…**) oder in den Ordner `Contents/PlugIns` des App-Bundles; danach
**Plugins → Plugins neu laden** wählen. Beim Start installiert die App die mitgelieferten Plugins
außerdem in diesen Benutzerordner (wenn fehlend/geändert), sodass sie auch dort vorhanden sind; geladen wird jedes Plugin weiterhin nur einmal. Registrierte Plugin-Funktionen erscheinen in einem eigenen Untermenü
nach dem Bundle-Dateinamen ohne `.dylib`-Endung (`Compare.dylib` →
**Plugins → Compare**, `PrettyXML.dylib` → **Plugins → PrettyXML**),
Editor-Ereignisse gehen an `beNotified` (inkl. `NPPN_FILEOPENED`/
`NPPN_FILECLOSED` beim Erstellen/Entfernen eines Datei-Editors), und Plugins
können die aktuelle Datei direkt per `NPPM_GETCURRENTFILE` abfragen. Die Compare-Schalter
**Ignore Case**, **Ignore Whitespace** und **Ignore Empty Lines** sind
Funktionen des Compare-Plugins in dessen Untermenü — keine eigenen Plugins.
Windows-DLL-Plugins laufen unter macOS nicht und müssen neu gebaut werden.
**Pretty XML** liegt der App bei (**Plugins → PrettyXML → Pretty XML** rückt das aktuelle XML-Dokument
ein; **Plugins → PrettyXML → Compact XML** entfernt die Einrückung wieder). **JSON Tools**
(**Plugins → JSONTools → Format JSON** / **Minify JSON** / **Sort Keys & Format** /
**Validate JSON**) formatiert, minimiert, sortiert Schlüssel und validiert JSON in der
Selektion (oder im ganzen Dokument); Validierungsfehler werden mit Zeile:Spalte gemeldet und
das fehlerhafte Zeichen wird markiert. Zahlen-/String-Tokens bleiben unverändert erhalten. **Markdown Preview**
(**Plugins → MarkdownPreview → Toggle Preview**) zeigt das gerenderte Markdown des fokussierten Editors in einem eigenen Fenster
und aktualisiert live beim Tippen (relative Bilder lösen über den Dateiordner auf; rohes HTML wird escaped, die Scrollposition
wird nicht mit dem Editor synchronisiert). **CSV Viewer** (**Plugins → CsvViewer → Toggle Table View**)
zeigt die CSV/TSV-Daten des fokussierten Editors als Raster (erste Zeile = Spaltenköpfe) und aktualisiert live beim Tippen;
**Align Columns** richtet das Dokument/die Selektion als Texttabelle aus. Der Trenner (Komma, Semikolon, Tab, Pipe) wird
erkannt, zitierte Felder (mit verdoppelten Anführungszeichen) werden unterstützt. **SQL Formatter**
(**Plugins → SqlFormatter → Format SQL** / **Uppercase Keywords**) formatiert SQL klauselweise pro Zeile
(SELECT/FROM/WHERE/JOIN/GROUP BY/ORDER BY/AND/OR/Subqueries/CASE) mit großgeschriebenen Schlüsselwörtern,
auf Selektion oder ganzes Dokument; Strings, zitierte Bezeichner und Kommentare bleiben unverändert. **Hex Viewer**
(**Plugins → HexViewer → Toggle Hex Viewer**) ist ein kleiner Binäreditor in eigenem Fenster: Open… lädt eine Datei (bis 64 MiB),
Zeilen zeigen Offset | 16 Hex-Bytes | ASCII, Hex-Zellen sind editierbar (zweistellige Werte), und Save / Save As… schreiben
zurück auf die Platte (geänderte Dateien sind mit `*` markiert). **Color Picker**
(**Plugins → ColorPicker → Insert Color…** / **Toggle Color Preview**) öffnet das macOS-Farbpanel und fügt die gewählte Farbe als Hex in den Editor ein
(#RRGGBB, mit Alpha als #RRGGBBAA) und ersetzt dabei den zuvor eingefügten Wert beim Ziehen; die Vorschau listet jede Hex-/rgb()-/hsl()-Farbe
im Dokument mit Farbfläche, und ein Klick auf eine Zeile springt zur Fundstelle. **HTML Preview** (**Plugins → HtmlPreview → Toggle Preview**)
rendert das HTML des fokussierten Editors in einem eigenen Fenster und aktualisiert live beim Tippen (relative CSS/Bilder lösen
über den Dateiordner auf; JavaScript ist in der Vorschau deaktiviert). Fragmente ohne `<html>`-Tag erhalten eine minimale Seitenschale. **Generators** (**Plugins → Generators → Toggle Generators** / **Insert UUID**)
erzeugt Zufallswerte (System-CSPRNG via `arc4random_buf`): UUID v4, Passwörter (Länge und Optionen Großbuchstaben/Ziffern/Symbole),
Lorem ipsum (Wortanzahl) und Zufalls-Hex — **Insert** fügt das Ergebnis an der Einfügemarke ein und ersetzt die Selektion;
**Insert UUID** fügt sofort eine frische UUID ein. **Regex Tester** (**Plugins → RegexTester → Toggle Regex Tester**)
probiert einen regulären ICU-Ausdruck gegen den Text des fokussierten Editors aus (Selektion oder Dokument, optional mit Live-Following)
und listet jeden Treffer mit seinen Capture-Gruppen; Schalter für Case-insensitive, Multiline `^$` und Dot-matches-Newline sind vorhanden,
Pattern-Fehler werden direkt angezeigt. **Image Preview** (**Plugins → ImagePreview → Toggle Image Preview**)
zeigt die Bilddatei des fokussierten Editors in einem eigenen Fenster (Zoom Fit/50 %/100 %/200 %, scrollbar) mit Live-Following bei
Dateiwechseln und Änderungen; **Open Image…** zeigt eine beliebige Datei (PNG/JPEG/GIF/TIFF/WebP/SVG). **Outline** (**Plugins → Outline → Toggle Outline**)
listet die Überschriften des fokussierten Editors (Markdown-ATX/Setext außerhalb von Fenced Code, plus HTML-`<h1>`–`<h6>`) mit Ebene und Zeile;
es scannt bei offenem Fenster live neu, und ein Klick auf eine Zeile springt zur Überschrift. **TODO Scanner** (**Plugins → TodoScanner → Scan for TODOs**)
listet TODO-/FIXME-/HACK-/XXX-Marker über alle offenen Editoren (Tag, Datei, Zeile, Text), scannt bei offenem Fenster live neu,
und ein Klick auf eine Zeile springt zur Fundstelle. **HTML Preview** (**Plugins → HtmlPreview → Toggle Preview**)
rendert das HTML des fokussierten Editors in einem eigenen Fenster und aktualisiert live beim Tippen (relative CSS/Bilder lösen
über den Dateiordner auf; JavaScript ist in der Vorschau deaktiviert). Fragmente ohne `<html>`-Tag erhalten eine minimale Seitenschale. **Generators** (**Plugins → Generators → Toggle Generators** / **Insert UUID**)
erzeugt Zufallswerte (System-CSPRNG via `arc4random_buf`): UUID v4, Passwörter (Länge und Optionen Großbuchstaben/Ziffern/Symbole),
Lorem ipsum (Wortanzahl) und Zufalls-Hex — **Insert** fügt das Ergebnis an der Einfügemarke ein und ersetzt die Selektion;
**Insert UUID** fügt sofort eine frische UUID ein. **Regex Tester** (**Plugins → RegexTester → Toggle Regex Tester**)
probiert einen regulären ICU-Ausdruck gegen den Text des fokussierten Editors aus (Selektion oder Dokument, optional mit Live-Following)
und listet jeden Treffer mit seinen Capture-Gruppen; Schalter für Case-insensitive, Multiline `^$` und Dot-matches-Newline sind vorhanden,
Pattern-Fehler werden direkt angezeigt. **Image Preview** (**Plugins → ImagePreview → Toggle Image Preview**)
zeigt die Bilddatei des fokussierten Editors in einem eigenen Fenster (Zoom Fit/50 %/100 %/200 %, scrollbar) mit Live-Following bei
Dateiwechseln und Änderungen; **Open Image…** zeigt eine beliebige Datei (PNG/JPEG/GIF/TIFF/WebP/SVG). **Outline** (**Plugins → Outline → Toggle Outline**)
listet die Überschriften des fokussierten Editors (Markdown-ATX/Setext außerhalb von Fenced Code, plus HTML-`<h1>`–`<h6>`) mit Ebene und Zeile;
es scannt bei offenem Fenster live neu, und ein Klick auf eine Zeile springt zur Überschrift. **Text Tools** (**Plugins → TextTools → …**) sind kleine Helfer für die Selektion (oder das ganze Dokument): Remove Duplicate Lines (erste Fundstelle gewinnt), Join Lines (einfache Leerzeichen, Leerzeilen entfallen), Wrap Lines (80) bricht Absätze um, Slugify (transliteriert Akzente wie ä→ae, ß→ss; verdichtet zu einem `-`-Slug) sowie die Umwandler snake_case / camelCase / PascalCase.
Das mitgelieferte
**Compare**-Plugin (**Plugins → Compare → Compare Files…** oder **Compare Open
Files**) zeigt einen Meld-artigen Drei-Spalten-Diff in einem eigenen Fenster
(Datei 1 links, Änderungsmarker in der mittleren Spalte, Datei 2 rechts;
gelöschte Zeilen rot, hinzugefügte grün, synchronisiertes Scrollen); bei
mehr als zwei Dateien
wird jede gegen die erste verglichen. **Compare Files…** öffnet einen
Dialog mit expliziter Dateiliste: **Add Files…** wählt Dateien aus,
**Remove** entfernt Einträge, und **Compare** wird ab zwei Dateien aktiv.
Eine einzelne gelistete Datei wird gegen die aktuelle Editor-Datei
verglichen. Plugins
sind vertrauenswürdiger nativer Code und laufen mit den Rechten der App.

## 10. Makros

- **Makro → Aufnahme starten/stoppen**, **Letztes Makro abspielen**, **Makro
  speichern unter…**, gespeicherte Makros direkt im Makro-Menü ausführen,
  **Gespeichertes Makro löschen…**.

## 11. Drucken und Druckvorschau

- **Datei → Druckvorschau…** zeigt das Dokument in echten Seiten (Papierformat
  minus 36 pt Ränder): mehrere weiße Seiten mit Abstand, Seitenzahlen
  („Seite X von Y“), Syntaxfarben und Zeilennummern; der Inhalt bricht an
  Zeilengrenzen um. **Drucken…** verwendet dieselbe Seiteneinteilung.
- **Drucken…** (⌥⌘P) druckt mit Syntaxfarben, Zeilennummern und für Papier
  abgedunkelten Farben.

## 12. Einstellungen

**Einstellungen → Voreinstellungen…** (⌘,):
- Schriftart, **Schriftgröße 9–32 pt** (Standard 15), Tab-Breite.
- Theme (12 integrierte: **Light, GitHub Light, Solarized Light, Gruvbox Light,
  Dark, Solarized Dark, Monokai, Dracula, Nord, One Dark, Gruvbox Dark, Tokyo
  Night**; eigene `.theme`-Dateien unter
  `~/Library/Application Support/NppMac/themes/`).
- Optionen: Tabs verwenden, Wortumbruch, Zeilennummern, EOL/Whitespace anzeigen,
  Auto-Completion, Calltips, aktuelle Zeile hervorheben, Klammern schließen,
  Trim Trailing, `.bak`, Externe Änderungen erkennen, Smart Highlighting,
  Auto-Save, Einrückungslinien, Auto-Indent.
- Cursorzeilenfarbe (eigener Farbwähler, zurücksetzbar).
- **Einstellungen → Schriftgröße** mit Presets und Größer/Kleiner.
- **Einstellungen → Theme**, **Oberflächensprache**, **Tastenkürzel-Zuordnung…**,
  **Designs-Ordner öffnen…**.
- **Einstellungen → Einstellungen exportieren…** speichert die Einstellungen als
  JSON-Datei (Editor-Optionen, Schrift/Theme, Oberflächensprache, Workspace,
  FTP-Konfiguration, Debug-Breakpoints/Watches, Shortcuts, Makros,
  Rechtschreibsprache, Update-URL, UDL-Definitionen, Suchverlauf). Sitzung,
  zuletzt geöffnete Dateien und Fensterpositionen werden nicht exportiert.
  **Einstellungen importieren…** liest eine solche Datei, prüft die erlaubten
  Schlüssel und fragt vor dem Überschreiben bestehender Werte nach; danach
  werden Oberfläche, Menüs, Theme und Editoren sofort aktualisiert.

## 13. Datenverzeichnis

`~/Library/Application Support/NppMac/`

| Datei/Ordner | Inhalt |
|---|---|
| `tasks.json` | globale Tasks |
| `themes/` | eigene `.theme`-Dateien |
| `sessions/` | benannte Sitzungen (`<name>.json`) |
| `recovery/` | Crash-Recovery-Snapshot (Verzeichnis `0700`, Dateien `0600`) |
| `ftp-credentials.json` | FTP-Passwörter (Rechte 0600) |

## 14. Tastenkürzel

Eine vollständige Übersicht steht in [SHORTCUTS.md](SHORTCUTS.md) sowie unter
**Einstellungen → Tastenkürzel-Zuordnung…**. Die wichtigsten:

| Kürzel | Aktion |
|---|---|
| ⌘N / ⌥⌘N | Neue Datei / Neues Fenster |
| ⌘O / ⇧⌥⌘O | Öffnen… / in neuem Fenster öffnen |
| ⌘S / ⇧⌘S | Speichern / Speichern unter |
| ⌘W | Tab schließen |
| ⌘Z / ⇧⌘Z | Undo / Redo |
| ⌘F / ⌘G / ⇧⌘G | Suchen / weitersuchen / rückwärts |
| ⌘L | Gehe zu Zeile |
| ⌘P / ⇧⌘O | Gehe zu Datei / Symbol |
| ⌘D / ⇧⌘D / ⌥⌘A | Zeile duplizieren / nächster Treffer / alle Treffer |
| ⌥⌘↑ / ⌥⌘↓ | Cursor darüber / darunter |
| ⌘B / ⇧⌘B | Passende Klammer / Lesezeichen |
| ⌘/ / ⇧⌘/ | Zeilen-/Blockkommentar |
| ⌘= / ⌘- / ⌘0 | Vergrößern / Verkleinern / Zoom zurück |
| ⌘R / ⇧⌘R / ⌥⌘R | Datei ausführen / Task / letzten Task |
| ⌃⇥ / ⌃⇧⇥ | Nächster / vorheriger Tab |
| ⇧⌘T | Geschlossenen Tab wiederöffnen |
| ⌥⌘P | Drucken |
| F4 / F5 / F9 / F10 / F11 | Debugger Start / Continue / Breakpoint / Step Over / Step Into |

## 15. Bekannte Grenzen

- Plugins: nur native macOS-Bundles nach `app/NppPlugin.h`; originale
  Windows-DLL-Plugins müssen neu gebaut werden (keine Windows-API-Emulation).
- 72 Lexer statt ~80+; Keywordsätze decken die wichtigsten Sprachen ab, nicht
  jede Sprachvariante vollständig.
- Nur zwei Editorbereiche.
- Debugger ohne Go/dlv, Exception-Breakpoints, Thread-/Registeransicht.
- Updates: „Nach Updates suchen…“ lädt das Paket nach `~/Downloads`; das Ersetzen
  der App ist manuell. Update-Quelle über Preference `update.feedURL` oder
  `NPPMacUpdateFeedURL` setzen (nur HTTPS; Manifest mit `version`, `url`,
  `sha256`, optional `notes`). Das Paket wird vor der Anzeige gegen `sha256`
  verifiziert und bei Abweichung gelöscht.
- Verteilung: `./scripts/package.sh` erzeugt ZIP/DMG; ohne Developer-ID ad-hoc
  signiert, Notarization benötigt `CODESIGN_IDENTITY` und `NOTARY_PROFILE`.
- Der automatisierte GUI-Smoke-Test deckt Fenster, Compare, Split und
  Druckvorschau ab; übrige Dialoge und Mausgesten bleiben manuell geprüft.
