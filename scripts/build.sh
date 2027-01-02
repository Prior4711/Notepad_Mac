#!/bin/zsh
# Phase-0 prototype build (no Xcode required): clang + make only.
# Builds Scintilla Cocoa (static) + Lexilla (static, via its makefile)
# and assembles "Notepad++.app" (ad-hoc signed).
set -euo pipefail

# Keep the deployment target consistent for every compiler invocation. Lexilla's
# makefile does not pass -mmacosx-version-min, so without this its objects are
# built for the host macOS version and trigger linker warnings against our
# macOS 12.0 minimum.
export MACOSX_DEPLOYMENT_TARGET=12.0

ROOT="${0:A:h:h}"
ARCH="${ARCH:-$(uname -m)}"
SRC="$ROOT/src"
BUILD="$ROOT/build"
OBJ="$BUILD/obj"
mkdir -p "$OBJ"

CXX="${CXX:-clang++}"
BASE_FLAGS=(-std=c++20 -O2 -DNDEBUG -DSCI_OWNREGEX -DBOOST_REGEX_STANDALONE
  -mmacosx-version-min=12.0 -arch "$ARCH" -fPIC
  -I"$SRC/scintilla/include" -I"$SRC/scintilla/src"
  -I"$SRC/scintilla/cocoa" -I"$SRC/lexilla/include" -I"$SRC/lexilla/lexlib"
  -I"$SRC/uchardet" -I"$SRC/boostregex")

echo "==> Lexilla"
LEXILLA_LIB="$SRC/lexilla/bin/liblexilla.a"
LEXILLA_STAMP="$SRC/lexilla/bin/.nppmac-deployment-target"
if [[ ! -f "$LEXILLA_LIB" || "$(cat "$LEXILLA_STAMP" 2>/dev/null || true)" != "$MACOSX_DEPLOYMENT_TARGET" ]]; then
  # Rebuild stale objects too (an old archive may have been linked for a newer
  # host macOS version before this target stamp existed).
  make -C "$SRC/lexilla/src" clean >/dev/null 2>&1 || true
  # The output directory is gitignored, so it is missing in a fresh CI
  # checkout; Lexilla's link step otherwise fails writing ../bin/liblexilla.*.
  mkdir -p "$SRC/lexilla/bin"
  make -C "$SRC/lexilla/src" -j"$(sysctl -n hw.ncpu)"
  mkdir -p "$(dirname "$LEXILLA_STAMP")"
  printf '%s\n' "$MACOSX_DEPLOYMENT_TARGET" > "$LEXILLA_STAMP"
fi

echo "==> Scintilla Cocoa (static)"
OBJS=()
for f in "$SRC"/scintilla/src/*.cxx; do
  o="$OBJ/${f:t:r}.o"
  OBJS+=("$o")
  if [[ ! -f "$o" || "$f" -nt "$o" ]]; then
    "$CXX" "${BASE_FLAGS[@]}" -c "$f" -o "$o"
  fi
done
for f in "$SRC"/scintilla/cocoa/PlatCocoa.mm "$SRC"/scintilla/cocoa/ScintillaCocoa.mm \
         "$SRC"/scintilla/cocoa/ScintillaView.mm "$SRC"/scintilla/cocoa/InfoBar.mm; do
  o="$OBJ/${f:t:r}.o"
  OBJS+=("$o")
  if [[ ! -f "$o" || "$f" -nt "$o" ]]; then
    "$CXX" "${BASE_FLAGS[@]}" -fobjc-arc -c "$f" -o "$o"
  fi
done
echo "==> Boost.Regex glue (SCI_OWNREGEX)"
for f in "$SRC"/boostregex/BoostRegExSearch.cxx "$SRC"/boostregex/UTF8DocumentIterator.cxx; do
  o="$OBJ/${f:t:r}.o"
  OBJS+=("$o")
  if [[ ! -f "$o" || "$f" -nt "$o" ]]; then
    clang++ -std=c++17 -O2 -DNDEBUG -DSCI_OWNREGEX -DBOOST_REGEX_STANDALONE \
      -mmacosx-version-min=12.0 -arch "$ARCH" -fPIC \
      -I"$SRC/boostregex" -I"$SRC/scintilla/include" -I"$SRC/scintilla/src" \
      -c "$f" -o "$o"
  fi
done
libtool -static -o "$BUILD/libscintilla.a" "${OBJS[@]}"

echo "==> uchardet (static)"
UCH_OBJS=()
for f in "$SRC"/uchardet/*.cpp; do
  o="$OBJ/uchardet-${f:t:r}.o"
  UCH_OBJS+=("$o")
  if [[ ! -f "$o" || "$f" -nt "$o" ]]; then
    clang++ -std=c++14 -O2 -DNDEBUG -mmacosx-version-min=12.0 -arch "$ARCH" \
      -I"$SRC/uchardet" -c "$f" -o "$o"
  fi
done
libtool -static -o "$BUILD/libuchardet.a" "${UCH_OBJS[@]}"

echo "==> App icon"
APP="$BUILD/Notepad++.app"
ICON_SRC="$ROOT/assets/icons/notepad.png"
ICONSET="$BUILD/AppIcon.iconset"
ICNS="$BUILD/AppIcon.icns"
if [[ -f "$ICON_SRC" ]]; then
  rm -rf "$ICONSET"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$ICON_SRC" \
      --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    dbl=$((size * 2))
    sips -z "$dbl" "$dbl" "$ICON_SRC" \
      --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$ICNS"
fi

echo "==> Notepad++ app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
"$CXX" "${BASE_FLAGS[@]}" -fobjc-arc \
  "$ROOT/app/main.mm" \
  "$BUILD/libscintilla.a" "$SRC/lexilla/bin/liblexilla.a" "$BUILD/libuchardet.a" \
  -framework Cocoa -framework QuartzCore \
  -o "$APP/Contents/MacOS/Notepad++"
cp "$ROOT/app/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ICNS" ]]; then
  cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"
fi
# Bundled plugins; user plugins live in the plugins folder instead.
mkdir -p "$APP/Contents/PlugIns"
"$CXX" -std=c++17 -O2 -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/prettyxml/PrettyXMLPlugin.cpp" \
  -o "$APP/Contents/PlugIns/PrettyXML.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/json/JSONToolsPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/JSONTools.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/markdown/MarkdownPreviewPlugin.mm" \
  -framework Cocoa -framework WebKit \
  -o "$APP/Contents/PlugIns/MarkdownPreview.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/csv/CsvViewerPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/CsvViewer.dylib"
"$CXX" -std=c++17 -O2 -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/sql/SqlFormatterPlugin.mm" \
  -o "$APP/Contents/PlugIns/SqlFormatter.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/hex/HexViewerPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/HexViewer.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/color/ColorPickerPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/ColorPicker.dylib"
"$CXX" -std=c++17 -O2 -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/texttools/TextToolsPlugin.cpp" \
  -o "$APP/Contents/PlugIns/TextTools.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/todo/TodoScannerPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/TodoScanner.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/html/HtmlPreviewPlugin.mm" \
  -framework Cocoa -framework WebKit \
  -o "$APP/Contents/PlugIns/HtmlPreview.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/generators/GeneratorsPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/Generators.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/regex/RegexTesterPlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/RegexTester.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/image/ImagePreviewPlugin.mm" \
  -framework Cocoa -framework UniformTypeIdentifiers \
  -o "$APP/Contents/PlugIns/ImagePreview.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/outline/OutlinePlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/Outline.dylib"
"$CXX" -std=c++17 -O2 -fobjc-arc -dynamiclib \
  -I"$ROOT/app" -mmacosx-version-min=12.0 -arch "$ARCH" \
  "$ROOT/plugins/compare/ComparePlugin.mm" \
  -framework Cocoa \
  -o "$APP/Contents/PlugIns/Compare.dylib"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "BUILT $APP"
