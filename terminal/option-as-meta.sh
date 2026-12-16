#!/usr/bin/env bash
# Turn on "Use Option as Meta key" in Terminal profiles, so the shell's Alt keys
# work (Alt-C, Alt-G, Alt-., Alt-B/F ...):
#
#   terminal/option-as-meta.sh <profile name>...
#
# Terminal reads its profiles when it starts and, while it runs, writes its own
# copy back over any outside change. So when Terminal is closed this changes
# the profiles at once; when it's open, a small background job waits for it to
# quit, makes the change, and exits (it gives up after a day). Prints one
# status line, in install.sh's style.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JS="$DIR/option-as-meta.js"
STATE="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles"
WAITING="$STATE/option-as-meta.pid"

(( $# )) || { echo "usage: option-as-meta.sh <profile name>..." >&2; exit 1; }

need=$(osascript -l JavaScript "$JS" --check "$@" 2>/dev/null | grep -c '^need ' || true)
if (( need == 0 )); then
  echo "ok      Option as Meta key in Terminal profiles"
  exit 0
fi
plural=""; (( need > 1 )) && plural="s"

if ! pgrep -xq Terminal; then
  osascript -l JavaScript "$JS" "$@" >/dev/null
  echo "set     Option as Meta key in $need Terminal profile$plural"
  exit 0
fi

# Terminal is open: wait for it to quit (one waiting job at a time)
mkdir -p "$STATE"
if [[ -f "$WAITING" ]] && kill -0 "$(cat "$WAITING")" 2>/dev/null; then
  kill "$(cat "$WAITING")" 2>/dev/null || true   # replace it: this call may name more profiles
fi
# shellcheck disable=SC2016  # the $ in the script are for the inner bash
nohup bash -c '
  js=$1; shift
  for (( i = 0; i < 43200; i++ )); do   # every 2 seconds, for a day
    if ! pgrep -xq Terminal; then osascript -l JavaScript "$js" "$@" >/dev/null 2>&1; break; fi
    sleep 2
  done
' option-as-meta "$JS" "$@" >/dev/null 2>&1 &
echo "$!" > "$WAITING"
disown
echo "later   Option as Meta key in $need Terminal profile$plural: quit Terminal (⌘Q) and reopen it to finish"
