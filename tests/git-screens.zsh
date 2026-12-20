#!/bin/zsh -f
# tests/git-screens.zsh -- checks git resolve, git hunks, git sw and git
# stashes (bin/), the screens that share bin/lib/screen.zsh with git rb
#
#   zsh -f tests/git-screens.zsh <empty folder>
#
# Run with HOME set to a throwaway home (tests/smoke.sh does this). Each check
# makes a small repo and types keys into the screen in a real terminal
# (tests/tty.pl). Exits non-zero on failure.

setopt no_unset
T=${1:?usage: git-screens.zsh <empty folder>}
TESTS=${${(%):-%x}:A:h}
path=($TESTS:h/bin $path)
export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@example.com
export COLUMNS=100 LINES=22 TERM=xterm-256color

typeset -i failures=0
fail() { print -r -- "git screens ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
has() { [[ $3 == *"$2"* ]] || fail "$1" "expected to see ${(q+)2} in: $3"; }
hasnt() { [[ $3 != *"$2"* ]] || fail "$1" "didn't expect ${(q+)2} in: $3"; }

# Type keys into a command; the screen, without escapes, goes in $screen
typeset screen
run() {   # run <keys>... -- <command>
  local log=$T/screen.log
  TTY_READY=$'\e[?1049h' TTY_TIMEOUT=30 TTY_LOG=$log perl $TESTS/tty.pl "$@" >/dev/null 2>&1
  screen=$(perl -pe 's/\e\[[0-9;?]*[a-zA-Z]//g; s/\r//g' $log)
}
repo() {   # repo <name>: a fresh repo with one commit
  local d=$T/$1
  mkdir -p $d && cd $d || return 1
  git init -q -b main
  print -l 'one' 'two' > f.txt; git add .; git commit -qm Start
}
# Two branches that change the same line
clash() {   # clash <name>
  repo $1
  git switch -qc feature
  print -l 'feature' 'two' > f.txt; git commit -qam 'Feature change'
  git switch -q main
  print -l 'main' 'two' > f.txt; git commit -qam 'Main change'
}
DOWN=$'\e[B' UP=$'\e[A' ESC=$'\e' ENTER=$'\r' BS=$'\x7f'

# --- git resolve ------------------------------------------------------------------------------
clash resolve-none
out=$(git resolve 2>&1)
has "nothing to resolve" "Nothing to resolve" "$out"

# a merge: names both sides, takes one, commits
clash resolve-merge
git merge feature >/dev/null 2>&1
run y c -- git resolve
has "merge header" "Merge paused" "$screen"
has "merge: this branch's side" "main's version" "$screen"
has "merge: the other side" "feature's version" "$screen"
has "merge: who changed it" "feature changed it in \"Feature change\"" "$screen"
has "merge: done" "Merged feature into main" "$screen"
expect "merge committed" "" "$(git status --porcelain)"
expect "merge took feature's" feature "$(head -1 f.txt)"
expect "merge commit has two parents" 2 "$(git log -1 --format=%p | wc -w | tr -d ' ')"

# giving up a merge asks, then aborts
clash resolve-abort
git merge feature >/dev/null 2>&1
run a y -- git resolve
has "merge: give up" "Gave up the merge" "$screen"
[[ -f .git/MERGE_HEAD ]] && fail "merge: give up" "the merge is still under way"

# continue refuses while a conflict is left; quitting leaves it as it was
clash resolve-quit
git merge feature >/dev/null 2>&1
run c q -- git resolve
has "continue too soon" "Still to resolve: f.txt" "$screen"
has "quit summary" "git merge --abort" "$screen"
[[ -f .git/MERGE_HEAD ]] || fail "quit" "the merge was finished or given up"

# a cherry-pick: "This commit", skip asks first
clash resolve-pick
git cherry-pick feature >/dev/null 2>&1
run s y -- git resolve
has "pick header" "Cherry-pick paused" "$screen"
has "pick: this commit" "This commit" "$screen"
[[ -f .git/CHERRY_PICK_HEAD ]] && fail "pick: skip" "the cherry-pick is still under way"
expect "pick skipped" "Main change" "$(git log -1 --format=%s)"

# a revert: "Undoing it", take the undo, continue
repo resolve-revert
print -l 'changed' 'two' > f.txt; git commit -qam 'Change one'
print -l 'changed again' 'two' > f.txt; git commit -qam 'Change it again'
git revert --no-edit HEAD~ >/dev/null 2>&1
run m c q -- git resolve
has "revert header" "Revert paused" "$screen"
has "revert: the undo" "Undoing it" "$screen"
has "revert: nothing left to commit" "nothing to commit: s skips it" "$screen"
[[ -f .git/REVERT_HEAD ]] || fail "revert: nothing to commit" "the revert was finished or given up"
git revert --abort
git revert --no-edit HEAD~ >/dev/null 2>&1
print -l 'reverted' 'two' > f.txt
run c -- git resolve
has "revert: done" "Undid the commit on main" "$screen"
expect "revert kept the fix" reverted "$(head -1 f.txt)"
expect "revert committed" "" "$(git status --porcelain)"

# a name git could read as a pattern touches only that file
repo resolve-glob
print 1 > '[ab].txt'; print 1 > a.txt; git add .; git commit -qm Names
git switch -qc feature; print feature > '[ab].txt'; git commit -qam 'Feature names'
git switch -q main; print main > '[ab].txt'; git commit -qam 'Main names'
print 'my edit' > a.txt
git merge feature >/dev/null 2>&1
run y c -- git resolve
expect "pattern-like name: took feature's" feature "$(<'[ab].txt')"
expect "pattern-like name: a.txt kept" "my edit" "$(<a.txt)"

# a binary conflict (no markers) stays open until a side is chosen
repo resolve-binary
printf 'base\0x' > b.bin; git add .; git commit -qm Binary
git switch -qc feature; printf 'feature\0x' > b.bin; git commit -qam 'Feature binary'
git switch -q main; printf 'main\0x' > b.bin; git commit -qam 'Main binary'
git merge feature >/dev/null 2>&1
run c y c -- git resolve
has "binary: still open" "Still to resolve: b.bin" "$screen"
has "binary: says to choose" "choose a side: m or y" "$screen"
expect "binary: took feature's" feature "$(head -c 7 b.bin)"
[[ -f .git/MERGE_HEAD ]] && fail "binary" "the merge wasn't committed"

# no terminal: a summary
clash resolve-plain
git merge feature >/dev/null 2>&1
out=$(git resolve </dev/null 2>&1)
has "plain summary" "conflicts in: f.txt" "$out"
has "plain: what's next" "then: git commit" "$out"

# --- git stashes ---------------------------------------------------------------------------
repo stashes
print -l 'stashed' 'two' > f.txt; git stash -q -m 'Try a new first line'
print 'scratch' > notes.txt
run s "Notes for later$ENTER" q -- git stashes
has "stashes: list" "Try a new first line" "$screen"
has "stashes: stashed" "Stashed your changes" "$screen"
expect "stashes: stashed, untracked too" "" "$(git status --porcelain)"
expect "stashes: newest first" "Notes for later" "$(git stash list -1 --format=%gs | sed 's/^On main: //')"

# apply keeps it, pop drops it, drop asks first
run a q -- git stashes
expect "apply keeps the stash" 2 "$(git stash list | wc -l | tr -d ' ')"
has "applied" "Applied stash@{0}" "$screen"
[[ -f notes.txt ]] || fail "apply" "notes.txt didn't come back"
git stash -q -u
run "$DOWN" d n q -- git stashes
has "drop asks" "Drop stash@{1}" "$screen"
expect "n keeps it" 3 "$(git stash list | wc -l | tr -d ' ')"
run "$DOWN" d y q -- git stashes
expect "y drops it" 2 "$(git stash list | wc -l | tr -d ' ')"
run p q -- git stashes
expect "pop drops the stash" 1 "$(git stash list | wc -l | tr -d ' ')"

# a stash that conflicts opens the conflict screen
repo stash-clash
print -l 'stashed' 'two' > f.txt; git stash -q -m 'Clashes'
print -l 'committed' 'two' > f.txt; git commit -qam 'Change the first line'
run p y c -- git stashes
has "stash conflict" "Stash applied, with conflicts" "$screen"
has "stash: its side" "The stash" "$screen"
has "stash: kept" "git keeps a stash that hit a conflict" "$screen"
expect "stash conflict: took the stash's" stashed "$(head -1 f.txt)"
expect "stash conflict: left unstaged" " M f.txt" "$(git status --porcelain)"
expect "stash conflict: stash kept" 1 "$(git stash list | wc -l | tr -d ' ')"

# quitting one stash conflict doesn't carry its files into the next
repo stash-stale
print 1 > g.txt; git add g.txt; git commit -qm 'Add g'
print -l 'stashed' 'two' > f.txt; git stash -q -m 'F'
print -l 'committed' 'two' > f.txt; git commit -qam 'Change f'
git stash apply -q >/dev/null 2>&1
run q -- git resolve
git checkout -q --theirs -- f.txt; git add f.txt; git commit -qm 'Settled by hand' >/dev/null 2>&1
print stashed > g.txt; git stash -q -m 'G'
print committed > g.txt; git commit -qam 'Change g'
print -l 'staged' 'two' > f.txt; git add f.txt
git stash apply -q >/dev/null 2>&1
run y c -- git resolve
hasnt "stash: no stale files" "f.txt  " "$screen"
expect "stash: your staging kept" "M  f.txt" "$(git status --porcelain -- f.txt)"
expect "stash: took the stash's g" stashed "$(<g.txt)"
cd $T/stash-clash

# git brings back part of a stash, then stops: say what it said, and that
repo stash-partial
print -l 'stashed' 'two' > f.txt; print u > u.txt; git stash -q -u -m 'With a new file'
print mine > u.txt
run a q -- git stashes
has "stash: git's reason" "Couldn't apply it: u.txt already exists; some of it came back" "$screen"
has "stash: some came back" "; some of it came back" "$screen"
cd $T/stash-clash

out=$(git stashes </dev/null)
has "stashes, no terminal" "stash@{0}: On main: Clashes" "$out"

# --- git hunks -------------------------------------------------------------------------------
repo hunks
seq 1 30 > nums.txt; git add .; git commit -qm Numbers
sed -i '' 's/^3$/three/; s/^25$/twenty-five/' nums.txt
print 'new' > new.txt
run q -- git hunks
has "hunks: header" "Stage your changes" "$screen"
has "hunks: two parts" "nums.txt  lines 22–28" "$screen"
has "hunks: new file" "new file, not tracked yet" "$screen"
has "hunks: the part" "+three" "$screen"

# space stages the current part, and only it
run "$DOWN" " " q -- git hunks
expect "hunks: staged one part" "+twenty-five" "$(git diff --cached | grep '^+[a-z]')"
expect "hunks: left the other" "+three" "$(git diff | grep '^+[a-z]')"
has "hunks: counts" "1 of 3 parts staged" "$screen"
# and again unstages it
run " " q -- git hunks
expect "hunks: unstaged" "" "$(git diff --cached)"

# a stages a whole file; the new one too
run a "$DOWN" "$DOWN" a q -- git hunks
expect "hunks: whole files" $'new.txt\nnums.txt' "$(git diff --cached --name-only)"
git reset -q

# smaller parts: one line each, staged on their own
sed -i '' 's/^10$/ten/' nums.txt
run s "$DOWN" " " q -- git hunks
has "hunks: smaller" "smaller parts" "$screen"
expect "hunks: one small part" "+ten" "$(git diff --cached | grep '^+[a-z]')"
git reset -q

# d throws a part away, after asking
run "$DOWN" d n q -- git hunks
has "hunks: d asks" "Throw away this part of nums.txt" "$screen"
expect "hunks: n keeps it" 3 "$(git diff | grep -c '^+[a-z]')"
run d y q -- git hunks
expect "hunks: y throws it away" 1 "$(git diff | grep -c '^+[a-z]')"

# c commits what's staged
run " " c -- env GIT_EDITOR='sh -c "echo Staged part > \$1" sh' git hunks
expect "hunks: committed" "Staged part" "$(git log -1 --format=%s 2>/dev/null)"

# names that look like patterns, and paths from a subfolder
repo hunks-paths
mkdir sub; print 1 > a.txt; print 1 > b.txt; print 1 > '[ab].txt'; print 1 > sub/a.txt
git add .; git commit -qm Files
print 2 > a.txt; print 2 > b.txt; print 2 > '[ab].txt'; print 2 > sub/a.txt
run a q -- git hunks '[ab].txt'
expect "hunks: only the pattern-like file" '[ab].txt' "$(git diff --cached --name-only)"
git reset -q
cd sub
run a q -- git hunks a.txt
expect "hunks: a path from a subfolder" sub/a.txt "$(git diff --cached --name-only)"
cd ..; git reset -q

repo hunks-none
out=$(git hunks 2>&1)
has "hunks: nothing" "Nothing to stage" "$out"

# --- git sw ------------------------------------------------------------------------------------
mkdir -p $T/sw-origin && git -C $T/sw-origin init -q --bare -b main
repo sw
git remote add origin $T/sw-origin
git push -q -u origin main 2>/dev/null
git switch -qc login-form; print b >> f.txt; git commit -qam 'Add the login form'
git push -q -u origin login-form 2>/dev/null
print c >> f.txt; git commit -qam 'Validate it'
git switch -qc old-fix; git push -q -u origin old-fix 2>/dev/null
git push -q origin --delete old-fix 2>/dev/null; git fetch -q -p
git push -q origin main:shared-work 2>/dev/null; git fetch -q
git switch -q main; git switch -q login-form

run "$ESC" -- git sw
has "sw: header" "Switch branch" "$screen"
has "sw: current" "● login-form" "$screen"
has "sw: ahead" "↑1" "$screen"
has "sw: gone" "⚠ gone from origin" "$screen"
has "sw: origin only" "shared-work  on origin only" "$screen"
first=${${(M)${(f)screen}:#*(●|  )*([a-z-])  *}[1]-}
has "sw: most recent first" "login-form" "$first"

run "$DOWN" "$ENTER" -- git sw
expect "sw: switch to the next most recent" main "$(git branch --show-current)"
run o l d "$ENTER" -- git sw
expect "sw: type to narrow" old-fix "$(git branch --show-current)"
run o l d "$BS$BS$BS" m a i n "$ENTER" -- git sw
expect "sw: backspace" main "$(git branch --show-current)"
run s h a r e d "$ENTER" -- git sw
expect "sw: an origin-only branch" shared-work "$(git branch --show-current)"
expect "sw: it tracks origin's" origin/shared-work "$(git rev-parse --abbrev-ref '@{u}')"
run b r a n d - n e w "$ENTER" -- git sw
has "sw: nothing matches" 'make branch "brand-new" here' "$screen"
expect "sw: made the branch" brand-new "$(git branch --show-current)"
git sw - >/dev/null 2>&1
expect "sw -: passes through" shared-work "$(git branch --show-current)"
out=$(git sw </dev/null 2>&1)
has "sw: no terminal" "needs a terminal" "$out"

# --- NO_COLOR: symbols carry the meaning --------------------------------------------------
cd $T/sw
run "$ESC" -- env NO_COLOR=1 git sw
hasnt "NO_COLOR" $'\e[3' "$(<$T/screen.log)"
has "NO_COLOR keeps symbols" "⚠ gone from origin" "$screen"

(( failures == 0 ))
