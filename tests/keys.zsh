# tests/keys.zsh -- checks the line-editor keys (Ctrl-R, Ctrl-T, Alt-C, Alt-G,
# Esc Esc, Ctrl-Z, Alt-Backspace) from functions.zsh and zshrc
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this). Each check types keys into a
# real interactive zsh in a terminal made by script(1), so the widgets run in
# the actual line editor. Exits non-zero on failure.

typeset -i failures=0
fail() { print -r -- "keys ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }

# Type each key argument into a fresh interactive zsh, with a pause between
# them, then exit. Killed after 30 seconds so a stuck picker fails instead of
# hanging the suite.
in_shell() {
  ( sleep 1.5; local k; for k in "$@" $'exit\r'; do print -rn -- "$k"; sleep 0.5; done; sleep 0.5 ) \
    | TERM=xterm-256color perl -e 'alarm 30; exec @ARGV' script -q /dev/null zsh -i >/dev/null 2>&1
}
OUT=~/keys-out.txt
result() { command cat $OUT 2>/dev/null; }

# --- the bindings ---------------------------------------------------------------------
expect "ctrl-r"        '"^R" _keys_history'            "$(bindkey '^R')"
expect "ctrl-t"        '"^T" _keys_files'              "$(bindkey '^T')"
expect "alt-c"         '"^[c" _keys_z'                 "$(bindkey '^[c')"
expect "alt-g"         '"^[g" _keys_git'               "$(bindkey '^[g')"
expect "esc esc"       '"^[^[" _keys_sudo'             "$(bindkey '^[^[')"
expect "ctrl-z"        '"^Z" _keys_fg'                 "$(bindkey '^Z')"
expect "ctrl-x ctrl-e" '"^X^E" edit-command-line'      "$(bindkey '^X^E')"
expect "alt-e"         '"^[e" edit-command-line'       "$(bindkey '^[e')"
expect "shift-tab"     '"^[[Z" reverse-menu-complete'  "$(bindkey '^[[Z')"
expect "alt-backspace" '"^[^?" _backward_kill_segment' "$(bindkey '^[^?')"
expect "alt-h"         'function'                      "$(whence -w run-help | command cut -d' ' -f2)"

# --- pick --style: the colors the pickers use -------------------------------------------
E=$'\e'
_pick_qi=1 _pick_done=0; _pick_style shell 'git commit -m "x" # n' 'git commit -m "x" # n' "" "" 0 0
[[ $REPLY == *"${E}[32;22;24mgit"* ]]     || fail "style shell: command green" "${(q+)REPLY}"
[[ $REPLY == *"${E}[36;22;24m-m"* ]]      || fail "style shell: option cyan" "${(q+)REPLY}"
[[ $REPLY == *"${E}[33;22;24m\"x\""* ]] || fail "style shell: string yellow" "${(q+)REPLY}"
[[ $REPLY == *"${E}[90;22;24m# n"* ]]     || fail "style shell: comment grey" "${(q+)REPLY}"
_pick_qi=1 _pick_done=0; _pick_style shell 'no-such-command-here' 'no-such-command-here' "" "" 0 0
[[ $REPLY == *"${E}[31;22;24mno-such"* ]] || fail "style shell: unknown command red" "${(q+)REPLY}"
_pick_qi=1 _pick_done=0; _pick_style shell 'git status' 'git status' "st" "(#i)" 1 0
[[ $REPLY == *"${E}[33;22;4mst"* ]]       || fail "style: typed text underlined" "${(q+)REPLY}"

P=~/keys-paths; mkdir -p $P/sub; : > $P/sub/plain.txt; print '#!/bin/sh' > $P/run.sh; chmod +x $P/run.sh
( cd $P
  _pick_qi=1 _pick_done=0; _pick_style path sub/plain.txt sub/plain.txt "" "" 0 0
  [[ $REPLY == "${E}[90;22;24msub/${E}[39;22;24mplain.txt"* ]] || fail "style path: folders grey, file plain" "${(q+)REPLY}"
  _pick_qi=1 _pick_done=0; _pick_style path sub sub "" "" 0 0
  [[ $REPLY == "${E}[34;1;24msub"* ]] || fail "style path: folder blue and bold" "${(q+)REPLY}"
  _pick_qi=1 _pick_done=0; _pick_style path run.sh run.sh "" "" 0 0
  [[ $REPLY == "${E}[32;22;24mrun.sh"* ]] || fail "style path: program green" "${(q+)REPLY}"
  (( failures == 0 )) )
(( $? == 0 )) || (( failures++ ))

# --- in the line editor ---------------------------------------------------------------
# Ctrl-R: the picked command replaces the line
command rm -f $OUT
in_shell $'print -s "print -r -- from-history"\r' $'\x12' 'fromhist' $'\r' " > $OUT"$'\r'
expect "ctrl-r puts the picked command on the line" from-history "$(result)"

# Ctrl-R: the newest of several matches comes first, and a repeat counts as new
command rm -f $OUT
in_shell $'print -s "print -r -- old-pick"; print -s "print -r -- new-pick"; print -s "print -r -- old-pick"\r' \
  $'\x12' 'pick' $'\r' " > $OUT"$'\r'
expect "ctrl-r lists the newest first" old-pick "$(result)"
command rm -f $OUT
in_shell $'print -s "print -r -- one-pick"; print -s "print -r -- two-pick"\r' $'\x12' 'pick' $'\r' " > $OUT"$'\r'
expect "ctrl-r lists the newest first (2)" two-pick "$(result)"

# Ctrl-T: the picked path goes in at the cursor, quoted
D=~/keys-files; command rm -rf $D; mkdir -p "$D/sub dir"; : > "$D/sub dir/target.txt"; : > $D/other.txt
command rm -f $OUT
in_shell "cd $D"$'\r' 'print -r -- ' $'\x14' 'targ' $'\r' " > $OUT"$'\r'
expect "ctrl-t inserts the picked path" "sub dir/target.txt" "$(result)"

# Alt-C: cd to the picked z folder
mkdir -p ~/keys-zone/deep-folder
command rm -f $OUT
in_shell "cd ~/keys-zone/deep-folder; cd ~"$'\r' $'\ec' 'deepf' $'\r' "pwd > $OUT"$'\r'
expect "alt-c goes to the picked folder" "$HOME/keys-zone/deep-folder" "$(result)"

# Alt-G: changed files from git status, renames as their new path
G=~/keys-git; command rm -rf $G; mkdir -p $G
( cd $G && command git init -q && print a > kept.txt && print b > old.txt \
    && command git add . && command git -c user.name=t -c user.email=t@t commit -qm init \
    && print change >> kept.txt && command git mv old.txt new.txt )
command rm -f $OUT
in_shell "cd $G"$'\r' 'print -rl -- ' $'\eg' $'\t' $'\t' $'\r' " > $OUT"$'\r'
expect "alt-g inserts the marked changed files" $'kept.txt\nnew.txt' "$(result | command sort)"

# Esc Esc: sudo goes in front (and the line is printed, not run)
command rm -f $OUT
in_shell 'ls' $'\e\e' $'\x01' 'print -r -- ' $'\x05' " > $OUT"$'\r'
expect "esc esc adds sudo" "sudo ls" "$(result)"

command rm -f $OUT
in_shell 'sudo ls' $'\e\e' $'\x01' 'print -r -- ' $'\x05' " > $OUT"$'\r'
expect "esc esc takes sudo off" "ls" "$(result)"

# Ctrl-Z on an empty line brings back the suspended job: it has written its
# file before the next command only if fg ran (a stopped job can still finish
# when the terminal closes, so the file is checked before that; macOS cat gives
# up when resumed, so the job is a zsh)
command rm -f $OUT $OUT.seen
in_shell "zsh -fc 'sleep 1; print resumed' > $OUT"$'\r' $'\x1a' $'\x1a' '' '' '' "command cp $OUT $OUT.seen"$'\r'
expect "ctrl-z on an empty line runs fg" resumed "$(command cat $OUT.seen 2>/dev/null)"

# Alt-Backspace deletes one path segment
command rm -f $OUT
in_shell 'print -r -- one/two/three' $'\e\x7f' " > $OUT"$'\r'
expect "alt-backspace deletes one path segment" "one/two/" "$(result)"

(( failures == 0 ))
