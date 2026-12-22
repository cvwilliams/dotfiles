# tests/cat.zsh -- checks the bat-style `cat` function in functions.zsh
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this). Exits non-zero on any failure.

typeset -i failures=0
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
COLUMNS=40

strip() { sed -E $'s/\x1b\\[[0-9;]*[mK]//g'; }
expect() {   # expect <description> <expected> <got>
  if [[ $3 != "$2" ]]; then
    print -r -- "cat ($1):"
    print -r -- "  expected: ${(q+)2}"
    print -r -- "  got:      ${(q+)3}"
    (( failures++ ))
  fi
}
render() { _cat_render --paging=never "$@" 2>&1; }
q() { git "$@" >/dev/null 2>&1; }

mkdir -p ~/cat-test && cd ~/cat-test || exit 1
print -r -- $'#!/bin/sh\n# say hello\necho "hi"' > hello.sh

# --- The layout: header, numbered gutter, footer -------------------------------
expect "full layout" \
"───────┬────────────────────────────────
       │ File: hello.sh
───────┼────────────────────────────────
   1   │ #!/bin/sh
   2   │ # say hello
   3   │ echo \"hi\"
───────┴────────────────────────────────" \
  "$(render hello.sh | strip)"

# --- Syntax colors from the vimrc palette (24-bit codes) --------------------------
out=$(render hello.sh)
[[ $out == *$'\e[38;2;'* ]] || { print "cat (colors): no syntax colors in output"; (( failures++ )) }
# (the quotes and the text inside get different groups; check the text itself)
expect "string text is colored" yes \
  "$([[ $out =~ $'\e\\[38;2;[0-9]+;[0-9]+;[0-9]+mhi\e\\[0m' ]] && echo yes || echo no)"

# --- --plain: colors only, no header or gutter --------------------------------------
expect "plain" $'#!/bin/sh\n# say hello\necho "hi"' "$(render --plain hello.sh | strip)"

# --- Several files get one header each ------------------------------------------------
print -r -- "second" > two.txt
expect "two headers" 2 "$(render hello.sh two.txt | strip | grep -c '│ File: ')"

# --- Line range and highlighted line --------------------------------------------------
expect "line range 2:3" $'   2   │ # say hello\n   3   │ echo "hi"' \
  "$(render --line-range 2:3 hello.sh | strip | grep '^ *[0-9]')"
expect "line range from 3" '   3   │ echo "hi"' "$(render -r 3: hello.sh | strip | grep '^ *[0-9]')"
expect "highlighted line has a background" yes \
  "$(render -H 2 hello.sh | grep 'say hello' | grep -q $'\e\\[48;2;' && echo yes || echo no)"
expect "highlighted line has no stray quoting" '   2   │ # say hello' \
  "$(render -H 2 hello.sh | strip | grep 'say hello')"

# --- Header rules are the right width in any locale -------------------------------------
expect "rules in the C locale" '───────┬────────────────────────────────' \
  "$(LC_ALL=C LANG=C render hello.sh | strip | head -1)"

# --- Language list --------------------------------------------------------------------------
langs=$(_cat_render -L)
[[ $'\n'$langs$'\n' == *$'\njson\n'* && $'\n'$langs$'\n' == *$'\nsh\n'* ]] \
  || { print -r -- "cat (list languages): json/sh missing from: ${langs[1,80]}"; (( failures++ )) }

# --- Show all: tabs, spaces, line ends --------------------------------------------------
print -rn -- $'a\tb c\n' > ws.txt
expect "show-all" "a→   b·c␊" "$(render --plain -A ws.txt | strip)"

# --- Empty, binary, missing, folder -----------------------------------------------------
: > empty.txt
expect "empty file" "<EMPTY>" "$(render empty.txt | strip | grep -o '<EMPTY>')"
print -rn -- $'\x89PNG\r\n\x1a\n\x00\x00\x00' > image.png
out=$(render image.png | strip)
[[ $out == *"binary"* && $out != *PNG$'\r'* ]] \
  || { print -r -- "cat (binary): $out"; (( failures++ )) }
out=$(render nope.txt hello.sh); st=$?
[[ $out == *"nope.txt: No such file or directory"* && $out == *"say hello"* ]] \
  || { print -r -- "cat (missing file): $out"; (( failures++ )) }
_cat_render --paging=never nope.txt >/dev/null 2>&1
expect "missing file exit status" 1 "$?"
_cat_render --paging=never nope.txt hello.sh >/dev/null 2>&1
expect "missing file, then a good one: exit status" 1 "$?"
_cat_render --paging=never hello.sh >/dev/null 2>&1
expect "exit status" 0 "$?"
_cat_render --paging=never image.png >/dev/null 2>&1
expect "binary file exit status" 0 "$?"
mkdir -p folder && touch folder/inside.txt
expect "folder lists its contents" yes "$(render folder | strip | grep -q inside.txt && echo yes || echo no)"

# --- Standard input with "-" ------------------------------------------------------------
expect "stdin header" "       │ File: STDIN" "$(print hi | render - | strip | sed -n 2p)"

# --- --language overrides the detected language ------------------------------------------
print -r -- '{"key": 1}' > data.txt
plain_txt=$(render --plain data.txt)
as_json=$(render --plain --language=json data.txt)
[[ $plain_txt != "$as_json" && $as_json == *$'\e[38;2;'* ]] \
  || { print "cat (language): --language=json didn't change the colors"; (( failures++ )) }

# --- Git change markers in the gutter ------------------------------------------------------
q init; print -r -- $'one\ntwo\nthree\nfour' > tracked.txt; q add tracked.txt; q commit -m one
print -r -- $'one\nTWO\nthree\nfour\nfive' > tracked.txt
expect "modified and added lines" $'   1   │ one\n   2 ~ │ TWO\n   3   │ three\n   4   │ four\n   5 + │ five' \
  "$(render tracked.txt | strip | grep '^ *[0-9]')"
print -r -- $'one\nthree\nfour' > tracked.txt
expect "deleted line" '   1 _ │ one' "$(render tracked.txt | strip | grep '^ *1 ')"

# --- The cat wrapper: real cat for pipes and cat's own options -------------------------------
expect "piped output is untouched" "$(command cat hello.sh)" "$(cat hello.sh)"
expect "cat -n is the real cat" "$(command cat -n hello.sh)" "$(cat -n hello.sh)"
# In a real terminal (script gives cat a tty), files get the bat-style view
out=$(script -q /dev/null zsh -i -c "cd ~/cat-test && cat --paging=never hello.sh" </dev/null 2>&1 | strip)
[[ $out == *"│ File: hello.sh"* ]] || { print -r -- "cat (terminal): $out"; (( failures++ )) }

(( failures == 0 ))
