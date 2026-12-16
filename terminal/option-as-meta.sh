#!/usr/bin/env bash
# Turn on "Use Option as Meta key" in Terminal profiles, so the shell's Alt keys
# work (Alt-C, Alt-G, Alt-., Alt-B/F ...):
#
#   terminal/option-as-meta.sh <profile name>...
#
# Terminal reads its profiles when it starts and, while it runs, writes its own
# copy back over any outside change. So when Terminal is closed this changes
# the profiles at once. When it's open, the profiles go on a waiting list, and
# one background job (this script with --wait) changes everything on the list
# once Terminal has quit, then exits; it gives up after a day. Later calls add
# to the list rather than starting another job. Prints one status line, in
# install.sh's style; exits non-zero if Terminal's settings can't be read.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JS="$DIR/option-as-meta.js"
STATE="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
PENDING="$STATE/option-as-meta.pending"   # profile names waiting for Terminal to quit, one per line
WORKER="$STATE/option-as-meta.pid"

# Is the waiting job running? The PID in the file is checked to really be it,
# since a PID can be reused by another program once the job has ended.
worker_running() {
  local pid
  pid=$(cat "$WORKER" 2>/dev/null) || return 1
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  ps -p "$pid" -o command= 2>/dev/null | grep -q 'option-as-meta.sh --wait'
}

# --- The waiting job ---------------------------------------------------------
if [[ "${1:-}" == "--wait" ]]; then
  trap 'rm -f "$WORKER"' EXIT
  for (( i = 0; i < 43200; i++ )); do   # every 2 seconds, for a day
    if ! pgrep -xq Terminal; then
      names=()
      if [[ -f "$PENDING" ]]; then
        while IFS= read -r line; do [[ -n "$line" ]] && names+=("$line"); done < "$PENDING"
      fi
      if (( ${#names[@]} )); then
        osascript -l JavaScript "$JS" "${names[@]}" >/dev/null 2>&1 && rm -f "$PENDING"
      fi
      exit 0
    fi
    sleep 2
  done
  exit 0
fi

# --- Called with profile names -----------------------------------------------
(( $# )) || { echo "usage: option-as-meta.sh <profile name>..." >&2; exit 1; }

if ! check=$(osascript -l JavaScript "$JS" --check "$@" 2>/dev/null); then
  echo "option-as-meta: couldn't read Terminal's settings" >&2
  exit 1
fi
needed=()
while IFS= read -r line; do
  [[ "$line" == "need "* ]] && needed+=("${line#need }")
done <<< "$check"

if (( ${#needed[@]} == 0 )); then
  echo "ok      Option as Meta key in Terminal profiles"
  exit 0
fi
plural=""; (( ${#needed[@]} > 1 )) && plural="s"

if ! pgrep -xq Terminal; then
  osascript -l JavaScript "$JS" "${needed[@]}" >/dev/null
  echo "set     Option as Meta key in ${#needed[@]} Terminal profile$plural"
  exit 0
fi

# Terminal is open: add the profiles to the waiting list (each name once), and
# start the waiting job unless it's already running
mkdir -p "$STATE"
{ cat "$PENDING" 2>/dev/null || true; printf '%s\n' "${needed[@]}"; } |
  awk 'NF && !seen[$0]++' > "$PENDING.$$"
mv -f "$PENDING.$$" "$PENDING"
if ! worker_running; then
  nohup "$DIR/option-as-meta.sh" --wait >/dev/null 2>&1 &
  echo "$!" > "$WORKER"
  disown
fi
echo "later   Option as Meta key in ${#needed[@]} Terminal profile$plural: quit Terminal (⌘Q) and reopen it to finish"
