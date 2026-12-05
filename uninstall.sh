#!/usr/bin/env bash
# Undo install.sh: remove the links into this repo, put back the files they
# replaced, and delete the caches and saved state these dotfiles made.
#
#   ./uninstall.sh        show what will happen, then ask
#   ./uninstall.sh -y     don't ask
#   ./uninstall.sh -n     only show what would happen
#
# What's yours is kept: shell history, ~/.gitconfig.local, ~/.zshrc.local,
# ~/.zprofile.local, and your own emily cheat sheets. macOS preferences from
# macos.sh and Terminal profiles stay as they are (they're settings, not
# files; see the notes at the end). The repo itself isn't deleted.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mode=ask
case "${1:-}" in
  -y|--yes) mode=yes ;;
  -n|--dry-run) mode=list ;;
  "") ;;
  -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "usage: uninstall.sh [-y | -n]" >&2; exit 2 ;;
esac

# Never act on a home folder that isn't one
if [[ -z "${HOME:-}" || "$HOME" == / || ! -d "$HOME" ]]; then
  echo "uninstall: HOME isn't set to a folder" >&2; exit 1
fi

# A folder from an XDG variable, if it's a sensible absolute path, else the default
xdg() {   # xdg <value> <default>
  if [[ "$1" == /?* && "$1" != "$HOME" ]]; then echo "$1"; else echo "$2"; fi
}
CACHE="$(xdg "${XDG_CACHE_HOME:-}" "$HOME/.cache")"
CONFIG="$(xdg "${XDG_CONFIG_HOME:-}" "$HOME/.config")"
STATE="$(xdg "${XDG_STATE_HOME:-}" "$HOME/.local/state")"
DATA="$(xdg "${XDG_DATA_HOME:-}" "$HOME/.local/share")"

short() { echo "${1/#$HOME/~}"; }

# Presentation mode (the toolbox's `present`) keeps the settings it changed
# so it can put them back. Removing that would lose them.
if [[ -s "$STATE/toolbox/present" ]]; then
  echo "Presentation mode is on. Run: present off   (it puts your settings back), then run this again." >&2
  exit 1
fi

# --- The plan -------------------------------------------------------------------
actions=()   # "kind|path|extra", carried out in order
plan() { actions+=("$1|$2|${3:-}"); }

# The links install.sh makes: `link <file in repo> <path under $HOME>` lines
while read -r _ src dest _; do
  target="$HOME/$dest"
  if [[ -L "$target" && "$target" -ef "$DOTFILES/$src" ]]; then
    plan unlink "$target"
    # The newest backup install.sh made of what was there before (not one
    # that is itself a link into this repo)
    backup=""
    for b in "$target".backup-*; do
      [[ -e "$b" || -L "$b" ]] || continue
      [[ -L "$b" && "$b" -ef "$DOTFILES/$src" ]] && continue
      backup="$b"
    done
    if [[ -n "$backup" ]]; then
      plan restore "$backup" "$target"
    elif [[ "$dest" == .gitconfig && -f "$HOME/.gitconfig.local" ]]; then
      # Without the repo's gitconfig nothing would read ~/.gitconfig.local
      # (your name, email, signing keys), so a small ~/.gitconfig includes it
      plan gitconfig "$target"
    fi
  elif [[ -e "$target" || -L "$target" ]]; then
    plan keep "$target" "not a link into this repo"
  fi
done < <(grep -E '^link [^ ]+ [^ ]+' "$DOTFILES/install.sh")

# Caches and state only these dotfiles use
for path in \
  "$CACHE/dotfiles" \
  "$CONFIG/dotfiles" \
  "$HOME/.zcompdump" "$HOME/.zcompdump.zwc" \
  "$HOME/.zsh/cache" \
  "$STATE/zsh/z" \
  "$STATE/toolbox" \
  "$HOME/.vim/undo"; do
  [[ -e "$path" || -L "$path" ]] && plan delete "$path"
done
for zwc in "$DOTFILES"/*.zwc "$DOTFILES"/toolbox/*.zwc; do
  [[ -e "$zwc" ]] && plan delete "$zwc"
done

# --- Show it --------------------------------------------------------------------
describe() {
  local kind="${1%%|*}" rest="${1#*|}"
  local path="${rest%%|*}" extra="${rest#*|}"
  case "$kind" in
    unlink)    echo "remove  $(short "$path") (link into the repo)" ;;
    restore)   echo "restore $(short "$path") -> $(short "$extra")" ;;
    gitconfig) echo "write   $(short "$path") (only includes ~/.gitconfig.local, so git keeps your name and email)" ;;
    delete)    echo "delete  $(short "$path")" ;;
    keep)      echo "keep    $(short "$path") ($extra)" ;;
  esac
}

# Files that are kept aren't work to do
work=0
for a in ${actions[@]+"${actions[@]}"}; do [[ "$a" == keep\|* ]] || work=$((work + 1)); done
if [[ $work -eq 0 ]]; then
  echo "Nothing to uninstall: no links into $(short "$DOTFILES") and no caches."
  exit 0
fi
for a in "${actions[@]}"; do describe "$a"; done
echo
echo "Kept: your shell history, ~/.gitconfig.local, ~/.zshrc.local, ~/.zprofile.local,"
echo "      your cheat sheets in $(short "$DATA/emily"), and the repo itself."

[[ "$mode" == list ]] && exit 0
if [[ "$mode" == ask ]]; then
  echo
  read -r -p "Uninstall? [y/N] " reply || reply=""
  [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]] || { echo "Nothing changed."; exit 0; }
fi

# --- Do it ----------------------------------------------------------------------
for a in "${actions[@]}"; do
  kind="${a%%|*}" rest="${a#*|}"
  path="${rest%%|*}" extra="${rest#*|}"
  case "$kind" in
    unlink)  rm -f -- "$path" ;;
    restore) mv -- "$path" "$extra" ;;
    gitconfig)
      printf '# Your git settings (left by the dotfiles uninstaller)\n[include]\n\tpath = ~/.gitconfig.local\n' > "$path" ;;
    delete)
      # Only paths built above, all inside $HOME or the repo
      case "$path" in "$HOME"/?*|"$DOTFILES"/?*) rm -rf -- "$path" ;; esac ;;
  esac
done
# Folders left empty
rmdir "$HOME/.zsh" "$STATE/zsh" "$HOME/.vim" 2>/dev/null || true

echo "Done."
echo
echo "Open a new terminal tab to start a shell without these dotfiles."
echo "Still as they were:"
echo "  - macOS preferences set by macos.sh (change them in System Settings)"
echo "  - the themes' Terminal profiles (Terminal > Settings > Profiles; pick another as default)"
echo "To remove the repo too: rm -rf $(short "$DOTFILES")"
