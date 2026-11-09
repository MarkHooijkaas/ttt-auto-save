#!/usr/bin/env bash
# Runs the plugin in a real, headless ttt with a throwaway config directory.
# Usage: tests/run.sh   (needs ttt on PATH)
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PLUGIN="$ROOT/plugin.lua"
TMP=$(mktemp -d)
trap '[ -n "${KEEP:-}" ] || rm -rf "$TMP"' EXIT
failures=0

pass() { printf 'PASS  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; failures=$((failures + 1)); }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (got '$2', want '$3')"; fi; }

# Fresh config, files and plugin state for each test. $1 is the stored state.
setup() {
	rm -rf "$TMP/cfg" "$TMP"/*.txt
	mkdir -p "$TMP/cfg/state/plugins"
	printf '{"editor":{"insertFinalNewline":false}}\n' > "$TMP/cfg/settings.json"
	printf '%s\n' "$1" > "$TMP/cfg/state/plugins/auto-save.json"
	printf 'alpha\n' > "$TMP/a.txt"
	printf 'bravo\n' > "$TMP/b.txt"
}

run() {
	TTT_CONFIG_DIR="$TMP/cfg" timeout 60 ttt --size 100x24 "$@" > /dev/null 2>&1
}

first_line() { head -n 1 "$1"; }

# --- Path detection: run the plugin's own is_real_file inside ttt ---
setup '{}'
{
	echo 'local ttt = require("ttt")'
	echo 'local editor = require("ttt.editor")'
	awk '/^local function is_real_file/,/^end$/' "$PLUGIN"
	cat <<'EOF'
local cases = {
	{ "/home/me/a.txt", true }, { "C:\\work\\file.txt", true }, { "c:/work/file.txt", true },
	{ "D:\\", true }, { "\\\\server\\share\\file.txt", true },
	{ "untitled", false }, { "Untitled-1", false }, { "", false }, { "C:", false },
	{ "C:file.txt", false }, { "relative/file.txt", false },
}
local out = {}
for _, c in ipairs(cases) do
	out[#out + 1] = c[1] .. "|" .. tostring(is_real_file(c[1])) .. "|" .. tostring(c[2])
end
out[#out + 1] = "cases|" .. #cases
ttt.set_timeout(300, function()
	editor.insert(1, 1, table.concat(out, "\n") .. "\n")
	ttt.exec_command("file.save")
end)
ttt.register({})
EOF
} > "$TMP/path_test.lua"
: > "$TMP/paths.txt"
run --plugin "$TMP/path_test.lua" "$TMP/paths.txt" --exec "wait 1500; quit"
printf '\n' >> "$TMP/paths.txt" # the last line has no newline, and read would skip it
checked=0
while IFS='|' read -r path got want; do
	if [ "$path" = "cases" ]; then
		check "path detection ran every case" "$checked" "$got"
	elif [ -n "$want" ]; then
		check "path detection: '$path'" "$got" "$want"
		checked=$((checked + 1))
	fi
done < "$TMP/paths.txt"
grep -q '^cases|' "$TMP/paths.txt" || fail "path detection (no output)"

# --- afterDelay ---
setup '{"mode":"afterDelay","delay":1000}'
run --plugin "$PLUGIN" "$TMP/a.txt" --exec "wait-for alpha; type X; wait 2000; quit"
check "afterDelay saves after the delay" "$(first_line "$TMP/a.txt")" "Xalpha"

setup '{"mode":"afterDelay","delay":5000}'
run --plugin "$PLUGIN" "$TMP/a.txt" --exec "wait-for alpha; type X; wait 1000; quit"
check "afterDelay does not save before the delay" "$(first_line "$TMP/a.txt")" "alpha"

setup '{"mode":"afterDelay","delay":5000}'
run --plugin "$PLUGIN" "$TMP/a.txt" "$TMP/b.txt" \
	--exec "wait-for bravo; key alt+,; wait-for alpha; type X; key alt+.; wait-for bravo; type Y; wait 300; quit"
check "afterDelay saves the previous file on tab switch" "$(first_line "$TMP/a.txt")" "Xalpha"
check "tab switch keeps the new tab active" "$(first_line "$TMP/b.txt")" "bravo"

# --- onFocusChange ---
setup '{"mode":"onFocusChange"}'
run --plugin "$PLUGIN" "$TMP/a.txt" --exec "wait-for alpha; type X; wait 1500; quit"
check "onFocusChange does not save while the file stays active" "$(first_line "$TMP/a.txt")" "alpha"

setup '{"mode":"onFocusChange"}'
run --plugin "$PLUGIN" "$TMP/a.txt" "$TMP/b.txt" \
	--exec "wait-for bravo; key alt+,; wait-for alpha; type X; key alt+.; wait 300; quit"
check "onFocusChange saves when switching files" "$(first_line "$TMP/a.txt")" "Xalpha"

# --- off ---
setup '{"mode":"off"}'
run --plugin "$PLUGIN" "$TMP/a.txt" "$TMP/b.txt" \
	--exec "wait-for bravo; key alt+,; wait-for alpha; type X; key alt+.; wait 1500; quit"
check "off never saves" "$(first_line "$TMP/a.txt")" "alpha"

# --- untitled buffers ---
setup '{"mode":"afterDelay","delay":200}'
run --plugin "$PLUGIN" "$TMP/a.txt" --exec "wait-for alpha; key ctrl+n; type hello; wait 1000; screenshot $TMP/untitled.txt; quit"
if grep -qi 'save as' "$TMP/untitled.txt"; then
	fail "untitled buffers are not auto-saved (Save As opened)"
else
	pass "untitled buffers are not auto-saved"
fi

# --- commands persist the mode and delay ---
setup '{}'
run --plugin "$PLUGIN" "$TMP/a.txt" \
	--exec "wait-for alpha; exec \"Auto Save: Set Delay\"; wait-for Milliseconds; key ctrl+a; type 3000; key enter; wait-for \"3000 ms\"; exec \"Auto Save: Save When Switching Files\"; wait 300; quit"
state=$(tr -d ' \n' < "$TMP/cfg/state/plugins/auto-save.json")
case "$state" in
*'"delay":3000'*'"mode":"onFocusChange"'*) pass "commands persist the delay and mode" ;;
*) fail "commands persist the delay and mode (state: $state)" ;;
esac

echo
if [ "$failures" -eq 0 ]; then
	echo "All tests passed."
else
	echo "$failures test(s) failed."
	exit 1
fi
