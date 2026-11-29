# tests/emily.zsh -- checks pick (the fuzzy picker) and emily (the cheat sheet)
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this). Interactive parts are driven by
# typing keys into a real terminal with script(1). Exits non-zero on failure.

typeset -i failures=0
fail() { print -r -- "emily ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }

# Run a command in a real terminal, typing each key argument with a pause.
# Its stdout should be redirected to a file inside the command. Each run is
# killed after 20 seconds, so a picker left waiting for keys fails the check
# instead of hanging the whole suite.
in_tty() {
  local cmd=$1; shift
  ( sleep 1; local k; for k in "$@"; do print -rn -- "$k"; sleep 0.4; done; sleep 0.8 ) \
    | TERM=xterm-256color perl -e 'alarm 20; exec @ARGV' script -q /dev/null zsh -i -c "$cmd" >/dev/null 2>&1
}
OUT=~/emily-out.txt
result() { command cat $OUT 2>/dev/null; }

# --- pick: the fuzzy picker -----------------------------------------------------------
command rm -f $OUT; in_tty "print -l apple banana cherry | pick > $OUT" bn $'\r'
expect "pick: letters in order, gaps allowed" banana "$(result)"

command rm -f $OUT; in_tty "print -l apple banana cherry | pick > $OUT" $'\e[B' $'\r'
expect "pick: down arrow" banana "$(result)"

command rm -f $OUT; in_tty "print -l apple banana cherry | pick > $OUT" $'\x0e' $'\x0e' $'\x10' $'\r'
expect "pick: ctrl-n / ctrl-p" banana "$(result)"

command rm -f $OUT; in_tty "print -l apple banana cherry | pick > $OUT; print \$? >> $OUT" $'\e'
expect "pick: esc cancels with status 130" 130 "$(result)"

command rm -f $OUT; in_tty "print -l Apple apple | pick > $OUT" A $'\r'
expect "pick: a capital makes it case-sensitive" Apple "$(result)"

command rm -f $OUT; in_tty "print -l apple banana | pick --custom > $OUT" kiwi $'\r'
expect "pick --custom: Enter with no match gives the typed text" kiwi "$(result)"

command rm -f $OUT; in_tty "print -l apple banana | pick --custom > $OUT" app $'\x19'
expect "pick --custom: ctrl-y gives the typed text even when it matches" app "$(result)"

command rm -f $OUT; in_tty "print -l apple banana cherry | pick --multi > $OUT" $'\t' $'\t' $'\r'
expect "pick --multi: tab marks several" $'apple\nbanana' "$(result)"

command rm -f $OUT; in_tty "print -l HEADER apple banana | pick --header-lines 1 > $OUT" $'\r'
expect "pick --header-lines: the header isn't selectable" apple "$(result)"

command rm -f $OUT; in_tty "print -l later-match match | pick > $OUT" match $'\r'
expect "pick: a match nearer the start ranks first" match "$(result)"

command rm -f $OUT; in_tty "print -l apple banana | pick --query ban > $OUT" $'\r'
expect "pick --query: starts filtered" banana "$(result)"

command rm -f $OUT; in_tty "print -l \$'one\tdetail' \$'two\tother' | pick --detail > $OUT" $'\r'
expect "pick --detail: returns the whole line" $'one\tdetail' "$(result)"

# --- emily: cheat files ----------------------------------------------------------------
mkdir -p ~/cheats-a ~/cheats-b
cat > ~/cheats-a/test.cheat <<'CHEAT'
% git, test

; a comment emily ignores
# Switch to a branch
git checkout <branch>

$ branch: printf 'main\nfeature\nfix\n'

# Say something
echo <word>

# Pick a numbered item
show <id>
$ id: printf 'ID NAME\n1 one\n2 two\n' --- --column 1 --header-lines 1

# Two steps that depend on each other
use <first> <second>
$ first: printf 'red\nblue\n'
$ second: printf '%s-light\n%s-dark\n' "$first" "<first>"

# Mapped value
flag <mapped>
$ mapped: printf 'false\ntrue\n' --- --map "grep -q t && echo 1 || echo 0"

# Several files at once
cat <files>
$ files: printf 'a.txt\nb.txt\nc.txt\n' --- --multi --expand

# A long command
printf '%s\n' one \
  two
CHEAT
cat > ~/cheats-b/other.cheat <<'CHEAT'
% colors

$ shade: printf 'crimson\nnavy\n'

% paint
@ colors

# Paint with a shared color
paint <shade>
CHEAT
export EMILY_PATH=~/cheats-a:~/cheats-b

list=$(emily --list)
[[ $list == *"Switch to a branch"*"git checkout <branch>"* ]] || fail "list" "$list"
[[ $list == *"git, test"* ]] || fail "tags in the list" "$list"
[[ $list != *"a comment emily ignores"* ]] || fail "comments ignored" "$list"
[[ $list == *"printf '%s\n' one \\"*"two"* ]] || fail "multi-line command" "$list"
expect "cheat count" 8 "$(emily --list | command grep -c '^- ')"

# --- emily: choosing and filling in -----------------------------------------------------
pe() { command rm -f $OUT; in_tty "emily --print > $OUT" "$@"; result; }

expect "suggested values" "git checkout feature" "$(pe checkout $'\r' fea $'\r')"
expect "a blank with no suggestions is typed in" "echo hello" "$(pe 'say some' $'\r' hello $'\r')"
expect "column and header lines" "show 2" "$(pe numbered $'\r' two $'\r')"
expect "later blanks see earlier choices" "use blue blue-dark" "$(pe 'two steps' $'\r' blue $'\r' dark $'\r')"
expect "--map" "flag 1" "$(pe mapped $'\r' true $'\r')"
expect "--multi --expand" 'cat "a.txt" "c.txt"' "$(pe 'several' $'\r' $'\t' $'\x0e' $'\t' $'\r')"
expect "@ shares another group's blanks" "paint navy" "$(pe paint $'\r' navy $'\r')"
expect "esc cancels" "" "$(pe checkout $'\r' $'\e')"
expect "emily with a search starts filtered" "echo hi" \
  "$(command rm -f $OUT; in_tty "emily --print say > $OUT" $'\r' hi $'\r'; result)"

# --- Bundled cheats and the key binding ---------------------------------------------------
unset EMILY_PATH
n=$(emily --list 2>&1 | command grep -c '^- ')
(( n >= 180 )) || fail "bundled cheats" "only $n cheats found"

# Every bundled suggestion command runs on its own when its cheat is picked, so
# each must finish quickly without input. Run them all from an empty folder,
# with no stdin and a 10 s limit. (Docker is pointed at nothing so OrbStack isn't
# started; ones asking System Events are skipped to avoid a permission prompt.)
setopt extended_glob   # for the <name> placeholder pattern below
_emily_load
mkdir -p ~/suggest-test
typeset -i slow=0 ran=0
for key in ${(k)_em_def}; do
  src=${_em_def[$key]%% --- *}
  [[ $src == *osascript* ]] && continue
  src=${src//<[A-Za-z0-9_]##>/x}   # earlier choices: a placeholder
  ( cd ~/suggest-test && DOCKER_HOST=unix:///nonexistent \
      perl -e 'alarm 10; exec @ARGV' zsh -f -c "$src" </dev/null >/dev/null 2>&1 )
  if (( $? == 142 )); then fail "suggestion took over 10 s" "${key#*:}: $src"; (( slow++ )); fi
  (( ran++ ))
done
(( ran >= 60 )) || fail "suggestion commands checked" "only $ran"
[[ "$(emily --list 2>&1)" != *"emily:"* ]] || fail "bundled cheats parse cleanly" "$(emily --list 2>&1 | command grep 'emily:')"
expect "ctrl-g opens emily" '"^G" _emily_widget' "$(bindkey '^G')"

(( failures == 0 ))
