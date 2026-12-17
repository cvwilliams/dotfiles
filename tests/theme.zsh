# tests/theme.zsh -- checks the themes (themes/) and the theme command
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this), so the saved choice goes to
# that folder's ~/.config. Terminal.app is never touched: the switcher is
# checked against a stand-in for osascript. Exits non-zero on failure.

setopt extended_glob   # for ## and (#c6) below
typeset -i failures=0
fail() { print -r -- "theme ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
has() { [[ $3 == *"$2"* ]] || fail "$1" "expected to see ${(q+)2} in:"$'\n'"$3"; }

REPO=${${(%):-%x}:A:h:h}
T=~/theme-test
mkdir -p $T && cd $T || return 1
choice=~/.config/dotfiles/theme

# --- The theme files -----------------------------------------------------------------------
# Every theme has its names and every color the vimrc uses, in both palettes
keys=()
for k in ${=${"$(<$REPO/vimrc)"//[^a-z_.]/ }}; do [[ $k == p.[a-z_]## ]] && keys+=(${k#p.}); done
keys=(${(u)keys})
(( ${#keys} >= 20 )) || fail "vimrc colors" "found only: $keys"
themes=($REPO/themes/*.theme(N:t:r))
expect "11 themes" 11 ${#themes}
for t in $themes; do
  _theme_read $t
  for k in name dark_name light_name; do [[ -n $_theme[$k] ]] || fail "$t" "no $k line"; done
  for side in dark light; do
    for k in $keys; do
      [[ $_theme[$side.$k] == \#[0-9A-F](#c6) ]] || fail "$t" "$side $k is ${(q+)_theme[$side.$k]}, not #RRGGBB"
    done
  done
  expect "$t has only known colors" $(( 3 + 2 * ${#keys} )) ${#_theme}
done

# --- Choosing a theme ------------------------------------------------------------------------
expect "oceanic next before any choice" oceanic-next "$(_theme_current; print -r -- $REPLY)"
list=$(theme --list)
expect "theme --list (11 themes and random)" 12 "$(print -r -- $list | command grep -c .)"
has "theme --list marks the current theme" "* oceanic-next   Oceanic Next / Oceanic Next Light" "$list"
has "theme switches" "Theme: Gruvbox (Gruvbox Dark when dark, Gruvbox Light when light)" "$(theme gruvbox)"
expect "theme saves the choice" gruvbox "$(<$choice)"
has "the new choice is marked" "* gruvbox" "$(theme --list)"
theme "Tokyo Night" >/dev/null
expect "theme takes the display name" tokyo-night "$(<$choice)"
theme "rosé pine" >/dev/null
expect "theme takes accents and any case" rose-pine "$(<$choice)"
theme nonsense 2>/dev/null && fail "theme nonsense" "should fail"
expect "a bad name keeps the old choice" rose-pine "$(<$choice)"
for bad in "../../etc/passwd" "Gruvbox" ""; do
  print -r -- $bad > $choice
  expect "a saved choice of ${(q+)bad} falls back" oceanic-next "$(_theme_current; print -r -- $REPLY)"
done

# --- Everything follows it ------------------------------------------------------------------
theme catppuccin >/dev/null
_theme_mode; mode=$REPLY
_theme_read catppuccin
normal=$(vim -N -es -u $REPO/vimrc -c 'redir! > /dev/stdout | silent hi Normal | redir END' -c 'qa!' 2>/dev/null)
has "vim uses the theme" "guifg=$_theme[$mode.fg] guibg=$_theme[$mode.bg]" "$normal"
_theme_esc 48 $_theme[$mode.bg_alt]; want=$REPLY
expect "pick and cat use the theme's current-line color" "$want" "$(_theme_line_bg; print -rn -- $REPLY)"
_theme_preview catppuccin $mode
lines=("${(@ps:\x1f:)REPLY}")
expect "the preview has 4 lines" 4 ${#lines}
_theme_esc 48 $_theme[$mode.bg]
[[ ${lines[1]} == "$REPLY"* ]] || fail "the preview" "isn't on the theme's background: ${(q+)lines[1]}"
has "the preview names the palette" "$_theme[${mode}_name]" "${lines[4]}"
cat_out=$(_cat_render -H 2 --paging=never $REPO/zshrc 2>&1)   # -H draws a line in the current-line color
has "cat -h highlights with the theme" "$want" "$cat_out"

# The picker: type part of a name, press Enter
( sleep 1; print -rn -- everf; sleep 0.6; print -rn -- $'\r'; sleep 1.5 ) \
  | TERM=xterm-256color perl -e 'alarm 20; exec @ARGV' script -q /dev/null zsh -i -c theme >/dev/null 2>&1
expect "picking a theme switches to it" everforest "$(<$choice)"
( sleep 1; print -rn -- gith; sleep 0.6; print -rn -- $'\e'; sleep 1 ) \
  | TERM=xterm-256color perl -e 'alarm 20; exec @ARGV' script -q /dev/null zsh -i -c theme >/dev/null 2>&1
expect "Esc keeps the theme" everforest "$(<$choice)"

# Terminal.app: the switcher asks for the theme's profile for the current mode.
# A do-nothing osascript goes first on PATH too, so the real Terminal is never
# told to switch even if the stand-in function were skipped.
mkdir -p $T/bin && print -r -- $'#!/bin/sh\ncat >/dev/null' > $T/bin/osascript && chmod +x $T/bin/osascript
PATH=$T/bin:$PATH TERM_PROGRAM=Apple_Terminal zsh -i -c "
  osascript() { [[ \$1 == - ]] && print -r -- \"\$2|\$3\" > $T/profile; }   # stand-in: note the profile and tab asked for
  _terminal_profiles_found+=('Everforest Dark' 1 'Everforest Light' 1)
  _sync_terminal_appearance; sleep 0.5" >/dev/null 2>&1
expect "Terminal switches every tab to the theme's profile" "Everforest ${(C)mode}|" "$(<$T/profile)"
"$REPO/terminal/install-profiles.sh" nonsense 2>/dev/null && fail "install-profiles.sh nonsense" "should fail"

# --- Random ----------------------------------------------------------------------------------
out=$(theme random; print -r -- "session=$DOTFILES_THEME")
has "theme random" "Theme: random. Each new session picks one of the 11 themes" "$out"
expect "theme random saves it" random "$(<$choice)"
session=${out##*session=}
_theme_exists $session || fail "theme random" "picked ${(q+)session}, which isn't a theme"
has "theme --list marks random" "* random" "$(theme --list)"
# Each new session picks for itself, and keeps its pick
typeset -A seen=()
for i in {1..12}; do
  t=$(env -u DOTFILES_THEME zsh -i -c '_theme_current; a=$REPLY; _theme_current; [[ $a == $REPLY && $a == $DOTFILES_THEME ]] && print -r -- $a' 2>/dev/null)
  _theme_exists $t || { fail "a random session" "got ${(q+)t}"; break; }
  seen[$t]=1
done
(( ${#seen} >= 2 )) || fail "random sessions" "12 new sessions all picked ${(k)seen}"
# What's started from a session keeps its theme: a shell inside it, Vim, cat
expect "a shell inside keeps the session's theme" one "$(DOTFILES_THEME=one zsh -i -c '_theme_current; print -r -- $REPLY' 2>/dev/null)"
_theme_read one
normal=$(DOTFILES_THEME=one vim -N -es -u $REPO/vimrc -c 'redir! > /dev/stdout | silent hi Normal | redir END' -c 'qa!' 2>/dev/null)
has "vim uses the session's theme" "guibg=$_theme[$mode.bg]" "$normal"
# In Terminal, a random session recolors only its own tab
PATH=$T/bin:$PATH TERM_PROGRAM=Apple_Terminal DOTFILES_THEME=gruvbox zsh -i -c "
  osascript() { [[ \$1 == - ]] && print -r -- \"\$2|\$3\" > $T/profile; }
  _terminal_profiles_found+=('Gruvbox Dark' 1 'Gruvbox Light' 1)
  TTY=/dev/ttys042 _sync_terminal_appearance; sleep 0.5" >/dev/null 2>&1
expect "a random session switches only its own tab" "Gruvbox ${(C)mode}|/dev/ttys042" "$(<$T/profile)"
# Choosing a theme ends random, even in sessions that had picked another
theme solarized >/dev/null
expect "a fixed theme wins over the session's pick" solarized "$(DOTFILES_THEME=one zsh -i -c '_theme_current; print -r -- $REPLY' 2>/dev/null)"
( sleep 1; print -rn -- rand; sleep 0.6; print -rn -- $'\r'; sleep 1.5 ) \
  | TERM=xterm-256color perl -e 'alarm 20; exec @ARGV' script -q /dev/null zsh -i -c theme >/dev/null 2>&1
expect "Random can be picked in the menu" random "$(<$choice)"

(( failures == 0 ))
