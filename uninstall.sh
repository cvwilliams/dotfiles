#!/usr/bin/env bash
# Undo install.sh: remove the links into this repo, put back the files they
# replaced, and delete the caches and saved state these dotfiles made.
#
#   ./uninstall.sh        show what will happen, then ask
#   ./uninstall.sh -y     don't ask
#   ./uninstall.sh -n     only show what would happen
#
# What's yours is kept: shell history, ~/.gitconfig.local, ~/.zshrc.local,
# ~/.zprofile.local, and your own emily cheat sheets. What install.sh copied
# into the .local files from your old ~/.gitconfig, ~/.zshrc and ~/.zprofile
# comes out again when those are put back, so nothing is set twice.
# macOS preferences from macos.sh and Terminal profiles stay as they are
# (they're settings, not files; see the notes at the end). The repo itself
# isn't deleted.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mode=ask
case "${1:-}" in
  -y|--yes) mode=yes ;;
  -n|--dry-run) mode=list ;;
  "") ;;
  -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
work=0       # how many of them change something (files that are kept don't)
plan() { actions+=("$1|$2|${3:-}"); [[ "$1" == keep ]] || work=$((work + 1)); }
notes=()     # said before asking and again at the end

# install.sh copies what was in your own ~/.zshrc and ~/.zprofile into the
# .local file, between "# --- From your own ~/.zshrc, moved here by
# install.sh ..." and "# --- End of what was moved from ~/.zshrc ---". When
# that file is put back, the copy would run twice, so it comes out again: a
# block that is, word for word, the file being put back (with the line
# install.sh made a comment back as it was). A block you've changed stays.
#
# The .local file without those blocks -> stdout. Exit status 0 when one came out.
without_moved() {   # without_moved <.local file> <file being put back> <name, e.g. .zshrc>
  awk -v back="$2" -v name="$3" '
    BEGIN {
      while ((getline line < back) > 0) want = want (n++ ? "\n" : "") line
      start = "# --- From your own ~/" name ", moved here by install.sh"
      stop = "# --- End of what was moved from ~/" name " ---"
      undo = "# (install.sh: this file is now ~/" name ".local, so it can'\''t load itself) "
    }
    inblock {
      if ($0 == stop) {
        if (got == want) { removed++; held = ""; pending = "" }   # (and the blank line before it)
        else printf "%s%s%s\n", pending, held, $0
        inblock = 0; pending = ""; next
      }
      held = held $0 "\n"
      l = $0; if (index(l, undo) == 1) l = substr(l, length(undo) + 1)
      got = got (m++ ? "\n" : "") l
      next
    }
    index($0, start) == 1 { inblock = 1; held = $0 "\n"; got = ""; m = 0; next }
    { printf "%s", pending; pending = "" }
    /^$/ { pending = "\n"; next }
    { print }
    END {
      if (inblock) printf "%s%s", pending, held   # no end line: left as it was
      else printf "%s", pending
      exit removed ? 0 : 1
    }' "$1"
}

# install.sh copies the settings from your own ~/.gitconfig into
# ~/.gitconfig.local. When that file is put back, the copies come out of
# ~/.gitconfig.local again (only ones with the very same value), leaving
# the settings you added yourself. Changes the file given; prints how many
# came out.
without_git_copies() {   # without_git_copies <.gitconfig.local or a copy of it> <file being put back>
  local entry key value removed=0
  while IFS= read -r -d '' entry; do
    key="${entry%%$'\n'*}"
    if [[ "$entry" == *$'\n'* ]]; then value="${entry#*$'\n'}"; else value=true; fi
    if git config --file "$1" --fixed-value --get-all "$key" "$value" >/dev/null 2>&1; then
      git config --file "$1" --fixed-value --unset-all "$key" "$value"
      removed=$((removed + 1))
    fi
  done < <(git config --file "$2" --list -z)
  echo "$removed"
}

# Does a git config file have any settings left (not just empty [sections])?
has_git_settings() { [[ -n "$(git config --file "$1" --list 2>/dev/null)" ]]; }

# Does a shell file load the given .local file (on a line that isn't a comment)?
loads() {   # loads <file> <.local name>
  grep -v '^[[:space:]]*#' "$1" | grep -F -- "$2" | grep -Eq '(^|[^[:alnum:]_])(source|\.)[[:space:]]'
}

# Plan what to do with the .local file that goes with a file being put back
plan_local() {   # plan_local <name, e.g. .zshrc> <backup being put back>
  local name="$1" backup="$2" local_file="$HOME/$1.local" rest copy n
  [[ -f "$local_file" && -f "$backup" && ! -L "$backup" ]] || return 0
  case "$name" in
    .zshrc|.zprofile)
      if rest="$(without_moved "$local_file" "$backup" "$name")"; then
        if grep -Eqv '^[[:space:]]*$' <<<"$rest"; then
          plan unmove "$local_file" "$name"
        else
          plan delete "$local_file" "only had what install.sh moved there from ~/$name"
          return 0
        fi
      elif grep -Fq "# --- From your own ~/$name, moved here by install.sh" "$local_file"; then
        notes+=("The copy of your old ~/$name in ~/$name.local has changed since install.sh put it there, so it stays; once ~/$name is back, check nothing is set twice")
      fi
      # (if, not &&: a false last test would stop the script, which runs with set -e)
      if grep -Eqv '^[[:space:]]*(#.*)?$' <<<"${rest:-$(cat "$local_file")}" && ! loads "$backup" "$name.local"; then
        notes+=("Your own settings in ~/$name.local aren't loaded by the old ~/$name; to keep them, add to ~/$name: source ~/$name.local")
      fi
      ;;
    .gitconfig)
      copy="$(mktemp "${TMPDIR:-/tmp}/gitconfig-local.XXXXXX")"
      cp "$local_file" "$copy"
      n="$(without_git_copies "$copy" "$backup")"
      if (( n > 0 )) && ! has_git_settings "$copy"; then
        plan delete "$local_file" "only had settings install.sh copied from ~/.gitconfig"
      else
        if (( n > 0 )); then plan ungit "$local_file" "$n"; fi
        # The old ~/.gitconfig doesn't read ~/.gitconfig.local: add an include
        # so the settings you added since keep working
        if has_git_settings "$copy" &&
           ! git config --file "$backup" --get-all include.path 2>/dev/null | grep -q 'gitconfig\.local$'; then
          plan gitinclude "$HOME/.gitconfig"
        fi
      fi
      rm -f "$copy" ;;
  esac
}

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
      plan_local "$dest" "$backup"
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
    unmove)    echo "tidy    $(short "$path") (take out the copy of your old ~/$extra that install.sh put there, as ~/$extra is back)" ;;
    ungit)     echo "tidy    $(short "$path") (take out the $extra settings install.sh copied from your old ~/.gitconfig, as it's back)" ;;
    gitinclude) echo "add     an include of ~/.gitconfig.local to the old ~/.gitconfig (so the settings you added since keep working)" ;;
    delete)    echo "delete  $(short "$path")${extra:+ ($extra)}" ;;
    keep)      echo "keep    $(short "$path") ($extra)" ;;
  esac
}

if [[ $work -eq 0 ]]; then
  echo "Nothing to uninstall: no links into $(short "$DOTFILES") and no caches."
  exit 0
fi
for a in "${actions[@]}"; do describe "$a"; done
for n in ${notes[@]+"${notes[@]}"}; do echo "note    $n"; done
echo
echo "Kept: your shell history, your own settings in ~/.gitconfig.local, ~/.zshrc.local"
echo "      and ~/.zprofile.local, your cheat sheets in $(short "$DATA/emily"), and the repo itself."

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
    unmove)
      without_moved "$path" "$HOME/$extra" "$extra" > "$path.uninstall-$$" || true
      chmod 600 "$path.uninstall-$$"
      mv -f -- "$path.uninstall-$$" "$path" ;;
    ungit) without_git_copies "$path" "$HOME/.gitconfig" >/dev/null ;;
    gitinclude)
      printf '\n# Your settings added since installing the dotfiles (left by the dotfiles uninstaller)\n[include]\n\tpath = ~/.gitconfig.local\n' >> "$path" ;;
    delete)
      # Only paths built above, all inside $HOME or the repo
      case "$path" in "$HOME"/?*|"$DOTFILES"/?*) rm -rf -- "$path" ;; esac ;;
  esac
done
# Folders left empty
rmdir "$HOME/.zsh" "$STATE/zsh" "$HOME/.vim" 2>/dev/null || true

echo "Done."
for n in ${notes[@]+"${notes[@]}"}; do echo "note    $n"; done
echo
echo "Open a new terminal tab to start a shell without these dotfiles."
echo "Still as they were:"
echo "  - macOS preferences set by macos.sh (change them in System Settings)"
echo "  - the themes' Terminal profiles (Terminal > Settings > Profiles; pick another as default)"
echo "To remove the repo too: rm -rf $(short "$DOTFILES")"
