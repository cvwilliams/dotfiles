#!/usr/bin/env bash
# tests/option-as-meta.sh -- checks terminal/option-as-meta.sh without touching
# Terminal: osascript and pgrep are replaced by stand-ins that keep a pretend
# Terminal's profiles in a temporary folder. Exits non-zero on failure.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO/terminal/option-as-meta.sh"
T="$(mktemp -d)"
FAKE="$T/terminal"                       # on/<name>: profile has it; running: Terminal is open
export FAKE XDG_CACHE_HOME="$T/cache"
STATE="$XDG_CACHE_HOME/dotfiles"
mkdir -p "$T/bin" "$FAKE/on"
failures=0
fail() { echo "option-as-meta ($1): $2"; failures=$((failures + 1)); }
unrelated=""
# shellcheck disable=SC2329  # run by the EXIT trap below
cleanup() {
  [[ -n "$unrelated" ]] && kill "$unrelated" 2>/dev/null
  [[ -f "$STATE/option-as-meta.pid" ]] && kill "$(cat "$STATE/option-as-meta.pid")" 2>/dev/null
  rm -rf "$T"
}
trap cleanup EXIT

# osascript -l JavaScript <js> [--check] <name>...
cat > "$T/bin/osascript" <<'EOF'
#!/usr/bin/env bash
[[ -f "$FAKE/fail" ]] && exit 1
shift 3
check=0; [[ "${1:-}" == --check ]] && { check=1; shift; }
for name in "$@"; do
  if [[ -f "$FAKE/on/$name" ]]; then echo "ok $name"
  elif (( check )); then echo "need $name"
  else touch "$FAKE/on/$name"; echo "set $name"; fi
done
EOF
cat > "$T/bin/pgrep" <<'EOF'
#!/usr/bin/env bash
[[ -f "$FAKE/running" ]]
EOF
chmod +x "$T/bin/osascript" "$T/bin/pgrep"
export PATH="$T/bin:$PATH"

# Terminal closed: changed at once
out=$("$SCRIPT" "A Dark" "A Light")
[[ "$out" == set*"2 Terminal profiles"* ]] || fail "closed" "printed: $out"
[[ -f "$FAKE/on/A Dark" && -f "$FAKE/on/A Light" ]] || fail "closed" "profiles weren't changed"
out=$("$SCRIPT" "A Dark")
[[ "$out" == ok* ]] || fail "already on" "printed: $out"

# Terminal open: profiles wait, and calls add to the list with one job
touch "$FAKE/running"
out=$("$SCRIPT" "B Dark" "B Light")
[[ "$out" == later* ]] || fail "open" "printed: $out"
[[ -f "$FAKE/on/B Dark" ]] && fail "open" "changed a profile while Terminal was open"
first=$(cat "$STATE/option-as-meta.pid")
"$SCRIPT" "C Dark" "B Dark" >/dev/null
[[ "$(cat "$STATE/option-as-meta.pid")" == "$first" ]] || fail "open" "a second call started another job"
kill -0 "$first" 2>/dev/null || fail "open" "the first job was stopped"
[[ "$(sort "$STATE/option-as-meta.pending" | tr '\n' ,)" == "B Dark,B Light,C Dark," ]] \
  || fail "open" "waiting list: $(tr '\n' , < "$STATE/option-as-meta.pending")"

# Terminal quits: every waiting profile is changed, and the job cleans up
rm "$FAKE/running"
for _ in 1 2 3 4 5 6; do [[ -f "$STATE/option-as-meta.pid" ]] || break; sleep 1; done
for p in "B Dark" "B Light" "C Dark"; do
  [[ -f "$FAKE/on/$p" ]] || fail "after quit" "$p wasn't changed"
done
[[ -f "$STATE/option-as-meta.pid" ]] && fail "after quit" "the job left its PID file"
[[ -f "$STATE/option-as-meta.pending" ]] && fail "after quit" "the waiting list is still there"

# A leftover PID file naming another program: it's left alone and a job starts
sleep 60 & unrelated=$!; disown
echo "$unrelated" > "$STATE/option-as-meta.pid"
touch "$FAKE/running"
"$SCRIPT" "D Dark" >/dev/null
kill -0 "$unrelated" 2>/dev/null || fail "stale PID" "an unrelated program was stopped"
[[ "$(cat "$STATE/option-as-meta.pid")" != "$unrelated" ]] || fail "stale PID" "no job was started"

# Terminal's settings can't be read: it fails instead of saying ok
touch "$FAKE/fail"
if out=$("$SCRIPT" "E Dark" 2>&1); then fail "unreadable" "exited 0, printed: $out"; fi

exit $(( failures > 0 ))
