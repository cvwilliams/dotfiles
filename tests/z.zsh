# tests/z.zsh -- checks the `z` folder jumper in functions.zsh
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this), so visits are recorded in a
# throwaway database. Exits non-zero on any failure.

typeset -i failures=0
zmodload zsh/datetime
fail() { print -r -- "z ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
strip() { sed -E $'s/\x1b\\[[0-9;]*m//g'; }
# Set a folder's rank and last-visit age (seconds ago) directly in the database
setrank() {
  _z_load; _z_rank[$1]=$2; _z_time[$1]=$(( EPOCHSECONDS - $3 )); _z_save
}
# A folder's total rank (visits are appended, so add up its lines)
rank() { _z_load; print -r -- "${_z_rank[$1]}"; }

expect "database lives outside the repo" "$HOME/.local/state/zsh/z" "$Z_DATA"
# Start from an empty database of our own (other tests may have cd'd around)
Z_DATA=$HOME/.local/state/zsh/z-test
command rm -f $Z_DATA

D=$HOME/Projects
mkdir -p $D/dotfiles $D/dotfiles-old/src $D/work/proj-a $D/work/proj-b $D/Mixed/Case ~/Downloads

# --- Visits are recorded by any folder change ---------------------------------------
cd $D/dotfiles; cd $D/dotfiles; cd $D/dotfiles-old/src; cd ~
expect "visits counted" "2" "$(rank $D/dotfiles)"
expect "a cd only appends a line" "3" "$(command grep -c . $Z_DATA)"
expect "home isn't recorded" "" "$(command grep "^$HOME|" $Z_DATA)"
expect "database is private" "-rw-------" "$(zstat -L -s +mode -- $Z_DATA)"

# --- The last word must match the folder's own name -------------------------------------
for i in {1..5}; do cd $D/dotfiles-old/src; done; cd ~
z dot
expect "z dot picks the folder named dot*, not a more-visited folder inside one" "$D/dotfiles" "$PWD"

# --- Frecency: recent visits beat old ones ----------------------------------------------
setrank $D/work/proj-a 10 $(( 30 * 86400 ))   # visited a lot, a month ago: 10 x 0.25 = 2.5
setrank $D/work/proj-b 2 600                  # visited twice, 10 minutes ago: 2 x 4 = 8
cd ~; z proj
expect "recent beats frequent-but-old" "$D/work/proj-b" "$PWD"
# (jumping counted as a visit: proj-b is now 3 x 4 = 12)
setrank $D/work/proj-a 80 $(( 30 * 86400 ))   # 80 x 0.25 = 20 beats 12
cd ~; z proj
expect "frequent enough beats recent" "$D/work/proj-a" "$PWD"

# --- Several words, in order ---------------------------------------------------------------
cd ~; z work b
expect "several words" "$D/work/proj-b" "$PWD"

# --- Smart case ---------------------------------------------------------------------------
cd $D/Mixed/Case; cd ~
z case
expect "lowercase ignores case" "$D/Mixed/Case" "$PWD"
cd ~; z CASE 2>/dev/null
expect "an uppercase letter makes it case-sensitive" "$HOME" "$PWD"

# --- Paths, previous folder, no match --------------------------------------------------------
cd ~; z ~/Downloads
expect "a real path just cds" "$HOME/Downloads" "$PWD"
cd $D/dotfiles; cd ~; z -
expect "z - goes back" "$D/dotfiles" "$PWD"
cd ~; out=$(z nothing-like-this 2>&1); st=$?
[[ $st -ne 0 && $out == *"no folder matching"* ]] || fail "no match" "status $st, output: $out"

# --- Listing ------------------------------------------------------------------------------
out=$(z | strip)
[[ $out == *"~/Projects/dotfiles"* && $out == *"~/Projects/work/proj-a"* ]] || fail "z lists folders" "$out"
z >/dev/null   # (checked on its own: in a pipe, $? would be the last command's)
expect "listing succeeds (no red ✘ in the prompt)" 0 "$?"
z -l proj >/dev/null
expect "z -l with matches succeeds" 0 "$?"
z -l nothing-like-this 2>/dev/null
expect "z -l with no matches fails" 1 "$?"
out=$(Z_DATA=$HOME/empty-z-db z); st=$?
[[ $st == 0 && $out == *"no folders yet"* ]] || fail "empty history" "status $st, output: $out"
expect "z -l filters" "~/Projects/work/proj-a ~/Projects/work/proj-b" \
  "$(z -l proj | strip | awk '{print $2}' | sort | tr '\n' ' ' | sed 's/ $//')"

# --- Removing and forgetting ----------------------------------------------------------------
z -x $D/Mixed/Case
expect "z -x removes a folder" "" "$(command grep "^$D/Mixed/Case|" $Z_DATA)"
command rm -rf $D/dotfiles-old
cd ~; z src 2>/dev/null
expect "deleted folders aren't jumped to" "$HOME" "$PWD"
expect "...and are forgotten" "" "$(command grep "^$D/dotfiles-old/src|" $Z_DATA)"

# --- Aging: totals over Z_MAX_SCORE shrink every rank ---------------------------------------
setrank $D/work/proj-a 9000 60
cd $D/work/proj-b; cd ~; z -l >/dev/null   # reading applies aging and compacts
rank=$(rank $D/work/proj-a)
(( rank < 9000 )) || fail "aging" "proj-a rank is still $rank"
expect "running z compacts repeated visits to one line" "1" "$(command grep -c "^$D/work/proj-b|" $Z_DATA)"

# --- Importing past cd commands from history --------------------------------------------------
command rm -f $Z_DATA
print -r -- ": 1700000000:0;cd ~/Downloads"$'\n'": 1700000001:0;cd $D/work/proj-b"$'\n'": 1700000002:0;cd relative/ignored" > ~/hist-import
HISTFILE=~/hist-import z --import >/dev/null
expect "import adds absolute and ~ paths only" "2" "$(wc -l < $Z_DATA | tr -d ' ')"

# --- Tab completion offers ranked matches ------------------------------------------------------
expect "completion is registered" "_z_complete" "${_comps[z]}"

(( failures == 0 ))
