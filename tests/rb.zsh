#!/bin/zsh -f
# tests/rb.zsh -- checks git rb (bin/git-rb): the plan screen, running the
# plan, conflicts, stops, undo, and what it refuses to do
#
#   zsh -f tests/rb.zsh <empty folder>
#
# Run with HOME set to a throwaway home that has the dotfiles installed
# (tests/smoke.sh does this), so the repo's gitconfig is the one in use. Each
# check makes a small repo and types keys into git rb in a real terminal
# (tests/tty.pl). Exits non-zero on failure.

setopt err_return no_unset
T=${1:?usage: rb.zsh <empty folder>}
TESTS=${${(%):-%x}:A:h}
path=($TESTS:h/bin $path)
export GIT_AUTHOR_NAME=T GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=T GIT_COMMITTER_EMAIL=t@example.com
export COLUMNS=100 LINES=20 TERM=xterm-256color
unsetopt err_return

typeset -i failures=0
fail() { print -r -- "rb ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
has() { [[ $3 == *"$2"* ]] || fail "$1" "expected to see ${(q+)2} in: $3"; }

# Type keys into git rb; the screen, without escapes, goes in $screen
typeset screen
rb() {   # rb <keys>... -- <args>
  local log=$T/screen.log
  TTY_READY=$'\e[?1049h' TTY_TIMEOUT=30 TTY_LOG=$log perl $TESTS/tty.pl "$@" >/dev/null 2>&1
  screen=$(perl -pe 's/\e\[[0-9;?]*[a-zA-Z]//g; s/\r//g' $log)
  raw=$(<$log)
}
subjects() { git log --reverse --format=%s main..; }

# A repo: main and login-form both change form.js, so its first commit conflicts
repo() {   # repo <name>
  local d=$T/$1
  mkdir -p $d && cd $d || return 1
  git init -q -b main
  print 'function submit() {}' > form.js; git add .; git commit -qm Start
  git switch -qc login-form
  print 'function submit() { check() }' > form.js; git commit -qam 'Add the login form'
  print v > validate.js; git add .; git commit -qm 'Validate the email field'
  print v2 > validate.js; git commit -qam wip
  print dbg > debug.txt; git add .; git commit -qm 'debug prints'
  print t > test.js; git add .; git commit -qm 'Add tests for the form'
  git switch -q main
  print 'function handleSubmit() {}' > form.js; git commit -qam 'Rename submit'
  git switch -q login-form
}
DOWN=$'\e[B' SHIFT_DOWN=$'\e[1;2B' ENTER=$'\r'

# --- The plan screen: what it shows, and quitting changes nothing ----------------------
repo plan
before=$(git rev-parse HEAD)
rb q -- git rb
has "header" "Rebase login-form onto main" "$screen"
has "what's new on main" "main has 1 new commit" "$screen"
has "lists the commits" "Validate the email field" "$screen"
has "predicts the conflict" "⚠ stops" "$screen"
has "says where" "Will stop here, with a conflict in form.js" "$screen"
has "the result" "Result: 5 commits on top of main, 1 stop to expect" "$screen"
has "quitting" "Nothing changed." "$screen"
expect "quitting leaves the branch alone" $before "$(git rev-parse HEAD)"
[[ $raw == *$'\e[33m⚠'* ]] || fail "colors" "the predicted stop isn't yellow"

# --- Tidying: fold, drop, reword and move ---------------------------------------------
repo tidy
git branch part1 HEAD~3   # a branch stacked on "Validate the email field"
# down to wip: fold; down: drop; down: reword; then move it up above the dropped one
rb $DOWN $DOWN f $DOWN d $DOWN r $'\x15' $'Test the login form\r' $'\e[1;2A' $ENTER q -- git rb -i
has "tidy header" "Tidy login-form" "$screen"
has "done screen" "✔ Rebased login-form" "$screen"
has "counts" "5 commits → 3" "$screen"
expect "the plan was followed" $'Add the login form\nValidate the email field\nTest the login form' "$(subjects)"
expect "fold kept the folded commit's change" v2 "$(<validate.js)"
[[ -e debug.txt ]] && fail "drop" "debug.txt is still there"
expect "a stacked branch moved too (rebase.updateRefs)" "Validate the email field" "$(git log -1 --format=%s part1)"
git merge-base --is-ancestor part1 HEAD || fail "updateRefs" "part1 isn't on the rebased branch"

# --- Undo ---------------------------------------------------------------------------------
out=$(git rb undo 2>&1)
has "undo" "is back as it was before the rebase" "$out"
expect "undo puts every commit back" 5 "$(git rev-list --count main..)"
out=$(git rb undo 2>&1)
has "undo twice" "wasn't a rebase, so there's nothing for undo to put back" "$out"

# undo puts stacked branches back too (rebase.updateRefs moved them)
mkdir -p $T/stack && cd $T/stack && git init -q -b main
print a > a.txt; git add .; git commit -qm Start
git switch -qc part1; print b > b.txt; git add .; git commit -qm 'Part one'
git switch -qc part2; print c > c.txt; git add .; git commit -qm 'Part two'
git switch -qc other part1; print o > o.txt; git add .; git commit -qm 'Other work'
git switch -q main; print m > m.txt; git add .; git commit -qm 'Main moves on'
git switch -q part2
p1=$(git rev-parse part1) p2=$(git rev-parse part2) other=$(git rev-parse other)
GIT_SEQUENCE_EDITOR=true git rebase -q -i main
git merge-base --is-ancestor main part1 || fail "stack" "the rebase didn't move part1 (rebase.updateRefs)"
out=$(git rb undo 2>&1)
has "undo: the stacked branch too" "and part1, which the rebase moved with it" "$out"
expect "undo: part2 back" $p2 "$(git rev-parse part2)"
expect "undo: part1 back" $p1 "$(git rev-parse part1)"
expect "undo: other branches left alone" $other "$(git rev-parse other)"
# a stacked branch that moved again since stays where it is
GIT_SEQUENCE_EDITOR=true git rebase -q -i main
git switch -q part1; git commit -q --allow-empty -m 'More on part one'; moved=$(git rev-parse HEAD); git switch -q part2
out=$(git rb undo 2>&1)
expect "undo: part2 back again" $p2 "$(git rev-parse part2)"
expect "undo: a branch changed since stays" $moved "$(git rev-parse part1)"

# --- fixup! commits start out folded under the commit they fix ------------------------
repo autosquash
print 'function submit() { check(); ok() }' > form.js; git commit -qam 'fixup! Add the login form'
rb q -- git rb -i
has "fixup! is folded" "↳ fold" "$screen"
[[ $screen == *"Add the login form"*"fixup! Add the login form"*"Validate the email field"* ]] \
  || fail "autosquash" "fixup! isn't right under its commit: $screen"
rb $ENTER q -- git rb -i
expect "fixup! folded in" $'Add the login form\nValidate the email field\nwip\ndebug prints\nAdd tests for the form' "$(subjects)"
# undo keeps a fixup! you made yourself (only git rb fix's own is taken back)
out=$(git rb undo 2>&1)
has "undo after your own fixup!" "is back as it was before the rebase" "$out"
expect "undo keeps your fixup! commit" "fixup! Add the login form" "$(git log -1 --format=%s)"
expect "undo: nothing staged" "" "$(git status --porcelain)"

# --- A conflict opens the conflict screen ----------------------------------------------
repo conflict
rb $ENTER q -- git rb
has "conflict screen" "Rebase paused at step 1 of 5" "$screen"
has "the steps" "● " "$screen"
has "the file" "✘ form.js" "$screen"
has "how many left" "1 conflict left" "$screen"
has "main's side" "main's version  function handleSubmit() {}" "$screen"
has "this commit's side" "This commit     function submit() { check() }" "$screen"
has "where main changed it" 'main changed it in "Rename submit"' "$screen"
has "continue waits" "c continue, once form.js is resolved" "$screen"
has "quitting leaves it paused" "Run git resolve (or git rb) again to come back to this screen" "$screen"
[[ $raw == *$'\e[31m✘'* ]] || fail "colors" "the conflicted file isn't red"
out=$(git rb </dev/null 2>&1)
has "no terminal: the plain summary" "conflicts in: form.js" "$out"

# c too soon, then y takes this commit's side, and c carries on to the end
rb c y c -- git rb
has "c too soon" "Still to resolve: form.js" "$screen"
has "y resolves" "✔ form.js" "$screen"
has "finished" "✔ Rebased login-form" "$screen"
expect "this commit's side was kept" "function submit() { check() }" "$(<form.js)"
expect "every commit is on main" 5 "$(git rev-list --count main..)"
in_rebase() { [[ -d .git/rebase-merge ]]; }
in_rebase && fail "finished" "the rebase is still under way"

# resolved, then quit: the summary says so (not "as planned")
repo resolved-quit
GIT_SEQUENCE_EDITOR=true git rebase -i main >/dev/null 2>&1
rb y q -- git rb
has "resolved and quit" "conflicts resolved: git rebase --continue" "$screen"
git rebase --abort

# m takes main's side
repo take-main
rb $ENTER m c q -- git rb
expect "main's side was kept" "function handleSubmit() {}" "$(<form.js)"

# fixing it in the editor: ⏎ opens it, and continue adds it
repo fix-in-editor
print -r -- '#!/bin/sh
for f; do case $f in +*) ;; *) printf "function fixed() {}\n" > "$f" ;; esac; done' > $T/fixer; chmod +x $T/fixer
GIT_EDITOR=$T/fixer rb $ENTER $ENTER c q -- git rb
has "fixed in the editor" "fixed; added when you continue" "$screen"
has "and carried on" "✔ Rebased login-form" "$screen"
expect "the fix went in" "function fixed() {}" "$(<form.js)"

# s skips the commit (after asking), a gives up (after asking)
repo skip
rb $ENTER s n s y q -- git rb
has "skip asks" "Skip this commit, leaving out its changes?" "$screen"
has "and finishes" "✔ Rebased login-form" "$screen"
expect "the conflicting commit was left out" 4 "$(git rev-list --count main..)"
repo give-up
before=$(git rev-parse HEAD)
rb $ENTER a y -- git rb
has "give up asks" "Give up the rebase and put login-form back as it was?" "$screen"
has "gave up" "Gave up the rebase: login-form is back as it was" "$screen"
[[ $screen == *"Rebased login-form"* ]] && fail "give up" "said it rebased"
expect "given up: as it was" $before "$(git rev-parse HEAD)"
in_rebase && fail "give up" "the rebase is still under way"

# a plain git rebase that stopped: git rb opens the screen for it
repo plain-git
GIT_SEQUENCE_EDITOR=true git rebase -i main >/dev/null 2>&1
rb y c -- git rb
has "after a plain git rebase" "✔ Rebased login-form" "$screen"

# --- A planned stop ------------------------------------------------------------------------
repo stop
rb $DOWN s $ENTER -- git rb -i
has "stops as planned" "stop here, as planned" "$screen"
expect "stopped after the second commit" "Validate the email field" "$(git log -1 --format=%s)"
git rebase --continue >/dev/null 2>&1
expect "continues" 5 "$(git rev-list --count main..)"

# --- git rb fix: fold staged changes into one of the branch's commits ----------------------
repo fix
before=$(git rev-parse HEAD)
print v3 > validate.js; git add validate.js
rb q -- git rb fix
has "fix header" "Fold your staged changes into a commit" "$screen"
has "marks commits that changed the staged files" "✎ validate.js" "$screen"
[[ $screen == *"▌ "*"wip"*"✎ validate.js"* ]] || fail "fix" "the newest commit that changed validate.js isn't chosen: $screen"
has "says it folds in cleanly" "Folds in cleanly; the 2 commits after it are replayed" "$screen"
has "quitting" "Nothing changed: your changes are still staged." "$screen"
rb $DOWN q -- git rb fix
has "predicts a clash" "Will stop straight away: your changes clash with this commit in validate.js" "$screen"
rb $ENTER -- git rb fix
has "fix done" '✔ Folded your staged changes into' "$screen"
expect "folded into wip" v3 "$(git show HEAD~2:validate.js)"
expect "the same commits" 'Add the login form
Validate the email field
wip
debug prints
Add tests for the form' "$(subjects)"
[[ -z $(git status --porcelain) ]] || fail "fix" "left changes behind: $(git status --porcelain)"
out=$(git rb undo 2>&1)
has "undo after fix" "with your changes staged again" "$out"
expect "undo: the commits as before" $before "$(git rev-parse HEAD)"
expect "undo: the changes staged" "M  validate.js" "$(git status --porcelain)"

# a clash: the conflict screen, and giving up stages the changes again
rb $DOWN $ENTER a y -- git rb fix
has "fix conflict screen" "Rebase paused at step 2 of" "$screen"
has "giving up" "Your changes are staged again" "$screen"
expect "given up: the commits as before" $before "$(git rev-parse HEAD)"
expect "given up: the changes staged" "M  validate.js" "$(git status --porcelain)"
git reset -q --hard

# git rb fix -a <commit>: no list, no terminal needed
print v4 > validate.js
out=$(git rb fix -a HEAD~2 </dev/null 2>&1)
has "fix -a <commit>" "Folded your staged changes into" "$out"
expect "fix -a folded it in" v4 "$(git show HEAD~2:validate.js)"
out=$(git rb fix </dev/null 2>&1)
has "nothing to fold" "nothing to fold in: you have no changes" "$out"
print v5 > validate.js
out=$(git rb fix </dev/null 2>&1)
has "nothing staged" "nothing staged: stage what to fold in (git hunks), or use git rb fix -a" "$out"
out=$(git rb fix -a main </dev/null 2>&1)
has "not the branch's own" "isn't one of login-form's own commits" "$out"
git reset -q --hard

# a rebase that can't start: nothing folded in, and no fixup! left behind
before=$(git rev-parse HEAD)
print v6 > validate.js; git add validate.js; print dirty > test.js
out=$(git -c rebase.autoStash=false rb fix HEAD~2 </dev/null 2>&1)
has "fix: rebase didn't start" "the rebase didn't start, so nothing was folded in" "$out"
hasnt_ok=${out//*Folded your staged changes*/yes}
[[ $hasnt_ok == yes ]] && fail "fix: rebase didn't start" "said it folded the changes in: $out"
expect "fix: rebase didn't start, the commits as before" $before "$(git rev-parse HEAD)"
expect "fix: rebase didn't start, still staged" $' M test.js\nM  validate.js' "$(git status --porcelain)"
git reset -q --hard

# --- The default: git rebase -i opens the plan screen (sequence.editor) -----------------
# A stand-in for git's own editor, which records what it was given
print -r -- '#!/bin/sh
cp "$1" "${0%/*}/editor-saw"' > $T/editor; chmod +x $T/editor
saw() { command cat $T/editor-saw 2>/dev/null; command rm -f $T/editor-saw; }

repo default
before=$(git rev-parse HEAD)
rb q -- git rebase -i main
has "git rebase -i: header" "Rebase login-form onto main" "$screen"
has "git rebase -i: predicts the conflict" "⚠ stops" "$screen"
has "git rebase -i: q cancels" "Rebase cancelled: nothing changed." "$screen"
expect "cancelling leaves the branch alone" $before "$(git rev-parse HEAD)"
[[ -d .git/rebase-merge ]] && fail "cancel" "a rebase is still under way"

# tidying with plain git: drop debug prints
rb $DOWN $DOWN $DOWN d $ENTER -- git rebase -i HEAD~5
has "git rebase -i HEAD~5: tidy header" "Tidy login-form" "$screen"
expect "git rebase -i follows the plan" $'Add the login form\nValidate the email field\nwip\nAdd tests for the form' "$(subjects)"

# --autosquash: git's own fold shows as one
print 'function submit() { check(); ok() }' > form.js; git commit -qam 'fixup! Add the login form'
rb $ENTER -- git rebase -i --autosquash HEAD~5
has "git's fixup shows as a fold" "↳ fold" "$screen"
expect "and is folded" $'Add the login form\nValidate the email field\nwip\nAdd tests for the form' "$(subjects)"

# e: the plan so far, as text in git's own editor
second=$(git rev-parse HEAD~1)   # the second of the three
GIT_EDITOR=$T/editor rb $DOWN d e -- git rebase -i HEAD~3
out=$(saw)
[[ $out == *"drop $second"* ]] || fail "e" "git's editor didn't get the plan with the drop: $out"

# what it can't show goes to git's own editor
repo fallback
GIT_EDITOR=$T/editor rb -- git rebase -i --exec true main
has "--exec opens git's editor" "exec true" "$(saw)"
git rebase --abort 2>/dev/null
GIT_EDITOR=$T/editor git rebase -i HEAD~2 </dev/null >/dev/null 2>&1
has "no terminal: git's editor" "pick" "$(saw)"

# part-way: git rebase --edit-todo shows the rest
repo midway
rb s $ENTER -- git rb -i
rb $DOWN d $ENTER -- git rebase --edit-todo
has "--edit-todo header" "Rest of the rebase of login-form" "$screen"
git rebase --continue >/dev/null 2>&1
expect "--edit-todo follows the plan" $'Add the login form\nValidate the email field\ndebug prints\nAdd tests for the form' "$(subjects)"
repo midway-keep
rb s $ENTER -- git rb -i
rb $DOWN d q -- git rebase --edit-todo
has "--edit-todo q keeps the rest" "The rest of the rebase is as it was." "$screen"
git rebase --continue >/dev/null 2>&1
expect "and the rest ran as before" 5 "$(git rev-list --count main..)"

# --- NO_COLOR, and what it refuses ---------------------------------------------------------
repo plain
NO_COLOR=1 rb q -- git rb
[[ $raw == *$'\e['3[0-7]m* || $raw == *$'\e[90m'* ]] && fail "NO_COLOR" "the screen still has colors"
has "NO_COLOR keeps the symbols" "⚠ stops" "$screen"
out=$(git rb </dev/null 2>&1)
has "needs a terminal" "needs a terminal" "$out"
git switch -q main
out=$(git rb 2>&1 </dev/null)
has "on main itself" "you're on main itself" "$out"

(( failures == 0 ))
