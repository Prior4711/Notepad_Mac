# Third-Party Notices

Notepad++ Mac bundles the following open-source components as source under `src/`:

| Component | Location | License |
|---|---|---|
| Scintilla | `src/scintilla/` | Historical Permission Notice and Disclaimer (HPND); see `src/scintilla/License.txt` |
| Lexilla | `src/lexilla/` | Historical Permission Notice and Disclaimer (HPND); see `src/lexilla/License.txt` |
| uchardet | `src/uchardet/` | MPL 2.0 / LGPL 2.1 (see headers and `src/uchardet/README.TXT`) |
| Boost.Regex (header subset and regex glue) | `src/boostregex/` | Boost Software License 1.0 (see license notices in the source/headers) |

Notepad++ itself is a separate project by Don Ho and contributors
(https://notepad-plus-plus.org/, GPL-3.0). This repository is an independent,
from-scratch macOS implementation using the Scintilla and Lexilla libraries;
it does not include or modify Notepad++ source code.
