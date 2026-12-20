#!/usr/bin/env bash
# Smoke tests: install the dotfiles into a throwaway home folder, then check
# that zsh and Vim start without errors. Your real home folder is not touched.
# Run locally with: tests/smoke.sh   (CI runs the same script on macOS)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "$TEST_HOME"' EXIT
export TERM="${TERM:-xterm-256color}"
# Don't let the test installs import Terminal profiles (that opens real
# Terminal windows) when the tests themselves are run from Terminal.app
unset TERM_PROGRAM

pass() { echo "ok    $*"; }
fail() { echo "FAIL  $*" >&2; exit 1; }

# --- Syntax -------------------------------------------------------------------
zsh -n "$REPO/zshrc" || fail "zshrc has a syntax error"
zsh -n "$REPO/zprofile" || fail "zprofile has a syntax error"
zsh -n "$REPO/aliases.zsh" || fail "aliases.zsh has a syntax error"
for f in git-rb git-resolve git-hunks git-sw git-stashes lib/screen.zsh lib/conflicts.zsh; do
  zsh -n "$REPO/bin/$f" || fail "bin/$f has a syntax error"
done
bash -n "$REPO/bin/git-cleanup" || fail "bin/git-cleanup has a syntax error"
bash -n "$REPO/bin/git-recent" || fail "bin/git-recent has a syntax error"
zsh -n "$REPO/functions.zsh" || fail "functions.zsh has a syntax error"
for f in "$REPO"/toolbox/*.zsh; do
  zsh -n "$f" || fail "toolbox/$(basename "$f") has a syntax error"
done
bash -n "$REPO/install.sh" || fail "install.sh has a syntax error"
bash -n "$REPO/macos.sh" || fail "macos.sh has a syntax error"
bash -n "$REPO/bootstrap.sh" || fail "bootstrap.sh has a syntax error"
bash -n "$REPO/uninstall.sh" || fail "uninstall.sh has a syntax error"
bash -n "$REPO/terminal/install-profiles.sh" || fail "terminal/install-profiles.sh has a syntax error"
# Every theme builds a light and a dark Terminal profile
profiles="$TEST_HOME/profiles" && mkdir -p "$profiles"
for theme in "$REPO"/themes/*.theme; do
  osascript -l JavaScript "$REPO/terminal/generate-profiles.js" "$theme" "$profiles" >/dev/null \
    || fail "terminal/generate-profiles.js couldn't build profiles from $(basename "$theme")"
done
themes=("$REPO"/themes/*.theme) built=("$profiles"/*.terminal)
[[ ${#built[@]} -eq $(( 2 * ${#themes[@]} )) ]] || fail "expected 2 profiles per theme, got ${#built[@]} for ${#themes[@]} themes"
for profile in "${built[@]}"; do
  plutil -lint -s "$profile" || fail "$(basename "$profile") is not a valid profile"
  for key in name BackgroundColor TextColor Font ANSIRedColor ANSIBrightWhiteColor; do
    plutil -extract "$key" raw -o /dev/null "$profile" 2>/dev/null \
      || plutil -extract "$key" xml1 -o /dev/null "$profile" \
      || fail "$(basename "$profile") is missing $key"
  done
done
pass "syntax"

# --- install.sh ---------------------------------------------------------------
# Start with an existing ~/.gitconfig, as on a Mac that already uses git
printf '[user]\n\tname = Test Person\n\temail = test@example.com\n' > "$TEST_HOME/.gitconfig"

HOME="$TEST_HOME" "$REPO/install.sh" >/dev/null
for f in .gitconfig .gitignore_global .hushlogin .vimrc .zprofile .zshrc; do
  [[ -L "$TEST_HOME/$f" ]] || fail "install.sh did not link ~/$f"
done
if HOME="$TEST_HOME" "$REPO/install.sh" | grep -qE '^(backup|moved)'; then
  fail "re-running install.sh changed files it had already set up"
fi
pass "install.sh links files and is safe to re-run"

# --- git ----------------------------------------------------------------------
[[ "$(HOME="$TEST_HOME" git config user.name)" == "Test Person" ]] \
  || fail "git name wasn't carried over to ~/.gitconfig.local"
[[ "$(HOME="$TEST_HOME" git config init.defaultBranch)" == "main" ]] \
  || fail "gitconfig settings aren't active"
HOME="$TEST_HOME" git config alias.st >/dev/null || fail "git aliases missing"
pass "git keeps your identity and loads gitconfig"

# A Mac with its own git and shell settings keeps them all (tests/install.sh)
out="$(bash "$REPO/tests/install.sh" "$TEST_HOME/install" 2>&1)" \
  || fail "install.sh keeping what's there:
$out"
pass "install.sh keeps the git and shell settings already there"

# git cleanup (normal and squash merges) and git recent (tests/git-aliases.sh)
out="$(HOME="$TEST_HOME" bash "$REPO/tests/git-aliases.sh" 2>&1)" \
  || fail "git cleanup / git recent:
$out"
pass "git cleanup and git recent"

# --- zsh ----------------------------------------------------------------------
# A login + interactive shell must print nothing and start with exit status 0
# (a non-zero status turns the first prompt red).
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c 'print -r -- "status=$?"' </dev/null 2>&1)"
[[ "$out" == "status=0" ]] || fail "zsh startup printed or failed:
$out"
pass "zsh starts cleanly"

# New shells compile the zsh files (.zwc) in the background for the next one.
# The compiled files are caches, so removing them here is harmless.
rm -f "$REPO"/*.zwc "$REPO"/toolbox/*.zwc
HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c exit </dev/null >/dev/null 2>&1
for _ in {1..50}; do [[ -s "$REPO/functions.zsh.zwc" && -s "$REPO/toolbox/mac.zsh.zwc" ]] && break; sleep 0.1; done
for f in functions aliases toolbox/toolbox toolbox/mac; do
  [[ "$REPO/$f.zsh.zwc" -nt "$REPO/$f.zsh" ]] || fail "a new shell didn't compile $f.zsh"
done
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c 'print -r -- "status=$?"' </dev/null 2>&1)"
[[ "$out" == "status=0" ]] || fail "zsh startup with the compiled files printed or failed:
$out"
pass "zsh files are compiled for faster startup"

# aliases.zsh and functions.zsh are found through the ~/.zshrc symlink
# (Global aliases like G expand anywhere on a command line, so check them via
# the $galiases table rather than by name.)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c 'whence -w mkcd bak reload; print "global G: ${+galiases[G]}"' </dev/null 2>&1)"
[[ "$out" == *"mkcd: function"* && "$out" == *"bak: function"* && "$out" == *"reload: alias"* && "$out" == *"global G: 1"* ]] \
  || fail "functions or aliases didn't load:
$out"
pass "functions and aliases load"

# The as-you-type highlighter colors command lines correctly (tests/highlight.zsh)
out="$(cd "$REPO" && HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/highlight.zsh'" </dev/null 2>&1)" \
  || fail "command-line highlighter:
$out"
pass "command-line highlighter"

# The git part of the prompt: branch, */+ markers, ahead/behind, merges (tests/prompt.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/prompt.zsh'" </dev/null 2>&1)" \
  || fail "git prompt:
$out"
pass "git prompt"

# The bat-style cat: layout, colors, options, git markers, passthrough (tests/cat.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/cat.zsh'" </dev/null 2>&1)" \
  || fail "bat-style cat:
$out"
pass "bat-style cat"

# The eza-style ll/la and tree-style lt (tests/ls.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/ls.zsh'" </dev/null 2>&1)" \
  || fail "ll / la / lt:
$out"
pass "ll, la and lt"

# z: recording, frecency ranking, matching, aging, import (tests/z.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/z.zsh'" </dev/null 2>&1)" \
  || fail "z:
$out"
pass "z folder jumping"

# pick and emily, driven by typing keys into a real terminal (tests/emily.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/emily.zsh'" </dev/null 2>&1)" \
  || fail "pick / emily:
$out"
pass "pick and emily"

# Line-editor keys (Ctrl-R, Ctrl-T, Alt-C, Alt-G ...), typed into a real
# interactive zsh (tests/keys.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/keys.zsh'" </dev/null 2>&1)" \
  || fail "keys:
$out"
pass "line-editor keys"

# git rb: the plan screen, typed into a real terminal (tests/rb.zsh)
out="$(HOME="$TEST_HOME" zsh -f "$REPO/tests/rb.zsh" "$TEST_HOME/rb" 2>&1)" || fail "git rb:
$out"
pass "git rb"

# git resolve, git hunks, git sw and git stashes, typed into a real terminal (tests/git-screens.zsh)
out="$(HOME="$TEST_HOME" zsh -f "$REPO/tests/git-screens.zsh" "$TEST_HOME/screens" 2>&1)" || fail "git screens:
$out"
pass "git resolve, hunks, sw and stashes"

# Option as Meta: the waiting list and job, with a pretend Terminal (tests/option-as-meta.sh)
out="$(bash "$REPO/tests/option-as-meta.sh" 2>&1)" || fail "option-as-meta.sh:
$out"
pass "Option as Meta setup"

# The toolbox: all 46 tools, on generated sample files (tests/toolbox.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/toolbox.zsh'" </dev/null 2>&1)" \
  || fail "toolbox:
$out"
pass "toolbox"

# Themes: every theme complete, switching, Vim/pick/cat following, the picker (tests/theme.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/theme.zsh'" </dev/null 2>&1)" \
  || fail "theme:
$out"
pass "themes"

# dotfiles doctor and dotfiles update, against a stand-in for GitHub (tests/dotfiles.zsh)
out="$(HOME="$TEST_HOME" ZDOTDIR="$TEST_HOME" zsh -l -i -c "source '$REPO/tests/dotfiles.zsh'" </dev/null 2>&1)" \
  || fail "dotfiles doctor / update:
$out"
pass "dotfiles doctor and update"

# --- uninstall.sh -------------------------------------------------------------
# On a copy of the repo, in new home folders (tests/uninstall.sh)
out="$(bash "$REPO/tests/uninstall.sh" "$TEST_HOME/uninstall" 2>&1)" \
  || fail "uninstall.sh:
$out"
pass "uninstall.sh puts things back and deletes the caches"

# --- Vim ----------------------------------------------------------------------
# Vim needs a terminal to load plugins normally, so run it under script(1)
# and record any error messages to a file.
cat > "$TEST_HOME/check.vim" <<EOF
redir! > $TEST_HOME/vim.out
silent messages
echo 'errmsg=' . v:errmsg
redir END
qa!
EOF
HOME="$TEST_HOME" script -q /dev/null vim -X -S "$TEST_HOME/check.vim" </dev/null >/dev/null 2>&1 || true
[[ -f "$TEST_HOME/vim.out" ]] || fail "Vim did not run the check script"
if grep -qE '^E[0-9]+:' "$TEST_HOME/vim.out" || ! grep -q '^errmsg=$' "$TEST_HOME/vim.out"; then
  fail "Vim reported errors:
$(cat "$TEST_HOME/vim.out")"
fi
pass "vim starts cleanly"

# --- macos.sh -----------------------------------------------------------------
"$REPO/macos.sh" </dev/null | grep -q 'Nothing changed' || fail "macos.sh changed things without confirmation"
pass "macos.sh asks before changing anything"

# --- bootstrap.sh -------------------------------------------------------------
# Clone this repo (its committed state) into a second throwaway home, as on a
# new Mac, then run it again to check that updating an existing clone works.
BOOT_HOME="$TEST_HOME/boot"
mkdir -p "$BOOT_HOME"
for run in first second; do
  HOME="$BOOT_HOME" DOTFILES_REPO="$REPO" DOTFILES_SKIP_MACOS=1 \
    bash "$REPO/bootstrap.sh" </dev/null >"$TEST_HOME/boot-$run.log" 2>&1 \
    || fail "bootstrap.sh ($run run) failed:
$(cat "$TEST_HOME/boot-$run.log")"
done
[[ "$(readlink "$BOOT_HOME/.zshrc")" == "$BOOT_HOME/Projects/dotfiles/zshrc" ]] \
  || fail "bootstrap.sh didn't clone to ~/Projects/dotfiles and link from there"
pass "bootstrap.sh clones, links and can re-run"

echo "All smoke tests passed."
