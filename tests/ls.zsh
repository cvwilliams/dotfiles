# tests/ls.zsh -- checks the eza-style ll/la and the tree-style lt in functions.zsh
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this). Exits non-zero on any failure.

typeset -i failures=0
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
zmodload zsh/datetime

strip() { sed -E $'s/\x1b\\[[0-9;]*[mK]//g'; }
fail() { print -r -- "ls ($1):"; shift; print -r -- "$@"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "  expected: ${(q+)2}"$'\n'"  got:      ${(q+)3}"; }
row() { print -r -- "$1" | grep -E " $2\$"; }          # the row whose name column is $2
q() { git "$@" >/dev/null 2>&1; }
ago() { touch -h -t "$(date -r $(( EPOCHSECONDS - $2 )) +%Y%m%d%H%M.%S)" "$1"; }

# --- A repo with one of each kind of entry ---------------------------------------------
mkdir -p ~/ls-test && cd ~/ls-test || exit 1
q init
print -r -- '*.log' > .gitignore
print readme > README; print staged > staged.txt; print '#!/bin/sh' > run.sh; chmod +x run.sh
mkdir sub; print inside > sub/inside.txt
q add -A; q commit -m one
print changed >> README                       # unstaged change
print changed >> staged.txt; q add staged.txt # staged change
print new > notes.md                          # untracked
print log > ignored.log                       # ignored
print hidden > .hidden
ln -s README link
dd if=/dev/zero of=big.bin bs=1000 count=2100 2>/dev/null
ago notes.md 300; ago README $(( 3 * 86400 )); ago run.sh $(( 400 * 86400 )); ago big.bin 30
for f in ignored.log staged.txt sub link .gitignore .hidden; do ago $f 7200; done   # older than big.bin

out=$(_ll_render | strip)

# Header, then folders first and names sorted ignoring case
expect "header" "Permissions Size Modified Git Name" "$(print -r -- "$out" | head -1 | tr -s ' ')"
expect "order" "sub/ big.bin ignored.log link → README notes.md README run.sh staged.txt" \
  "$(print -r -- "$out" | tail -n +2 | sed -E 's/.* (--|-M|M-|-N|-I|MM) //' | tr '\n' ' ' | sed 's/ $//')"

# Git column: staged then unstaged state
[[ "$(row "$out" README)"     == *" -M README" ]]     || fail "git unstaged" "$(row "$out" README)"
[[ "$(row "$out" staged.txt)" == *" M- staged.txt" ]] || fail "git staged" "$(row "$out" staged.txt)"
[[ "$(row "$out" notes.md)"   == *" -N notes.md" ]]   || fail "git new" "$(row "$out" notes.md)"
[[ "$(row "$out" ignored.log)" == *" -I ignored.log" ]] || fail "git ignored" "$(row "$out" ignored.log)"
[[ "$(row "$out" run.sh)"     == *" -- run.sh" ]]     || fail "git clean" "$(row "$out" run.sh)"

# Permissions, sizes and relative dates
[[ "$(row "$out" run.sh)" == .rwxr-xr-x* ]]           || fail "permissions" "$(row "$out" run.sh)"
[[ "$(row "$out" sub/)" == d* ]]                      || fail "folder type" "$(row "$out" sub/)"
[[ "$(row "$out" big.bin)" =~ ' 2\.1M ' ]]            || fail "size in M" "$(row "$out" big.bin)"
[[ "$(row "$out" sub/)" =~ '^drwx[^ ]+ +- ' ]]        || fail "folder size is -" "$(row "$out" sub/)"
[[ "$(row "$out" notes.md)" == *" 5 minutes ago "* ]] || fail "minutes ago" "$(row "$out" notes.md)"
[[ "$(row "$out" README)" == *" 3 days ago "* ]]      || fail "days ago" "$(row "$out" README)"
[[ "$(row "$out" big.bin)" == *" just now "* ]]       || fail "just now" "$(row "$out" big.bin)"
[[ "$(row "$out" run.sh)" =~ ' [0-9]{1,2} [A-Z][a-z]{2} [0-9]{4} ' ]] || fail "old date" "$(row "$out" run.sh)"
[[ "$(row "$out" 'link → README')" == l* ]]           || fail "symlink" "$(row "$out" 'link → README')"

# Colors: permission letters and folder names
raw=$(_ll_render)
[[ $raw == *$'\e[33mr'* && $raw == *$'\e[31mw'* && $raw == *$'\e[32mx'* ]] || fail "permission colors" "missing r/w/x colors"

# la shows hidden files; ll doesn't
[[ $out != *.hidden* ]] || fail "ll hides dotfiles" "$out"
[[ "$(_ll_render -a | strip)" == *" .hidden"* ]] || fail "la shows dotfiles" "no .hidden"

# Sorting options
expect "-t newest first" "big.bin" "$(_ll_render -t | strip | sed -n 2p | awk '{print $NF}')"
expect "-S biggest first" "big.bin" "$(_ll_render -S | strip | sed -n 2p | awk '{print $NF}')"
expect "-r reverses" "staged.txt" "$(_ll_render -r | strip | sed -n 2p | awk '{print $NF}')"

# --git-ignore hides ignored files; a file argument lists just that file
[[ "$(_ll_render --git-ignore | strip)" != *ignored.log* ]] || fail "--git-ignore" "ignored.log still listed"
expect "file argument" 1 "$(_ll_render README | strip | tail -n +2 | wc -l | tr -d ' ')"

# Outside a repo there's no Git column
mkdir -p ~/plain && print x > ~/plain/file.txt
expect "no git column outside a repo" "Permissions Size Modified Name" \
  "$(cd ~/plain && _ll_render | strip | head -1 | tr -s ' ')"

# Piped output is the normal ls
expect "piped ll is ls -lh" "$(command ls -lh)" "$(ll)"

# --- lt: tree view ------------------------------------------------------------------------
mkdir -p ~/tree-test/dir1/dir2 ~/tree-test/node_modules/pkg && cd ~/tree-test || exit 1
q init
print -r -- $'*.log\nnode_modules/' > .gitignore
print a > a.txt; print b > dir1/b.txt; print '#!/bin/sh' > dir1/dir2/c.sh; chmod +x dir1/dir2/c.sh
print x > node_modules/pkg/index.js; print log > debug.log; print h > .hidden
q add -A; q commit -m one

expect "lt" ".
├── dir1/
│   ├── dir2/
│   │   └── c.sh
│   └── b.txt
└── a.txt

2 directories, 3 files" "$(_lt_render | strip)"

expect "lt -L 1" ".
├── dir1/
└── a.txt

1 directory, 1 file" "$(_lt_render -L 1 | strip)"

expect "lt -d" ".
└── dir1/
    └── dir2/

2 directories" "$(_lt_render -d | strip)"

expect "lt -P keeps only matching files and their folders" ".
└── dir1/
    └── dir2/
        └── c.sh

2 directories, 1 file" "$(_lt_render -P '*.sh' | strip)"

expect "lt -I ignores a pattern" ".
├── dir1/
│   └── b.txt
└── a.txt

1 directory, 2 files" "$(_lt_render -I dir2 | strip)"

out=$(_lt_render -a | strip)
[[ $out == *"├── .gitignore"* && $out == *".hidden"* && $out != *".git/"* ]] || fail "lt -a" "$out"
out=$(_lt_render --no-ignore | strip)
[[ $out == *"node_modules/"* && $out == *"debug.log"* ]] || fail "lt --no-ignore" "$out"

out=$(_lt_render -s | strip)
[[ $out == *"[   2]  a.txt"* && $out =~ '\[ *[0-9]+\]  dir1/' ]] || fail "lt -s sizes" "$out"

print changed >> dir1/b.txt
[[ "$(_lt_render | strip)" == *"└── b.txt -M"* ]] || fail "lt git marker" "$(_lt_render | strip)"
q checkout dir1/b.txt

expect "lt with a folder argument" "dir1
├── dir2/
│   └── c.sh
└── b.txt

1 directory, 2 files" "$(_lt_render dir1 | strip)"

ln -s a.txt alink
[[ "$(_lt_render | strip)" == *"alink → a.txt"* ]] || fail "lt symlink" "$(_lt_render | strip)"

expect "piped lt has no color codes" "$(_lt_render | strip)" "$(lt | cat)"

(( failures == 0 ))
