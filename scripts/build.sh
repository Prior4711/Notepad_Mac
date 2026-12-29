#!/bin/zsh
# Phase-0 prototype build (no Xcode required): clang + make only.
# Builds Scintilla Cocoa (static) + Lexilla (static, via its makefile)
# and assembles "Notepad++.app" (ad-hoc signed).
set -euo pipefail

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
if [[ ! -f "$SRC/lexilla/bin/liblexilla.a" ]]; then
  make -C "$SRC/lexilla/src" -j"$(sysctl -n hw.ncpu)"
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

echo "==> Notepad++ app"
APP="$BUILD/Notepad++.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
"$CXX" "${BASE_FLAGS[@]}" -fobjc-arc \
  "$ROOT/app/main.mm" \
  "$BUILD/libscintilla.a" "$SRC/lexilla/bin/liblexilla.a" "$BUILD/libuchardet.a" \
  -framework Cocoa -framework QuartzCore \
  -o "$APP/Contents/MacOS/Notepad++"
cp "$ROOT/app/Info.plist" "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "BUILT $APP"
