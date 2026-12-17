# tests/bench.zsh -- how long the everyday things take, in milliseconds
#
#   zsh -i tests/bench.zsh
#
# Runs in your own shell setup (-i loads zshrc) and only reads: nothing is
# changed. Each line is an average over several runs; numbers vary a little
# from run to run, so compare a few runs before and after a change.

zmodload zsh/datetime
REPO=${${(%):-%x}:A:h:h}
cd $REPO || exit 1

bench() {   # bench <label> <runs> <command>
  local label=$1 cmd=$3; integer runs=$2
  eval "$cmd" >/dev/null 2>&1 </dev/null      # warm up (file caches, first-run work)
  float t0=$EPOCHREALTIME
  repeat $runs; do eval "$cmd" >/dev/null 2>&1 </dev/null; done
  printf '%8.2f ms  %s\n' $(( (EPOCHREALTIME - t0) * 1000 / runs )) "$label"
}

print -r -- "Shell"
bench "start a shell (zsh -i)"                 20 'zsh -i -c exit'
bench "start a bare shell (zsh -f), for scale" 20 'zsh -f -c exit'
bench "prompt in a git repo (before it shows)" 50 '_prompt_precmd; _prompt_extra'
bench "prompt outside a repo"                  50 'cd ~; _prompt_precmd; _prompt_extra; cd $REPO'

print -r -- $'\nTyping (the highlighter, per keystroke)'
BUFFER='git commit -m "fix the thing" && ls -la ~/Projects | grep -i foo; echo $HOME # done'
bench "an 80-character line"                   200 '_highlight_last=; _highlight_line'
bench "a redraw with no change (cursor moves)" 200 '_highlight_line'
BUFFER=${(l:5000::echo foo | grep bar ; :)}
bench "a 5,000-character paste"                10 '_highlight_last=; _highlight_line'

print -r -- $'\nPickers (10,000 lines, like a long Ctrl-R history)'
shown=(); for (( i = 1; i <= 10000; i++ )); do shown+=("git commit -m \"change $i\" -- src/file$i.zsh"); done
_pick_lines=() _pick_pool=() _pick_poolq=""
bench "get the lines ready (once per pick)"     10 '_pick_index'
bench "filter: a first letter"                  10 '_pick_poolq=; _pick_filter g'
bench "filter: a word"                          10 '_pick_poolq=; _pick_filter commit'
bench "filter: one more letter (narrows)"       10 '_pick_filter g; _pick_filter gi'
# A separate history in memory only (fc -p, no file), so yours isn't touched
fc -p; HISTSIZE=50000; for (( i = 1; i <= 20000; i++ )); do print -s "echo history line $(( i % 15000 ))"; done
bench "Ctrl-R's list from 20,000 history lines" 5 'cmds=("${(@u)${(@v)history}}")'
bench "emily's cheats (after the first time)"  50 '_emily_load'

print -r -- $'\nTools'
bench "vim (start and quit)"                   10 'vim -N -u $REPO/vimrc -i NONE -n -es -c "qa!"'
bench "cat zshrc (colored)"                    10 '_cat_render --paging=never $REPO/zshrc'
bench "cat a short file"                       10 '_cat_render --paging=never $REPO/themes/gruvbox.theme'
bench "ll"                                     20 'll'
bench "lt"                                     10 'lt'
bench "light or dark? (_theme_mode)"           50 '_theme_mode'
bench "dotfiles doctor"                         3 'dotfiles doctor'
