# Notepad++ 0.5.0 (Phase 5)

![Version](https://img.shields.io/badge/version-0.5.0-blue)
![Platform](https://img.shields.io/badge/platform-macOS%2012%2B-lightgrey)
![License](https://img.shields.io/badge/license-MIT-green)
[![CI](https://github.com/Prior4711/Notepad_Mac/actions/workflows/ci.yml/badge.svg)](https://github.com/Prior4711/Notepad_Mac/actions/workflows/ci.yml)

**Repository:** <https://github.com/Prior4711/Notepad_Mac>

> **Dokumentation:** [Benutzerhandbuch](docs/de/BENUTZERHANDBUCH.md) ·
> [Entwicklerdokumentation](docs/de/ENTWICKLERDOKUMENTATION.md) ·
> [Tests](docs/de/TESTS.md) · [Tastenkürzel](docs/de/SHORTCUTS.md) ·
> [Änderungsübersicht](docs/de/CHANGELOG.md)
>
> **English Documentation:** [README](README.md) ·
> [User Manual](docs/en/USER_MANUAL.md) ·
> [Developer Guide](docs/en/DEVELOPER_GUIDE.md) ·
> [Tests](docs/en/TESTS.md) · [Shortcuts](docs/en/SHORTCUTS.md) ·
> [Changelog](docs/en/CHANGELOG.md)

Nativer macOS-Klon der Kernfunktionen von Notepad++ auf Basis von Scintilla 5.7.0
und Lexilla 5.6.0, ohne Plugin-System. Eine einzelne Objective-C++-Quelldatei
(`app/main.mm`), gebaut mit `clang++`/`make` über `scripts/build.sh` (Xcode nur als
Werkzeug für die Kommandozeilen-Entwicklerwerkzeuge).

## Voraussetzungen

- macOS 12 oder neuer (Apple Silicon oder Intel)
- Xcode Command Line Tools (`clang++`, `make`, `libtool`)
- Für optionale Funktionen: `git`, `curl`, OpenSSH (`sftp`), `lldb-dap` (Xcode),
  `python3` + `debugpy`, `rustc`/`cargo`

## Repository-Struktur

```
app/                  Objective-C++-Quellcode (main.mm) und Info.plist
src/                  eingebettete Drittanbieter (Scintilla, Lexilla, uchardet, Boost.Regex)
stub/                 windows.h-Stub für Lexilla
testdata/             Fixtures für die Tests
scripts/build.sh      baut build/Notepad++.app
scripts/package.sh    erzeugt ZIP, DMG und SHA256SUMS in dist/
scripts/test.sh       Headless-Testlauf
docs/de/             deutsche Dokumentation
docs/en/              englische Dokumentation
.github/              CI-/Release-Workflows und Issue-Vorlagen
build/, dist/         generierte Artefakte (in .gitignore)
```

## Bauen und starten

```sh
./scripts/build.sh
"./build/Notepad++.app/Contents/MacOS/Notepad++" [datei] [datei2]
```

- Ohne Datei: letzte Session oder ein leerer Editor (ein Bereich).
- Mit einer Datei: ein Editorbereich, volle Breite.
- Mit zwei Dateien: erste links, zweite rechts, Vergleich startet automatisch.
- Die gebündelten Drittanbieter-Quellen unter `src/` werden nicht verändert (siehe `THIRD_PARTY_NOTICES.md`).

### Release-Paket erstellen

```sh
./scripts/package.sh
```

Erzeugt `dist/Notepad++-0.5.0.zip`, `Notepad++-0.5.0.dmg` und
`SHA256SUMS.txt`. Ohne weitere Angaben wird ad-hoc signiert (lokal nutzbar).
Für echte Verteilung:

```sh
CODESIGN_IDENTITY="Developer ID Application: …" ./scripts/package.sh
CODESIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="mein-profil" ./scripts/package.sh
```

`NOTARY_PROFILE` stammt aus `xcrun notarytool store-credentials`; das Skript
lädt hoch, wartet, stapelt das Ticket und validiert es.

### Updates prüfen

**Hilfe → Nach Updates suchen…** liest ein JSON-Manifest von `update.feedURL`
(Preference) bzw. `NPPMacUpdateFeedURL` (Info.plist):
`{"version":"0.5.0","url":"https://…/Notepad++-0.5.0.zip","sha256":"<64 Hex-Zeichen>","notes":"…"}`.
Feed- und Paket-URLs müssen `https://` verwenden; das geladene Paket wird vor
der Anzeige gegen `sha256` geprüft und bei Abweichung verworfen. Ist die
Version neuer, wird das Paket nach `~/Downloads` geladen und im Finder angezeigt.

## Funktionen (Auszug)

- **Editor:** Tabs mit Drag-Reorder, Split (2 Bereiche, vertikal oder
  horizontal über Ansicht → Horizontal teilen), Spaltenmodus, Multi-Cursor,
  Zeilenoperationen, Case-Umwandlung, Kommentar-Toggle, Folding, Bookmarks,
  Auto-Einrückung, Klammern-/Tag-Autoclose, Overtype, Read-Only, Zoom.
- **Suchen:** Leiste mit Historie, Regex (Boost), Whole Word, In Selection,
  erweiterter Modus (`\n`, `\r`, `\t`, `\0`, `\xHH`, `\uHHHH` in Suchen und
  Ersetzen), Find/Replace in Dateien mit Ausschlussfiltern, Trefferliste,
  Markierungen.
- **Encodings:** 17 Kodierungen, BOM/UTF-16/uchardet, Reload mit Kodierung,
  EOL-Umwandlung, Statusleiste.
- **Vergleich:** Zeilen- und Zeichen-Diff, Added/Removed/Changed/Moved,
  Ignore-Optionen, Diff Overview, Sync Scroll, Live-Aktualisierung beim Tippen,
  Erhalt bei Tab-Wechsel/Schließen/Swap Views.
- **Sprachen:** 72 Sprachprofile mit echten Lexilla-Lexern (u. a. C/C++,
  C#, Java, JavaScript, TypeScript, Go, Rust, Python, Kotlin, Swift, Dart, Zig,
  Nim, Julia, Erlang, Haskell, OCaml, F#, Ada, COBOL, VHDL, Verilog, MATLAB,
  SQL/MySQL, HTML/XML/CSS, JSON, YAML, TOML, Markdown, LaTeX, Shell, PowerShell,
  Ruby, Perl, PHP, Lua, R, Fortran, Pascal, Tcl, Lisp, D, Stata, Nix,
  Inno Setup, NSIS, BibTeX, AsciiDoc, Troff u. v. m.) inkl. Keywordsätzen und
  Theme-Farben für die neuen Lexer.
- **UDL:** vier Keyword-Gruppen, zwei String-Begrenzer, zwei Zeilenkommentare,
  Blockkommentare, Operatoren, Ignore-Case, Theme-Farben, **Folding** (nach
  Einrückung und für Blockkommentare) sowie **XML-Import/Export** des
  UDL-Dialogs.
- **Workspace & Fenster:** Ordner als Workspace mit **mehreren Wurzelordnern**
  (Sidebar „Ordner hinzufügen…“, „Wurzel entfernen“; Go to File/Definition
  durchsuchen alle Wurzeln), **Tab in anderes Fenster / neues Fenster
  verschieben** (auch ungespeicherte Puffer) per Distributed Notifications.
- **Einstellungen:** Import/Export als JSON-Backup (Editor, Themes, Sprache,
  Workspace, FTP, Debug, Shortcuts, Makros, UDL, Suchverlauf; ohne Session und
  Fensterpositionen) über das Einstellungen-Menü.
- **App-Icon:** `assets/icons/notepad.png` wird beim Build zu `AppIcon.icns`
  konvertiert, im Bundle unter `Contents/Resources` abgelegt und als
  Programme-/Dock-Icon verwendet (`CFBundleIconFile`).
- **Darstellung:** 12 integrierte Themes (Light, GitHub Light, Solarized Light,
  Gruvbox Light, Dark, Solarized Dark, Monokai, Dracula, Nord, One Dark,
  Gruvbox Dark, Tokyo Night) + eigene `.theme`-Dateien,
  Schriftart/-größe (9–32 pt, Standard 15) für alle Syntax-Stile, Cursorzeile,
  UI Deutsch/Englisch.
- **Druck:** Druck mit Syntaxfarben und Zeilennummern sowie Druckvorschau
  (Datei → Druckvorschau…) mit echten Seitenumbrüchen (Papierformat, Ränder,
  Seitenzahlen, mehrseitige Anzeige).
- **Sessions:** automatische Sitzung, benannte Sessions, Crash-Recovery,
  externe Änderungen, Auto-Save, `.bak`, Trim Trailing.
- **Tools-Menü:** MD5/SHA-1/SHA-256/SHA-512 (Auswahl, Dokument, Datei), URL- und
  Base64-Kodierung/Dekodierung, ASCII ↔ HEX, IPv4 (Integer/HEX), IPv6
  (Lang-/Kurzform) und HEX ↔ RGB.
- **Plugins:** natives Plugin-System mit Notepad++-kompatibler API
  (`setInfo`/`getFuncs`/`beNotified`, `sendMessage` für SCI_*/NPPM_*;
  `.dylib`-Bundles in den Plugins-Ordner legen; die Funktionen jedes Plugins
  erscheinen gruppiert unter **Plugins → <Plugin>** — etwa die Compare-Schalter
  **Ignore Case**/**Ignore Whitespace**/**Ignore Empty Lines** unter
  **Plugins → Compare**; mitgelieferte Plugins: Compare, PrettyXML, JSONTools, MarkdownPreview, CsvViewer, SqlFormatter, HexViewer, ColorPicker, TextTools, TodoScanner, HtmlPreview, Generators, RegexTester, ImagePreview, Outline).
  Windows-DLL-Plugins müssen für macOS neu gebaut werden.
- **Werkzeuge:** Debugger (DAP: `lldb-dap`, `debugpy`), Task-Runner (`tasks.json`),
  Syntaxprüfung mit Squiggles, Rechtschreibung, Druck mit Syntaxfarben, Makros,
  Funktionsliste, Projekte, Ordner als Workspace, Dokumentkarte,
  Zwischenablage-Historie, Zeichenpanel.
- **Integrationen unter „Tools“:**
  - **Git (oberhalb von FTP):** Show Git Panel (⌥⌘G) mit Status/Branch,
    Refresh, Stage/Unstage Active File, Stage/Unstage All, Commit…, Clone
    Repository…. Der aktuelle Branch erscheint im Fenstertitel.
  - **FTP/FTPS:** Einstellungen, Upload/Download der aktuellen Datei,
    Verbindungstest über `/usr/bin/curl`. Passwörter liegen in
    `~/Library/Application Support/NppMac/ftp-credentials.json` (Rechte 0600).
    SFTP läuft über OpenSSH (`/usr/bin/sftp`) und funktioniert unabhängig vom
    curl-Build; optional mit SSH-Schlüsseldatei und strikter Host-Key-Prüfung
    (`ftp.strictHostKeyChecking`, Standard `accept-new`).
- **Multi-Window:** Datei → Neues Fenster (⌥⌘N) bzw. In neuem Fenster öffnen…
  (⇧⌥⌘O) startet eine unabhängige Instanz; Zusatzfenster überschreiben weder
  Session noch Recovery-Snapshot der Hauptinstanz.

## Shortcuts (Auswahl)

| Kürzel | Aktion |
|---|---|
| ⌘N / ⌥⌘N | Neue Datei / Neues Fenster |
| ⌘O / ⇧⌥⌘O | Öffnen… / in neuem Fenster öffnen |
| ⌘S / ⇧⌘S | Speichern / Speichern unter |
| ⌘F / ⌘G / ⇧⌘G | Suchen / weitersuchen / rückwärts |
| ⌘P / ⇧⌘O | Gehe zu Datei / Symbol |
| ⌘R / ⇧⌘R / ⌥⌘R | Datei ausführen / Task / letzten Task |
| ⌥⌘↑ / ⌥⌘↓ | Cursor darüber / darunter |
| ⇧⌘D / ⌥⌘A | Nächster Treffer / alle Treffer auswählen |
| ⌃⇥ / ⌃⇧⇥ | Nächster / vorheriger Tab |
| ⇧⌘T | Geschlossenen Tab wiederöffnen |
| F4 / F5 / F9 / F10 / F11 | Debugger: Start / Continue / Breakpoint / Step Over / Step Into |

Alle weiteren Kürzel: Einstellungen → Tastenkürzel-Zuordnung.

## Datenverzeichnis

`~/Library/Application Support/NppMac/`

- `tasks.json` – globale Tasks, `themes/` – eigene Themes, `sessions/` – benannte
  Sessions, `recovery/` – Crash-Snapshot, `ftp-credentials.json` – FTP-Passwörter.

## Tests

Alle Tests auf einmal:

```sh
./scripts/test.sh
RUN_GUI_TESTS=1 ./scripts/test.sh   # inkl. GUI-Smoke-Test
```

Oder einzeln über Kommandozeilenschalter, z. B.:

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

Alle Testschalter stehen am Ende von `app/main.mm` in `main()`; Details in
[docs/de/TESTS.md](docs/de/TESTS.md). `scripts/test.sh` führt aktuell 75
Headless-Tests aus (einschließlich Git-, FTP-, SFTP- und Debugger-Tests; der
GUI-Smoke-Test läuft nur mit `RUN_GUI_TESTS=1`).

## Sicherheit und Robustheit

- **Update-Prüfung:** nur HTTPS für Feed und Paket, Manifest mit Pflicht-`sha256`,
  Paket wird vor der Anzeige verifiziert und bei Abweichung gelöscht.
- **XML:** UDL-Import und XML-Syntaxprüfung lösen keine externen Entities/DTDs
  auf; `DOCTYPE`/`ENTITY` werden beim UDL-Import abgelehnt.
- **Shell:** Variablen im Run-Dialog werden kontextabhängig shell-escaped;
  Auto-Tasks (C/C++/Rust/Java) übergeben Pfade als Positionsparameter statt sie
  in den Shell-Befehl einzusetzen. Task- und FTP/SFTP-Aufrufe nutzen keine
  interaktive Shell.
- **Tab-Transfer:** Fenster-Registry und Transfer-Payloads sind per Instanz-Token
  authentifiziert; akzeptiert werden nur private `0600`-Dateien im
  Transfer-Verzeichnis mit gültigem JSON-Schema.
- **Dateirechte:** FTP-Zugangsdaten, Transfer-Payloads, Fenster-Registry und
  Recovery-Snapshots werden direkt mit `0600` geschrieben; die zugehörigen
  Verzeichnisse werden mit `0700` angelegt.
- **Eingabevalidierung:** Recovery-Manifest (`buffer`, `side`, `encoding`),
  Session-Daten aus `NSUserDefaults` und DAP-Antworten werden typgeprüft, bevor
  sie verwendet werden.
- **SFTP:** optional strikte Host-Key-Prüfung (`ftp.strictHostKeyChecking`);
  Standard ist `accept-new` (TOFU).

## Bekannte Grenzen

- Kein Plugin-System (Vorgabe).
- 72 statt ~80+ Lexer von Notepad++; Keywordsätze decken die wichtigsten
  Sprachen ab, nicht jede Sprachvariante vollständig.
- Nur zwei Editorbereiche.
- Debugger ohne Go/dlv, Exception-Breakpoints, Thread-/Registeransicht.
- Update-Prüfung lädt das Paket nur herunter (kein automatisches Selbst-Ersetzen);
  Notarization benötigt eigene Developer-ID-Zugangsdaten.
- Automatisierter GUI-Smoke-Test deckt Fenster, Compare, Split und Druckvorschau
  ab; übrige Dialoge/Mausgesten bleiben manuell geprüft.
