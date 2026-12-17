#!/usr/bin/env bash
# tests/uninstall.sh -- checks uninstall.sh
#
#   tests/uninstall.sh <throwaway folder>
#
# Works on a copy of the repo inside the throwaway folder (uninstall.sh
# deletes the compiled .zwc files next to it), with HOME set to new folders
# inside it, so neither this repo nor your home folder is touched.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="${1:?usage: tests/uninstall.sh <throwaway folder>}"
COPY="$T/dotfiles"
mkdir -p "$COPY"
rsync -a --exclude .git --exclude "*.zwc" "$REPO/" "$COPY/"
failures=0
fail() { echo "uninstall ($1): $2"; failures=$((failures + 1)); }
has() { [[ "$3" == *"$2"* ]] || fail "$1" "expected to see '$2' in: $3"; }

# --- A Mac that had its own dotfiles before installing ---------------------------
U="$T/mac1"
mkdir -p "$U"
printf '# my own zshrc\n' > "$U/.zshrc"
printf '[user]\n\tname = Test Person\n\temail = test@example.com\n' > "$U/.gitconfig"
HOME="$U" "$COPY/install.sh" >/dev/null

# Caches and state as using the dotfiles makes them, and files that are yours
mkdir -p "$U/.cache/dotfiles/terminal" "$U/.config/dotfiles" "$U/.zsh/cache" "$U/.local/state/zsh" \
  "$U/.local/state/toolbox" "$U/.vim/undo" "$U/.local/share/emily"
for f in .cache/dotfiles/appearance .cache/dotfiles/update-check .config/dotfiles/theme .zcompdump \
  .zcompdump.zwc .zsh/cache/x .local/state/zsh/z .local/state/toolbox/speedtest.log .vim/undo/%file \
  .local/share/emily/mine.cheat .zsh_history .zshrc.local; do
  echo x > "$U/$f"
done
echo x > "$COPY/functions.zsh.zwc"
echo x > "$COPY/toolbox/mac.zsh.zwc"

snapshot() { (cd "$U" && find . | sort; ls "$COPY"); }
before="$(snapshot)"

out="$(HOME="$U" "$COPY/uninstall.sh" -n)"
has "-n shows the links" "remove  ~/.zshrc (link into the repo)" "$out"
has "-n shows the restore" "restore ~/.zshrc.backup-" "$out"
has "-n shows the caches" "delete  ~/.cache/dotfiles" "$out"
[[ "$(snapshot)" == "$before" ]] || fail "-n" "changed files"

out="$(printf 'n\n' | HOME="$U" "$COPY/uninstall.sh")"
has "answering no" "Nothing changed." "$out"
[[ "$(snapshot)" == "$before" ]] || fail "answering no" "changed files"

# Presentation mode on: nothing happens until it's off
echo "saved settings" > "$U/.local/state/toolbox/present"
HOME="$U" "$COPY/uninstall.sh" -y >/dev/null 2>&1 && fail "presentation mode on" "should refuse"
[[ -L "$U/.zshrc" ]] || fail "presentation mode on" "removed links anyway"
rm "$U/.local/state/toolbox/present"

out="$(printf 'y\n' | HOME="$U" "$COPY/uninstall.sh")"
has "answering yes" "Done." "$out"
[[ -f "$U/.zshrc" && ! -L "$U/.zshrc" && "$(cat "$U/.zshrc")" == "# my own zshrc" ]] || fail "zshrc" "the original wasn't put back"
[[ -f "$U/.gitconfig" && ! -L "$U/.gitconfig" ]] || fail "gitconfig" "the original wasn't put back"
[[ "$(HOME="$U" git config user.name)" == "Test Person" ]] || fail "gitconfig" "git lost the name"
for f in .vimrc .zprofile .gitignore_global .hushlogin; do
  [[ -e "$U/$f" || -L "$U/$f" ]] && fail "links" "$f is still there"
done
leftover=("$U"/.*.backup-*)
[[ -e "${leftover[0]}" ]] && fail "backups" "still there: ${leftover[*]}"
for f in .cache/dotfiles .config/dotfiles .zcompdump .zcompdump.zwc .zsh .local/state/zsh .local/state/toolbox .vim; do
  [[ -e "$U/$f" ]] && fail "caches" "$f is still there"
done
[[ -e "$COPY/functions.zsh.zwc" || -e "$COPY/toolbox/mac.zsh.zwc" ]] && fail "caches" "compiled .zwc files are still in the repo"
for f in .zsh_history .zshrc.local .local/share/emily/mine.cheat; do
  [[ -e "$U/$f" ]] || fail "keeps yours" "$f was deleted"
done
# ~/.gitconfig.local only held the name and email install.sh copied from the
# old ~/.gitconfig, which is back, so it's gone and git still has them
[[ -e "$U/.gitconfig.local" ]] && fail "copies" "~/.gitconfig.local only held copies, but is still there"
[[ "$(HOME="$U" git config user.name)" == "Test Person" ]] || fail "old gitconfig" "git lost the name"
[[ -x "$COPY/install.sh" ]] || fail "keeps the repo" "the repo was touched"
# A new shell starts without the dotfiles
out="$(HOME="$U" ZDOTDIR="$U" zsh -l -i -c 'whence -w ll theme; print status=$?' </dev/null 2>&1)"
has "a new shell" "ll: none" "$out"
out="$(HOME="$U" "$COPY/uninstall.sh" -y)"
has "running it again" "Nothing to uninstall" "$out"

# --- A new Mac: nothing before, so nothing to put back ------------------------------
U="$T/mac2"
mkdir -p "$U"
HOME="$U" "$COPY/install.sh" >/dev/null
git config --file "$U/.gitconfig.local" user.name "New Person"
git config --file "$U/.gitconfig.local" user.email "new@example.com"
echo "# mine now" > "$U/.vimrc.tmp" && rm "$U/.vimrc" && mv "$U/.vimrc.tmp" "$U/.vimrc"   # replaced by the user
out="$(HOME="$U" "$COPY/uninstall.sh" -y)"
has "a file that isn't a link" "keep    ~/.vimrc (not a link into this repo)" "$out"
[[ "$(cat "$U/.vimrc")" == "# mine now" ]] || fail "a file that isn't a link" "was changed"
[[ -e "$U/.zshrc" || -L "$U/.zshrc" ]] && fail "nothing to put back" ".zshrc is still there"
[[ "$(HOME="$U" git config user.name)" == "New Person" ]] || fail "no gitconfig backup" "git lost the name from ~/.gitconfig.local"
# Installing again afterwards works
HOME="$U" "$COPY/install.sh" >/dev/null
[[ -L "$U/.zshrc" ]] || fail "installing again" ".zshrc isn't linked"

exit $((failures > 0))
