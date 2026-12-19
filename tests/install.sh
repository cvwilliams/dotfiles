#!/usr/bin/env bash
# tests/install.sh -- checks that install.sh keeps the setup already on a Mac
#
#   tests/install.sh <throwaway folder>
#
# Installs a copy of the repo (uninstall.sh, run here too, deletes the
# compiled .zwc files next to it) into new home folders inside the throwaway
# folder that already have their own ~/.gitconfig, ~/.zshrc and ~/.zprofile,
# as on a work Mac. Neither this repo nor your home folder is touched.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="${1:?usage: tests/install.sh <throwaway folder>}"
COPY="$T/dotfiles"
mkdir -p "$COPY"
rsync -a --exclude .git --exclude "*.zwc" "$REPO/" "$COPY/"
failures=0
fail() { echo "install ($1): $2"; failures=$((failures + 1)); }
expect() { [[ "$3" == "$2" ]] || fail "$1" "expected '$2', got '$3'"; }
has() { [[ "$3" == *"$2"* ]] || fail "$1" "expected to see '$2' in: $3"; }

H="$T/work-mac"
mkdir -p "$H/work/repo"
cat > "$H/.gitconfig" <<'EOF'
[user]
	name = Work Person
	email = work@corp.example
	signingkey = ABC123
[core]
	editor = nano
	autocrlf = input
[pull]
	ff = only
[alias]
	co = checkout
[url "git@github.com:"]
	insteadOf = https://github.com/
	insteadOf = gh:
[includeIf "gitdir:~/work/"]
	path = ~/.gitconfig-work
[include]
	path = ~/.gitconfig.local
[commit]
	gpgsign
EOF
printf '[user]\n\temail = work-include@corp.example\n' > "$H/.gitconfig-work"
cat > "$H/.zshrc" <<'EOF'
# my shell
LOADS=$((LOADS + 1))   # how many times this runs: should always be once
export CARRIED_FROM_ZSHRC=yes
alias carried-alias='print carried'
[ -f ~/.zshrc.local ] && source ~/.zshrc.local
EOF
printf 'export CARRIED_FROM_ZPROFILE=yes\n' > "$H/.zprofile"

out="$(HOME="$H" "$COPY/install.sh" 2>&1)"
has "says what moved" "moved   9 git settings from ~/.gitconfig -> ~/.gitconfig.local" "$out"
has "lists the settings the repo sets differently" "so yours aren't used: core.editor (nano)" "$out"
[[ "$out" == *"pull.ff"* ]] && fail "same value" "pull.ff matches the repo, so it shouldn't be listed: $out"
has "moves ~/.zshrc" "moved   ~/.zshrc -> ~/.zshrc.local" "$out"
has "moves ~/.zprofile" "moved   ~/.zprofile -> ~/.zprofile.local" "$out"

# --- git: everything that was set is still set ----------------------------------------
g() { HOME="$H" git config --global --includes "$@"; }
expect "name" "Work Person" "$(g user.name)"
expect "signing key" "ABC123" "$(g user.signingkey)"
expect "a setting of yours" "input" "$(g core.autocrlf)"
expect "an alias of yours" "checkout" "$(g alias.co)"
expect "both values of a repeated setting" $'https://github.com/\ngh:' "$(g --get-all url.git@github.com:.insteadof)"
expect "a bare true" "true" "$(g --bool commit.gpgsign)"
expect "the repo's own setting wins" "vim" "$(g core.editor)"
expect "the repo's settings still load" "main" "$(g init.defaultBranch)"
expect "an includeIf still works" "work-include@corp.example" "$(cd "$H/work/repo" && git init -q && HOME="$H" git config user.email)"
[[ "$(git config --file "$H/.gitconfig.local" --get-all include.path 2>/dev/null)" == *gitconfig.local* ]] \
  && fail "self include" "the .gitconfig.local includes itself"

# --- shell: the old files' lines load, and a .local file doesn't load itself ------------
# shellcheck disable=SC2016  # the $ is for the zsh inside, not this script
expect "the old .zshrc's lines load" "yes carried" \
  "$(HOME="$H" ZDOTDIR="$H" zsh -i -c 'print -r -- $CARRIED_FROM_ZSHRC $(carried-alias)' 2>/dev/null)"
# shellcheck disable=SC2016
expect "the old .zprofile's lines load" "yes" \
  "$(HOME="$H" ZDOTDIR="$H" zsh -l -c 'print -r -- $CARRIED_FROM_ZPROFILE' 2>/dev/null)"
has "the line loading ~/.zshrc.local is a comment" "# (install.sh: this file is now ~/.zshrc.local" "$(cat "$H/.zshrc.local")"
expect ".zshrc.local is private" "-rw-------" "$(stat -f %Sp "$H/.zshrc.local")"
backups=("$H"/.zshrc.backup-*)
[[ -e "${backups[0]}" ]] || fail "backup" "the old .zshrc wasn't kept"

# --- Running again changes nothing ---------------------------------------------------
out="$(HOME="$H" "$COPY/install.sh" 2>&1)"
[[ "$out" == *moved* ]] && fail "re-run" "moved something again: $out"
# shellcheck disable=SC2016
expect "the old .zshrc's lines run once" 1 "$(HOME="$H" ZDOTDIR="$H" zsh -i -c 'print -r -- $LOADS' 2>/dev/null)"

# --- Uninstalling takes the copies out again, and keeps what you added -----------------
printf 'export MINE=1\n' >> "$H/.zshrc.local"
git config --file "$H/.gitconfig.local" user.signingkey NEWKEY
out="$(HOME="$H" "$COPY/uninstall.sh" -n 2>&1)"
has "-n shows the .local tidy" "tidy    ~/.zshrc.local (take out the copy of your old ~/.zshrc" "$out"
# (8: the signing key is yours now, so it stays)
has "-n shows the git tidy" "tidy    ~/.gitconfig.local (take out the 8 settings install.sh copied" "$out"
[[ "$out" == *"add     an include"* ]] && fail "include" "the old ~/.gitconfig includes ~/.gitconfig.local already: $out"
has "-n deletes a .local file holding only the copy" "delete  ~/.zprofile.local (only had what install.sh moved there" "$out"
HOME="$H" "$COPY/uninstall.sh" --yes >/dev/null 2>&1
expect ".zshrc.local keeps only your own lines" "export MINE=1" "$(cat "$H/.zshrc.local")"
[[ -e "$H/.zprofile.local" ]] && fail "uninstall" ".zprofile.local should be gone: $(cat "$H/.zprofile.local")"
# shellcheck disable=SC2016
expect "the old ~/.zshrc runs once, and loads your additions" "1 1" \
  "$(HOME="$H" ZDOTDIR="$H" zsh -i -c 'print -r -- $LOADS $MINE' 2>/dev/null)"
expect ".gitconfig.local keeps only your own settings" "user.signingkey=NEWKEY" "$(git config --file "$H/.gitconfig.local" --list)"
g() { HOME="$H" git config --global --includes "$@"; }
expect "the old ~/.gitconfig is back" "Work Person" "$(g user.name)"
expect "settings aren't doubled" $'https://github.com/\ngh:' "$(g --get-all url.git@github.com:.insteadof)"
expect "your settings added since still work" "NEWKEY" "$(g user.signingkey)"

# --- Installing again after that adds nothing twice --------------------------------------
HOME="$H" "$COPY/install.sh" >/dev/null 2>&1
# shellcheck disable=SC2016
expect "reinstall: ~/.zshrc's lines run once" "1 1" \
  "$(HOME="$H" ZDOTDIR="$H" zsh -i -c 'print -r -- $LOADS $MINE' 2>/dev/null)"
expect "reinstall: settings aren't doubled" $'https://github.com/\ngh:' "$(g --get-all url.git@github.com:.insteadof)"
expect "reinstall: your settings still win" "NEWKEY" "$(g user.signingkey)"

# --- An existing ~/.zshrc.local: the old ~/.zshrc goes at its end ------------------------
H2="$T/two-files"
mkdir -p "$H2"
printf 'alias from-old=true\n' > "$H2/.zshrc"
printf 'export ALREADY=1\n' > "$H2/.zshrc.local"
HOME="$H2" "$COPY/install.sh" >/dev/null 2>&1
expect "appended after what was there" $'export ALREADY=1\n\n'"# --- From your own ~/.zshrc, moved here by install.sh on $(date +%Y-%m-%d) ---"$'\nalias from-old=true\n# --- End of what was moved from ~/.zshrc ---' \
  "$(cat "$H2/.zshrc.local")"
# Uninstalling: the copy comes out, and as the old ~/.zshrc doesn't load
# ~/.zshrc.local, it says how to keep the lines that were there before
out="$(HOME="$H2" "$COPY/uninstall.sh" --yes 2>&1)"
expect "uninstall leaves what was there" "export ALREADY=1" "$(cat "$H2/.zshrc.local")"
has "says the old ~/.zshrc doesn't load it" "aren't loaded by the old ~/.zshrc; to keep them, add to ~/.zshrc: source ~/.zshrc.local" "$out"

# --- An old ~/.gitconfig that doesn't include ~/.gitconfig.local gets an include ----------
# (only when settings of yours are left in it)
H4="$T/no-include"
mkdir -p "$H4"
printf '[user]\n\tname = Plain Person\n' > "$H4/.gitconfig"
HOME="$H4" "$COPY/install.sh" >/dev/null 2>&1
git config --file "$H4/.gitconfig.local" user.email later@example.com
HOME="$H4" "$COPY/uninstall.sh" --yes >/dev/null 2>&1
expect "the old name is back" "Plain Person" "$(HOME="$H4" git config user.name)"
expect "a setting added since still works" "later@example.com" "$(HOME="$H4" git config user.email)"
expect "only your own setting is left" "user.email=later@example.com" "$(git config --file "$H4/.gitconfig.local" --list)"

# --- A copy you've changed since stays, with a note ---------------------------------------
H3="$T/edited"
mkdir -p "$H3"
printf 'alias ll="ls -l"\n' > "$H3/.zshrc"
HOME="$H3" "$COPY/install.sh" >/dev/null 2>&1
sed -i '' 's/ls -l/ls -la/' "$H3/.zshrc.local"
out="$(HOME="$H3" "$COPY/uninstall.sh" --yes 2>&1)"
has "an edited copy stays" 'alias ll="ls -la"' "$(cat "$H3/.zshrc.local")"
has "and gets a note" "has changed since install.sh put it there, so it stays" "$out"

(( failures == 0 ))
