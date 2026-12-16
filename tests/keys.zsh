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

# --- in the line editor ---------------------------------------------------------------
# Ctrl-R: the picked command replaces the line
command rm -f $OUT
in_shell $'print -s "print -r -- from-history"\r' $'\x12' 'fromhist' $'\r' " > $OUT"$'\r'
expect "ctrl-r puts the picked command on the line" from-history "$(result)"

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
