#!/usr/bin/env bash
# Link the dotfiles in this repo into your home folder.
# Safe to re-run: files already linked are left alone, and anything else in
# the way is renamed to <name>.backup-<timestamp> rather than deleted. The
# settings in your own ~/.gitconfig, ~/.zshrc and ~/.zprofile are carried over
# to their .local files first, so they keep working.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"

# link <file in repo> <path relative to $HOME>
link() {
  local src="$DOTFILES/$1" dest="$HOME/$2"

  if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]]; then
    echo "ok      ~/$2"
    return
  fi

  if [[ -e "$dest" || -L "$dest" ]]; then
    mv "$dest" "$dest.backup-$STAMP"
    echo "backup  ~/$2 -> ~/$2.backup-$STAMP"
  fi

  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  echo "linked  ~/$2 -> $src"
}

# Your own git settings live in ~/.gitconfig.local, which the repo's gitconfig
# includes last. When a ~/.gitconfig of your own is about to be replaced by
# the link, every setting in it is carried over there first (name, email,
# signing key, credential helpers, aliases, work includes...), except:
#   - ones ~/.gitconfig.local has already, so nothing is added twice (when
#     reinstalling after the uninstaller, say)
#   - ones the repo's gitconfig sets: the repo's win, and any that differ
#     from yours are listed, so you can put them back in ~/.gitconfig.local
#   - an include of ~/.gitconfig.local itself (the uninstaller leaves one),
#     which would make it include itself
# Includes (include.path, includeIf) always carry over: there can be several.
# The old file is still kept, as ~/.gitconfig.backup-<time>.
carry_over_git_settings() {
  local old="$HOME/.gitconfig" local_cfg="$HOME/.gitconfig.local"
  local had="" repo_keys entry key value moved=0 differ=""

  if [[ -f "$old" && ! -L "$old" ]]; then
    had="$(git config --file "$local_cfg" --name-only --list 2>/dev/null || true)"
    repo_keys="$(git config --file "$DOTFILES/gitconfig" --name-only --list)"
    # -z: each setting is "key<newline>value", or just "key" for a bare true
    while IFS= read -r -d '' entry; do
      key="${entry%%$'\n'*}"
      if [[ "$entry" == *$'\n'* ]]; then value="${entry#*$'\n'}"; else value=true; fi
      case "$key" in
        include.path|includeif.*.path)
          [[ "$value" == *".gitconfig.local" ]] && continue
          # (the same include already there)
          git config --file "$local_cfg" --get-all "$key" 2>/dev/null | grep -Fxq -- "$value" && continue ;;
        *)
          grep -Fxq -- "$key" <<<"$had" && continue
          if grep -Fxq -- "$key" <<<"$repo_keys"; then
            if ! git config --file "$DOTFILES/gitconfig" --get-all "$key" | grep -Fxq -- "$value"; then
              differ="$differ${differ:+, }$key ($value)"
            fi
            continue
          fi ;;
      esac
      git config --file "$local_cfg" --add "$key" "$value"
      moved=$((moved + 1))
    done < <(git config --file "$old" --list -z)
  fi

  if (( moved )); then
    echo "moved   $moved git setting$( (( moved == 1 )) || echo s) from ~/.gitconfig -> ~/.gitconfig.local"
  fi
  if [[ -n "$differ" ]]; then
    echo "note    the repo's gitconfig sets these too, so yours aren't used: $differ"
    echo "          to keep any, add it to ~/.gitconfig.local, e.g.: git config --file ~/.gitconfig.local <key> <value>"
  fi
  if ! git config --file "$local_cfg" --get user.email >/dev/null 2>&1; then
    echo "note    set your git identity in ~/.gitconfig.local:"
    echo "          git config --file ~/.gitconfig.local user.name \"Your Name\""
    echo "          git config --file ~/.gitconfig.local user.email \"you@example.com\""
  fi
}

# A ~/.zshrc or ~/.zprofile of your own is about to be replaced by the link:
# what's in it goes to ~/.zshrc.local or ~/.zprofile.local, which the repo's
# files load last, so your aliases, PATH, tool setup and secrets keep working.
# It's added to the end of a .local file that exists already, unless every
# line of it is there already (reinstalling after the uninstaller, say). A
# line that loads the .local file itself would now load it inside itself, so
# it's turned into a comment. The old file is still kept as a .backup.
carry_over_shell_file() {   # carry_over_shell_file <name, e.g. .zshrc>
  local old="$HOME/$1" local_file="$HOME/$1.local"
  [[ -f "$old" && ! -L "$old" ]] || return 0
  # Nothing but blank lines and comments: nothing to keep
  grep -Eqv '^[[:space:]]*(#.*)?$' "$old" || return 0
  if [[ -f "$local_file" ]] && ! shell_lines_missing "$old" "$local_file" | grep -q .; then
    echo "ok      ~/$1's settings are already in ~/$1.local"
    return 0
  fi
  # (a blank line after what's there already; checked first, as the block
  # below writes to the file)
  local gap=""
  if [[ -s "$local_file" ]]; then gap=$'\n'; fi
  {
    printf '%s' "$gap"
    echo "# --- From your own ~/$1, moved here by install.sh on $(date '+%Y-%m-%d') ---"
    awk -v self="$1.local" '
      $0 !~ /^[[:space:]]*#/ && index($0, self) && $0 ~ /(^|[^[:alnum:]_])(source|\.)[[:space:]]/ {
        print "# (install.sh: this file is now ~/" self ", so it can'\''t load itself) " $0; next
      }
      { print }' "$old"
    # (uninstall.sh takes the block back out when it puts ~/$1 back)
    echo "# --- End of what was moved from ~/$1 ---"
  } >> "$local_file"
  chmod 600 "$local_file"
  echo "moved   ~/$1 -> ~/$1.local (loaded after the repo's own settings; take out anything you don't want)"
}

# Lines of a shell file (not blank, not comments, not ones loading a .local
# file) that another file doesn't have, word for word
shell_lines_missing() {   # shell_lines_missing <file> <other file>
  grep -Ev '^[[:space:]]*(#.*)?$' "$1" | grep -Ev '(source|\.)[[:space:]].*\.local' |
    grep -Fxv -f "$2" || true
}

carry_over_git_settings
carry_over_shell_file .zshrc
carry_over_shell_file .zprofile
link gitconfig .gitconfig
link gitignore_global .gitignore_global
link hushlogin .hushlogin          # Empty file: hides "Last login" in new terminals
link vimrc .vimrc
link zprofile .zprofile
link zshrc .zshrc

# Terminal.app color profiles (only when run from Terminal itself, since
# importing opens Terminal windows)
if [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
  "$DOTFILES/terminal/install-profiles.sh"
else
  echo "skip    Terminal profiles (run terminal/install-profiles.sh from Terminal.app)"
fi

# Option as Meta in every installed theme profile, so the shell's Alt keys work
# (Alt-C, Alt-G, Alt-., Alt-B/F ...). Profiles imported now already have it;
# this catches ones imported before it was added. It only edits Terminal's
# settings, so it runs from any app. Terminal's settings belong to your real
# home, so it's skipped when HOME points somewhere else (as the tests do).
if [[ "$HOME" != "$(dscl . -read "/Users/$USER" NFSHomeDirectory 2>/dev/null | awk '{ print $2 }')" ]]; then
  echo "skip    Option as Meta key (HOME isn't your home folder)"
else
  meta_profiles=()
  for f in "$DOTFILES"/themes/*.theme; do
    name=$(awk '$1 == "name" { sub(/^name[ \t]+/, ""); print; exit }' "$f")
    [[ -n "$name" ]] && meta_profiles+=("$name Dark" "$name Light")
  done
  "$DOTFILES/terminal/option-as-meta.sh" "${meta_profiles[@]}" ||
    echo "skip    Option as Meta key (couldn't read Terminal's settings)"
fi

echo
echo "Done. Open a new terminal tab (or run: exec zsh) to load the new shell config."
echo "macOS preferences are separate: review macos.sh, then run it yourself."
