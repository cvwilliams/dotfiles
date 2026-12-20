# bin/lib/conflicts.zsh -- the conflict screen, for whatever stopped with
# conflicts: a rebase, merge, cherry-pick, revert or stash. Sourced after
# screen.zsh, by git rb and git resolve.
#
# It shows what's going on (a rebase's steps, or the commit or branch being
# brought in), each conflicted file and how far it's resolved, and the first
# conflict left, side by side under plain names: "main's version" and "This
# commit", never "ours" and "theirs" (which a rebase swaps). Keys settle it:
# ⏎ opens the file in your editor, m and y take one side, s skips the commit,
# a gives up (those two ask first), c adds the files and continues. It
# carries on to the next conflict, if there is one.

typeset -a c_files c_steps
typeset -A c_unmerged
c_kind="" c_quiet=0 c_cur=1 c_top=1 c_ask="" c_note="" c_title="" c_where=""
c_ours="" c_theirs="" c_mine="" c_yours="" c_other="" c_range="" c_cur_branch=""
c_step=0 c_total=0 c_tidy=0 c_label=""

# What stopped: rebase, merge, cherry-pick, revert, stash, other; "" if nothing has
conflict_kind() {   # -> REPLY
  REPLY=""
  if [[ -d $gitdir/rebase-merge || -d $gitdir/rebase-apply ]]; then REPLY=rebase
  elif [[ -f $gitdir/MERGE_HEAD ]]; then REPLY=merge
  elif [[ -f $gitdir/CHERRY_PICK_HEAD ]]; then REPLY=cherry-pick
  elif [[ -f $gitdir/REVERT_HEAD ]]; then REPLY=revert
  elif [[ -n $(git diff --name-only --diff-filter=U) ]]; then
    REPLY=other
    local f
    for f in ${(f)"$(git diff --name-only --diff-filter=U)"}; do
      [[ -f $f ]] && command grep -q '^>>>>>>> Stashed changes' -- $f 2>/dev/null && { REPLY=stash; break; }
    done
  fi
}
has_conflicts() { [[ -n $(git diff --name-only --diff-filter=U) ]]; }

# A commit as: <short>  "<subject>"
c_commit() { REPLY=$(git log -1 --format='%h  "%s"' $1 2>/dev/null); }

# Branch names for a commit, as plain as possible (main, not origin/main)
c_name() {   # c_name <commit> -> REPLY
  local n
  n=$(git name-rev --name-only --no-undefined --refs='refs/heads/*' --refs='refs/remotes/*' $1 2>/dev/null)
  n=${${n#remotes/}#origin/}
  [[ -z $n || $n == *[~^]* ]] && n=$(git rev-parse --short $1 2>/dev/null)
  REPLY=$n
}

# Who's who, and what to call things, for each kind
c_load_sides() {
  local rb onto orig base head
  c_cur_branch=${branch:-HEAD}
  c_tidy=0 c_range="" c_other=""
  case $c_kind in
    rebase)
      rb=$gitdir/rebase-merge; [[ -d $rb ]] || rb=$gitdir/rebase-apply
      onto=$(<$rb/onto 2>/dev/null) || onto=$(git rev-parse HEAD)
      c_cur_branch=${$(<$rb/head-name 2>/dev/null)#refs/heads/}
      orig=$(<$rb/orig-head 2>/dev/null) || orig=$onto
      base=$(git merge-base $onto $orig 2>/dev/null) || base=$onto
      c_name $onto; c_label=$REPLY
      [[ $base == $onto ]] && c_tidy=1
      if (( c_tidy )); then
        c_ours="Already there" c_mine="keep what's there" c_where="tidying $c_cur_branch"
      else
        c_ours="$c_label's version" c_mine="take $c_label's" c_where="$c_cur_branch onto $c_label"
        c_other=$c_label c_range=$base..$onto
      fi
      c_theirs="This commit" c_yours="take this commit's" ;;
    merge)
      head=$(<$gitdir/MERGE_HEAD)
      c_other=${${${(M)${"$(<$gitdir/MERGE_MSG)"%%$'\n'*}:#Merge*\'*\'*}#*\'}%%\'*}
      [[ -n $c_other ]] || { c_name $head; c_other=$REPLY; }
      base=$(git merge-base HEAD $head 2>/dev/null)
      [[ -n $base ]] && c_range=$base..$head
      c_ours="$c_cur_branch's version" c_mine="take $c_cur_branch's"
      c_theirs="$c_other's version" c_yours="take $c_other's"
      c_title="Merge paused" c_where="$c_other into $c_cur_branch"
      c_commit $head; c_steps=("${B}●${NB} Merging ${B}$c_other${NB} into ${B}$c_cur_branch${NB}") ;;
    cherry-pick)
      c_ours="$c_cur_branch's version" c_mine="take $c_cur_branch's"
      c_theirs="This commit" c_yours="take this commit's"
      c_title="Cherry-pick paused" c_where="onto $c_cur_branch"
      c_commit CHERRY_PICK_HEAD; c_steps=("${B}●${NB} Copying ${REPLY}") ;;
    revert)
      c_ours="$c_cur_branch's version" c_mine="keep $c_cur_branch's"
      c_theirs="Undoing it" c_yours="take the undo"
      c_title="Revert paused" c_where="on $c_cur_branch"
      c_commit REVERT_HEAD; c_steps=("${B}●${NB} Undoing ${REPLY}") ;;
    stash)
      c_ours="$c_cur_branch's version" c_mine="take $c_cur_branch's"
      c_theirs="The stash" c_yours="take the stash's"
      c_title="Stash applied, with conflicts" c_where="on $c_cur_branch"
      c_steps=("${B}●${NB} Bringing back a stash's changes") ;;
    *)
      c_ours="Your version" c_mine="take yours"
      c_theirs="The other version" c_yours="take the other"
      c_title="Conflicts" c_where="on $c_cur_branch"
      c_steps=("${B}●${NB} Files with conflicts") ;;
  esac
}

# A rebase's steps: done (✔), the one stopped on (●) and to come (○)
c_load_steps() {
  [[ $c_kind == rebase ]] || return 0
  local rb=$gitdir/rebase-merge f line a ndone=0 i s extra
  local -a acts hs subjects
  c_steps=() c_step=0 c_total=0
  [[ -d $rb ]] || { c_title="Rebase paused"; c_steps=("${B}●${NB} Rebasing $c_cur_branch"); return; }
  for f in done git-rebase-todo; do
    [[ -f $rb/$f ]] || continue
    for line in "${(@f)$(<$rb/$f)}"; do
      case $line in
        (pick|p|fixup|f|squash|s|edit|e|reword|r)' '*)
          a=${line%% *} line=${line#* }
          [[ $line == -* ]] && line=${line#* }   # fixup -C <commit>
          acts+=$a hs+=${line%% *}
          [[ $f == done ]] && (( ndone++ )) ;;
      esac
    done
  done
  subjects=(${(f)"$(git log --no-walk=unsorted --format='%h  %s' $hs 2>/dev/null)"})
  for (( i = 1; i <= ${#hs}; i++ )); do
    s=${subjects[i]-${hs[i]}} extra=""
    [[ ${acts[i]} == (fixup|f|squash|s) ]] && extra=" (folds into the one above)"
    if (( i < ndone )); then c_steps+="${GRN}✔${FG} ${DIM}${s}${extra}"
    elif (( i == ndone )); then c_steps+="${B}●${NB} ${DIM}${s%%  *}${FG}  ${B}${s#*  }${NB}${DIM}${extra}"
    else c_steps+="${DIM}○ ${s}${extra}"; fi
  done
  c_step=$ndone c_total=${#hs}
  c_title="Rebase paused at step $c_step of $c_total"
}

# The files: every one that conflicted here, and where it's at; remembered,
# so a resolved file stays listed until this step is done
c_store() { REPLY=$gitdir/git-resolve-files; }
c_load_files() {
  local key f store
  c_store; store=$REPLY
  case $c_kind in
    rebase) key=$(git rev-parse --verify --quiet REBASE_HEAD 2>/dev/null) ;;
    merge) key=$(<$gitdir/MERGE_HEAD) ;;
    cherry-pick) key=$(git rev-parse --verify --quiet CHERRY_PICK_HEAD 2>/dev/null) ;;
    revert) key=$(git rev-parse --verify --quiet REVERT_HEAD 2>/dev/null) ;;
    # nothing marks a stash's (or other) conflict apart from the next one,
    # so its list lasts only while the screen is open
    *) key="$c_kind $$" ;;
  esac
  local -a now seen
  now=(${(f)"$(git diff --name-only --diff-filter=U)"})
  if [[ -f $store && ${"$(<$store)"%%$'\n'*} == "$key" ]]; then
    seen=(${(f)"$(<$store)"}); seen=(${seen[2,-1]})
  else
    seen=(${(f)"$(git rerere status 2>/dev/null)"})   # rerere may have settled some
  fi
  seen=(${(u)seen} ${now})
  seen=(${(u)seen})
  print -rl -- "$key" $seen >| $store
  c_files=($seen) c_unmerged=()
  for f in $now; do c_unmerged[$f]=1; done
  (( c_cur > ${#c_files} )) && c_cur=${#c_files}
  (( c_cur < 1 )) && c_cur=1
}

# Conflicts left in a file (its <<<<<<< lines)
c_left() {   # c_left <file> -> REPLY
  REPLY=0
  [[ -f $1 ]] && REPLY=$(command grep -c '^<<<<<<< ' -- $1 2>/dev/null)
  REPLY=${REPLY:-0}
}
# Which sides still have the file (git's stages 2 and 3)
c_sides() {   # c_sides <file> -> REPLY: "23", "2", "3" or ""
  REPLY=""
  local l
  for l in ${(f)"$(git --literal-pathspecs ls-files -u -- $1)"}; do
    [[ $l == *' '2$'\t'* ]] && REPLY+=2
    [[ $l == *' '3$'\t'* ]] && REPLY+=3
  done
}
# Untouched: a conflict git couldn't mark (a binary file, or one set to
# merge=binary), still just as git left it, which is one side's version
c_untouched() {   # c_untouched <file>
  local f=$1 here ours theirs
  [[ -f $f ]] || return 1
  here=$(git --literal-pathspecs hash-object -- $f 2>/dev/null) || return 1
  ours=$(git rev-parse --verify --quiet ":2:$f" 2>/dev/null)
  theirs=$(git rev-parse --verify --quiet ":3:$f" 2>/dev/null)
  [[ $here == $ours && $ours != $theirs ]]
}
# Settled: no longer unmerged, or fixed with no conflicts left
c_settled() {   # c_settled <file>
  (( ! ${+c_unmerged[$1]} )) && return 0
  c_sides $1; [[ $REPLY == 23 ]] || return 1
  c_left $1; (( REPLY == 0 )) || return 1
  ! c_untouched $1
}
c_open() {   # files not settled -> reply
  reply=()
  local f; for f in $c_files; do c_settled $f || reply+=$f; done
}

c_draw() {
  local i f st right first last lw
  screen=$'\e[H'
  ui_header "$c_title" "$c_where"

  # what's going on: a rebase's steps (up to 5, around the current one)
  first=$(( c_step - 2 )); (( first < 1 )) && first=1
  last=$(( first + 4 )); (( last > ${#c_steps} )) && last=${#c_steps}
  (( last - first < 4 )) && { first=$(( last - 4 )); (( first < 1 )) && first=1; }
  for (( i = first; i <= last; i++ )); do ui_line "   ${c_steps[i]}"; done
  ui_rule

  # the files
  local -a fl
  ui_avail $(( 15 + (last - first + 1) )); local n=$REPLY
  ui_scroll $c_cur $c_top $n; c_top=$REPLY
  for (( i = c_top; i < c_top + n && i <= ${#c_files}; i++ )); do
    f=${c_files[i]}
    if (( ! ${+c_unmerged[$f]} )); then st="${GRN}✔${FG} $f" right="${DIM}resolved"
    else
      c_sides $f
      if [[ $REPLY != 23 ]]; then st="${RED}✘${FG} $f" right="${RED}deleted on one side"
      else
        c_left $f
        if (( REPLY == 0 )) && c_untouched $f; then st="${RED}✘${FG} $f" right="${RED}choose a side: m or y"
        elif (( REPLY == 0 )); then st="${GRN}✔${FG} $f" right="${DIM}fixed; added when you continue"
        else st="${RED}✘${FG} $f" right="${RED}$REPLY conflict${${REPLY:#1}:+s} left"; fi
      fi
    fi
    fit "$st" 40; st=$REPLY; vis "$st"
    ui_row $(( i == c_cur )) "${st}${(l:44-REPLY:: :)_e}${right}"
  done
  (( ${#c_files} > n )) && ui_line "   ${DIM}… ${#c_files} files in all"
  (( ${#c_files} )) || ui_line "   ${DIM}No conflicted files"
  ui_rule

  # the first conflict left in the current file, side by side
  f=${c_files[c_cur]-}
  local -a ours theirs
  if [[ -n $f ]] && (( ${+c_unmerged[$f]} )); then
    c_sides $f
    if [[ $REPLY == 3 ]]; then ours=("${DIM}deleted it")
    elif [[ $REPLY == 2 ]]; then theirs=("${DIM}deleted it")
    elif [[ -s $f ]] && ! command grep -Iq . -- $f 2>/dev/null; then
      ours=("${DIM}a binary file: take one side with m or y")
    else
      local l part=""
      for l in "${(@f)$(<$f)}"; do
        case $l in
          '<<<<<<< '*) [[ -z $part ]] && part=ours || break ;;
          '||||||| '*) [[ $part == ours ]] && part=base ;;
          '=======') [[ -n $part ]] && part=theirs ;;
          '>>>>>>> '*) [[ -n $part ]] && break ;;
          *) case $part in ours) ours+=$l ;; theirs) theirs+=$l ;; esac ;;
        esac
      done
    fi
  fi
  lw=$(( ${#c_ours} > ${#c_theirs} ? ${#c_ours} : ${#c_theirs} ))
  if [[ -z $f ]] || (( ! ${+c_unmerged[$f]} )); then
    ui_line " ${DIM}Nothing left to settle in ${f:-this step}"
  elif (( ! ${#ours} && ! ${#theirs} )) && c_untouched $f; then
    ui_line " ${DIM}Git couldn't mark this conflict in the file, which still holds ${FG}${c_ours}${DIM}: m keeps it, y takes ${c_theirs}"
  elif (( ! ${#ours} && ! ${#theirs} )); then
    ui_line " ${DIM}No conflict markers left: it's added when you continue"
  else
    (( ${#ours} )) || ours=("${DIM}(nothing)")
    (( ${#theirs} )) || theirs=("${DIM}(nothing)")
    local side label; local -a lines
    for side in ours theirs; do
      lines=("${(@P)side}"); label=$c_ours; [[ $side == theirs ]] && label=$c_theirs
      for (( i = 1; i <= 3 && i <= ${#lines}; i++ )); do
        if (( i == 1 )); then ui_line " ${B}${(r:lw:: :)label}${NB}  ${lines[i]}"
        else ui_line " ${(r:lw:: :)_e}  ${lines[i]}"; fi
      done
      (( ${#lines} > 3 )) && ui_line " ${(r:lw:: :)_e}  ${DIM}… $(( ${#lines} - 3 )) more lines"
    done
    if [[ -n $c_range ]]; then
      local by; by=$(git --literal-pathspecs log -1 --format=%s $c_range -- $f 2>/dev/null)
      [[ -n $by ]] && ui_line " ${DIM}$c_other changed it in \"$by\""
    fi
  fi
  ui_rule

  # keys, then continue (or a question, or a note)
  local -a keys=("⏎" edit m "$c_mine" y "$c_yours")
  [[ $c_kind == (rebase|cherry-pick|revert) ]] && keys+=(s "skip commit")
  [[ $c_kind == (rebase|merge|cherry-pick|revert) ]] && keys+=(a "give up")
  keys+=(q quit)
  ui_keys $keys
  c_open
  if [[ -n $c_ask ]]; then ui_status ask "$c_ask"
  elif [[ -n $c_note ]]; then ui_status note "$c_note"
  elif (( ${#reply} == 0 )); then ui_status ok "${B}c${NB} continue: everything's resolved"
  else
    local verb=are; (( ${#reply} == 1 )) && verb=is
    ui_status hint "c continue, once ${(j:, :)reply} $verb resolved"
  fi
  ui_show
}

# Take one side of the current file: its version, or its deletion
c_take() {   # c_take <2|3>
  local f=${c_files[c_cur]-} side=$1 how=--ours
  [[ $side == 3 ]] && how=--theirs
  [[ -n $f ]] || return
  if (( ! ${+c_unmerged[$f]} )); then c_note="$f is resolved already"; return; fi
  c_sides $f
  if [[ $REPLY == *$side* ]]; then
    git --literal-pathspecs checkout --quiet $how -- $f 2>/dev/null && git --literal-pathspecs add -- $f 2>/dev/null || c_note="Couldn't take that side of $f"
  else
    git --literal-pathspecs rm --quiet -- $f >/dev/null 2>&1 || c_note="Couldn't remove $f"
  fi
}

# Run git, keeping its words for when they're needed
c_git() {   # c_git <args> -> REPLY (its output); its exit status
  REPLY=$(GIT_EDITOR=true git -c advice.mergeConflict=false -c advice.resolveConflict=false "$@" 2>&1)
}

# Still under way?
c_going() {
  case $c_kind in
    rebase) [[ -d $gitdir/rebase-merge || -d $gitdir/rebase-apply ]] ;;
    merge) [[ -f $gitdir/MERGE_HEAD ]] ;;
    cherry-pick) [[ -f $gitdir/CHERRY_PICK_HEAD || -d $gitdir/sequencer ]] ;;
    revert) [[ -f $gitdir/REVERT_HEAD || -d $gitdir/sequencer ]] ;;
    *) has_conflicts ;;
  esac
}

# Settle what's resolved and go on
c_continue() {   # -> REPLY (git's words)
  local f
  for f in $c_files; do (( ${+c_unmerged[$f]} )) && git --literal-pathspecs add -- $f; done
  # a copied or undone commit that now changes nothing can't be committed
  if [[ $c_kind == (cherry-pick|revert) ]] && git diff --cached --quiet HEAD 2>/dev/null; then
    c_note="Resolved like that, the commit changes nothing, so there's nothing to commit: s skips it"
    return 3
  fi
  case $c_kind in
    rebase) c_git rebase --continue ;;
    merge) c_git commit --no-edit ;;
    cherry-pick) c_git cherry-pick --continue ;;
    revert) c_git revert --continue ;;
    *) # a stash (or the like) has nothing to continue: just leave its
       # changes in the files, unstaged, as a stash normally does
       REPLY=""; git --literal-pathspecs restore --staged -- $c_files 2>/dev/null ;;
  esac
}

# Summary without the screen (no terminal, or after quitting)
c_summary() {
  local -a files; files=(${(f)"$(git diff --name-only --diff-filter=U)"})
  local cmd="git $c_kind --continue"
  [[ $c_kind == merge ]] && cmd="git commit"
  [[ $c_kind == (stash|other) ]] && cmd="nothing more (git add marks them fixed)"
  print -r -- "${B}${c_title}${NB}${R} ${DIM}(${c_where})${R}"
  if (( ${#files} )); then
    print -r -- "  ${RED}✘${FG} conflicts in: ${(j:, :)files}"
    print -r -- "  ${DIM}Fix them, git add them, then: $cmd${R}"
  else
    print -r -- "  ${GRN}✔${FG} conflicts resolved: $cmd"
  fi
  [[ $c_kind == stash ]] && print -r -- "  ${DIM}git keeps a stash that hit a conflict: git stashes can drop it${R}"
  [[ $c_kind == (rebase|merge|cherry-pick|revert) ]] && \
    print -r -- "  ${DIM}To give up and go back to how it was: git $c_kind --abort${R}"
  return 0
}

# The screen; returns 0 once it's finished, 1 if it's still under way, 2 given up
conflict_screen() {
  conflict_kind; c_kind=$REPLY
  [[ -n $c_kind ]] || { print -r -- "Nothing to resolve: no merge, rebase or other conflict is under way."; return 0; }
  c_load_sides; c_load_steps; c_load_files
  [[ -t 0 && -t 1 ]] || { c_summary; return 1; }
  local f result=1 out="" ask op
  case $c_kind in rebase) op=rebase ;; merge) op=merge ;; cherry-pick) op=cherry-pick ;; revert) op=revert ;; *) op="" ;; esac
  ui_open c_draw
  {
    while :; do
      c_draw
      ui_key || break
      if [[ -n $c_ask ]]; then
        ask=$c_ask; c_ask=""
        [[ $REPLY == y ]] || continue
        if [[ $ask == Skip* ]]; then c_git $op --skip; out=$REPLY
        else
          c_git $op --abort; out=$REPLY
          c_going || { result=2; break; }
          c_note="Couldn't give up: ${${(f)out}[1]-}"; continue
        fi
      else
        c_note=""
        case $REPLY in
          q|esc|quit) break ;;
          up) (( c_cur > 1 )) && (( c_cur-- )); continue ;;
          down) (( c_cur < ${#c_files} )) && (( c_cur++ )); continue ;;
          enter)
            f=${c_files[c_cur]-}
            [[ -n $f && -f $f ]] || { c_note="There's no file to open: take a side with m or y"; continue; }
            ui_cook; edit_at $f '^\<\<\<\<\<\<\<'; ui_raw
            c_load_files; continue ;;
          m) c_take 2; c_load_files; continue ;;
          y) c_take 3; c_load_files; continue ;;
          s) [[ $c_kind == (rebase|cherry-pick|revert) ]] && c_ask="Skip this commit, leaving out its changes? y to skip, any other key to stay"; continue ;;
          a)
            if [[ -n $op ]]; then c_ask="Give up the $op and put $c_cur_branch back as it was? y to give up, any other key to stay"
            else c_note="Nothing to give up: the stash is still there (git stashes)"; fi
            continue ;;
          c)
            c_open
            if (( ${#reply} )); then c_note="Still to resolve: ${(j:, :)reply}"; continue; fi
            c_continue; (( $? == 3 )) && continue
            out=$REPLY ;;
          *) continue ;;
        esac
      fi
      # after continue or skip: finished, another conflict, or a stop
      c_going || { result=0; break; }
      if has_conflicts; then
        c_cur=1 c_top=1; c_load_steps; c_load_files; continue
      fi
      break
    done
  } always {
    ui_close
  }
  c_store; [[ $result != 1 ]] && command rm -f $REPLY
  case $result in
    0) if (( ! c_quiet )); then
         case $c_kind in
           rebase) print -r -- "${GRN}✔${FG} ${B}Rebased ${c_cur_branch}${NB}${R}"
                   print -r -- "  ${DIM}git rb undo puts it back as it was${R}" ;;
           merge) print -r -- "${GRN}✔${FG} ${B}Merged ${c_other} into ${c_cur_branch}${NB}${R}" ;;
           cherry-pick) print -r -- "${GRN}✔${FG} ${B}Copied the commit onto ${c_cur_branch}${NB}${R}" ;;
           revert) print -r -- "${GRN}✔${FG} ${B}Undid the commit on ${c_cur_branch}${NB}${R}" ;;
           *) print -r -- "${GRN}✔${FG} ${B}The changes are in your files${NB}${R}"
              [[ $c_kind == stash ]] && print -r -- "  ${DIM}git keeps a stash that hit a conflict: git stashes can drop it${R}" ;;
         esac
       fi ;;
    2) print -r -- "${GRN}✔${FG} Gave up the $op: ${B}${c_cur_branch}${NB} is back as it was${R}" ;;
    *) [[ -n $out ]] && print -r -- "$out" | command tail -5
       if c_going; then
         if [[ $c_kind == rebase ]] && (( ${+functions[paused]} )); then paused
         else conflict_kind; c_kind=${REPLY:-$c_kind}; c_summary; fi
         has_conflicts && print -r -- "  ${DIM}Run git resolve (or git rb) again to come back to this screen${R}"
       fi ;;
  esac
  return $result
}
