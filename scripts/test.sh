#!/bin/zsh
# Headless test suite. Build first with ./scripts/build.sh.
# Set RUN_GUI_TESTS=1 to also run the GUI smoke test (needs a macOS window server).
set -u

ROOT="${0:A:h:h}"
B="$ROOT/build/Notepad++.app/Contents/MacOS/Notepad++"
TD="$ROOT/testdata"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/nppmac-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

if [[ ! -x "$B" ]]; then
  echo "Binary not found: $B (run ./scripts/build.sh first)" >&2
  exit 1
fi

fail=0
passed=0
check() {
  local label="$1"; shift
  local out rc
  out=$("$B" "$@" 2>/dev/null)
  rc=$?
  if [[ $rc -ne 0 ]]; then
    echo "FAIL $label (exit $rc): ${out##*$'\n'}"
    fail=1
  else
    passed=$((passed + 1))
  fi
}

# Tests without arguments.
for t in \
  --menutest --plugintest --prettyxmltest --jsontooltest --markdownpreviewtest --csvviewertest --sqlformatertest --hexviewertest --colorpickertest --texttoolstest --todoscannertest --htmlpreviewtest --generatorstest --regexviewertest --imagepreviewtest --outlinetest --compareplugintest --localetest --shortcuttest --twopanetest --livecomparetest \
  --fonttest --multiwindowtest --swapviewstest --recoverytest --namedsessiontest \
  --closesidestest --sessiontest --recenttest --filetest --editopstest \
  --linoptest --commenttest --indenttest --autoclosetest --tagclosetest \
  --bracetest --foldtest --foldalltest --bookmarktest --tabtest --reopentest \
  --cursortest --occurtest --wordcomptest --smarttest --cliptest --comforttest \
  --autosavetest --baktest --trimtest --externaltest --reopenenctest \
  --findalltest --multifindtest --fifexcludetest --inseltest --marktest \
  --problemtest --diffoverviewtest --phase2btest --paritytest --udltest \
  --udlfoldxmltest --printpreviewtest --printtest --updatetest \
  --fifextendedtest --recordertest --workspacetest --transfertest --launchjsontest \
  --tasktest --task2test --projecttest --summarytest --spelltest --debugpausetest
do
  check "$t" "$t"
done

# Tests with fixture arguments.
check "--selftest" --selftest "$TD/sample.cpp" "$TMP/self.cpp"
check "--comparetest" --comparetest "$TD/compare-a.txt" "$TD/compare-b.txt"
check "--findtest" --findtest "$TD/sample.cpp" "$TMP/find.cpp" hello world
check "--regextest" --regextest "$TD/sample.cpp" "$TMP/regex.cpp" 'int' 'long'
check "--encodingtest" --encodingtest "$TD/enc-cp1252.txt" "$TMP/enc.txt"
check "--autotest" --autotest "$TD/sample.cpp"
check "--themetest" --themetest "$TD/sample.cpp"
check "--fiftest" --fiftest "$TD" "$TMP/fif"
check "--maptest" --maptest "$TD/sample.cpp"
check "--foldertest" --foldertest "$TD"
check "--functiontest" --functiontest "$TD/sample.cpp"
check "--macrotest" --macrotest "$TD/sample.cpp" "$TMP/macro.txt"
if [[ -x /usr/sbin/sshd && -x /usr/bin/ssh-keygen ]]; then
  check "--sftptest" --sftptest
else
  echo "SKIP --sftptest (sshd/ssh-keygen not available)"
fi
if [[ "${RUN_GUI_TESTS:-0}" == "1" ]]; then
  check "--guitest" --guitest "$TD/sample.cpp" "$TD/hello.py"
fi

echo "$passed passed, $fail failed"
exit $fail
