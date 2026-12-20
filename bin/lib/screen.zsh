# bin/lib/screen.zsh -- what the git screens (git rb, git resolve, git hunks,
# git sw, git stashes) share, so they look and behave alike. Sourced, not run.
#
# Every screen is laid out the same way, top to bottom:
#
#   header     what this is (bold), and its context on the right (dim)
#   ────
#   the list   one row per thing; the current row has the theme's
#              current-line bar and a bold ▌, as in pick
#   ────
#   detail     a few lines about the current row
#   ────
#   keys       "⏎ do it  q quit": keys bold, what they do dim
#   status     a question (yellow), a problem (red) or what's next (dim)
#
# Colors are the terminal's 16 ANSI colors, so the theme picks the shades,
# and each means one thing everywhere:
#
#   plain    your content (messages, file names)
#   dim      context: hashes, dates, key descriptions, things done
#   bold     where you are: names, the current step, keys
#   cyan     joins something (a fold, a file a commit touched)
#   blue     will change (a reword)
#   magenta  will pause for you (a stop)
#   red      lost or broken now (a drop, a conflict, removed lines)
#   yellow   coming, not yet happening (a predicted stop, a question)
#   green    done or added (resolved, staged, added lines)
#
# Every state also has a symbol or word (✔ ✘ ⚠ ● ○ ↳ ✎), so nothing depends
# on color; NO_COLOR, or output that isn't a terminal, turns colors off.
#
# Keys mean the same everywhere: ↑↓ (or Ctrl-P/N) move, Shift or Option with
# ↑↓ move a thing, ⏎ does the main action, q or Esc leaves, and a key that
# throws work away asks first (y to go ahead).

# (Callers set: emulate -L zsh; setopt extended_glob no_unset pipe_fail)

_e=""
# Lines and symbols are counted in characters, which needs a UTF-8 locale
[[ ${LC_ALL:-${LC_CTYPE:-${LANG-}}} == *(UTF-8|utf8)* ]] || export LC_CTYPE=en_US.UTF-8

ui_lib=${${(%):-%x}:A:h}
dotfiles=${ui_lib:h:h}
prog=${prog:-git}

die() { print -r -- "$prog: $*" >&2; exit 1; }

# --- Colors -----------------------------------------------------------------------------
if [[ -n ${NO_COLOR-} || ! -t 1 ]]; then
  R="" DIM="" B="" NB="" RED="" GRN="" YEL="" BLU="" MAG="" CYN="" FG="" STRIKE="" BAR=""
else
  R=$'\e[0m' DIM=$'\e[90m' B=$'\e[1m' NB=$'\e[22m' FG=$'\e[39m'
  RED=$'\e[31m' GRN=$'\e[32m' YEL=$'\e[33m' BLU=$'\e[34m' MAG=$'\e[35m' CYN=$'\e[36m'
  STRIKE=$'\e[9m'
  # The current row: the theme's current-line color, as in pick
  BAR=$'\e[48;2;52;61;70m'
  if [[ -r $dotfiles/functions.zsh ]]; then
    BAR=$(zsh -fc 'source "$1" && _theme_line_bg && print -rn -- $REPLY' _ $dotfiles/functions.zsh 2>/dev/null) \
      || BAR=$'\e[48;2;52;61;70m'
  fi
fi

# --- Measuring and cutting ----------------------------------------------------------------
# Visible width: characters, not counting color escapes
vis() { local s=${1//$'\e['[0-9;]#m}; REPLY=${#s}; }

# Cut a string with escapes to n visible columns, ending in … if cut
fit() {   # fit <text> <n> -> REPLY
  local s=$1 n=$2 out="" c
  local -i w=0
  while [[ -n $s ]] && (( w < n )); do
    if [[ $s == $'\e['* ]]; then
      c=${(M)s#$'\e['[0-9;]#[a-zA-Z]}; out+=$c; s=${s#$c}
    else
      out+=${s[1]}; s=${s[2,-1]}; (( w++ ))
    fi
  done
  [[ -n $s ]] && (( w >= n )) && out=${out[1,-2]}…
  REPLY=$out
}

cols=80 rows=24
size() {
  local s; s=$(stty size <&$tty 2>/dev/null) && rows=${s% *} cols=${s#* }
  (( rows > 0 )) || rows=${LINES:-24}; (( cols > 0 )) || cols=${COLUMNS:-80}
  (( cols < 40 )) && cols=40; (( rows < 12 )) && rows=12
}

# --- The terminal -------------------------------------------------------------------------
# ui_open <redraw function>: the alternate screen, keys one at a time;
# ui_close puts the terminal back. ui_cook/ui_raw step out and back in
# (for an editor or a prompt) without losing the screen's state.
tty=-1 stty_saved=""
ui_open() {
  exec {tty}<>/dev/tty || die "can't open the terminal"
  stty_saved=$(stty -g <&$tty)
  ui_redraw=$1
  ui_raw
  trap 'size; $ui_redraw' WINCH
  size
}
ui_raw()  { stty -echo -icanon -icrnl -isig min 1 time 0 <&$tty; print -n -u $tty $'\e[?1049h\e[?25l\e[H\e[2J'; }
ui_cook() { print -n -u $tty $'\e[?25h\e[?1049l'; stty "$stty_saved" <&$tty; }
ui_close() { trap - WINCH; ui_cook; }

# Read one key -> REPLY: up, down, move-up, move-down (Shift or Option with
# an arrow), left, right, enter, esc, space, tab, backspace, quit (Ctrl-C,
# Ctrl-G), or the character itself
ui_key() {
  local k k2 k3 k4
  read -rsk1 -u $tty k || { REPLY=quit; return 1; }
  case $k in
    $'\r') REPLY=enter ;;
    ' ') REPLY=space ;;
    $'\t') REPLY=tab ;;
    $'\x7f'|$'\b') REPLY=backspace ;;
    $'\x03'|$'\x07') REPLY=quit ;;
    $'\x10') REPLY=up ;;      # Ctrl-P
    $'\x0e') REPLY=down ;;    # Ctrl-N
    $'\e')
      k2="" k3="" k4=""
      read -rsk1 -t 0.03 -u $tty k2
      if [[ -z $k2 ]]; then REPLY=esc; return; fi
      if [[ $k2 == $'\e' ]]; then              # Option-arrow as Esc Esc [ A
        read -rsk1 -t 0.03 -u $tty k2; read -rsk1 -t 0.03 -u $tty k3
        case $k3 in A) REPLY=move-up ;; B) REPLY=move-down ;; *) REPLY="" ;; esac; return
      fi
      if [[ $k2 != '[' && $k2 != O ]]; then REPLY=""; return; fi
      read -rsk1 -t 0.03 -u $tty k3
      if [[ $k3 == 1 ]]; then                  # Esc [ 1 ; 2 A: Shift (2) or Option (3)
        read -rsk1 -t 0.03 -u $tty k4; read -rsk1 -t 0.03 -u $tty k4
        read -rsk1 -t 0.03 -u $tty k3
        case $k3 in A) REPLY=move-up ;; B) REPLY=move-down ;; *) REPLY="" ;; esac
      else
        case $k3 in A) REPLY=up ;; B) REPLY=down ;; C) REPLY=right ;; D) REPLY=left ;; *) REPLY="" ;; esac
      fi ;;
    *) REPLY=$k ;;
  esac
}

# --- Drawing --------------------------------------------------------------------------------
# Each adds to $screen; a screen starts with screen=$'\e[H' and ends with
# ui_show, which clears what's left below and draws it all at once.
ui_rule() { screen+=" ${DIM}${(l:cols-2::─:)_e}${R}"$'\e[K\n'; }

ui_header() {   # ui_header <title> <context>
  local w; vis "$1"; w=$(( cols - 2 - REPLY - ${#2} )); (( w < 1 )) && w=1
  fit " ${B}$1${NB}${(l:w:: :)_e}${DIM}$2" $(( cols - 1 ))
  screen+="${REPLY}${R}"$'\e[K\n'
  ui_rule
}

# One line, cut to fit
ui_line() { fit "$1" $(( cols - 1 )); screen+="${REPLY}${R}"$'\e[K\n'; }

# A list row: the text on the left, more on the right; the current one barred
ui_row() {   # ui_row <current: 1|0> <left> [<right>]
  local left=$2 right=${3-} rw w
  vis "$right"; rw=$REPLY
  fit "$left" $(( cols - 6 - rw - (rw ? 1 : 0) )); left=$REPLY
  vis "$left"; w=$(( cols - 4 - REPLY - rw )); (( w < 1 )) && w=1
  if (( $1 )); then
    screen+="${BAR} ${B}▌${NB} ${left}${R}${BAR}${(l:w:: :)_e}${right}${R}${BAR}"$'\e[K'"${R}"$'\n'
  else
    screen+="   ${left}${R}${(l:w:: :)_e}${right}${R}"$'\e[K\n'
  fi
}

# Keys: ui_keys "⏎" "fold in" "q" "quit" ...
ui_keys() {
  local out=""
  while (( $# >= 2 )); do out+="${B}$1${NB} ${DIM}$2${FG}  "; shift 2; done
  ui_line " ${out%  }"
}

# The last line: a question, a problem, or a hint
ui_status() {   # ui_status ask|note|hint|ok <text>
  case $1 in
    ask)  fit " ${YEL}$2" $(( cols - 1 )) ;;
    note) fit " ${RED}$2" $(( cols - 1 )) ;;
    ok)   fit " ${GRN}✔${FG} $2" $(( cols - 1 )) ;;
    *)    fit " ${DIM}$2" $(( cols - 1 )) ;;
  esac
  screen+="${REPLY}${R}"
}

ui_show() { print -rn -u $tty -- "$screen"$'\e[K\e[J'; }

# How many list rows fit, given the other lines a screen draws
ui_avail() { REPLY=$(( rows - $1 )); (( REPLY < 3 )) && REPLY=3; }

# Keep the current row on screen: ui_scroll <cur> <top> <rows> -> REPLY (new top)
ui_scroll() {
  local cur=$1 top=$2 n=$3
  (( cur < top )) && top=$cur
  (( cur >= top + n )) && top=$(( cur - n + 1 ))
  (( top < 1 )) && top=1
  REPLY=$top
}

# A line of text from the bottom of the screen: ui_prompt <label> <var>
ui_prompt() {
  print -n -u $tty $'\e[?25h'"\e[$rows;1H\e[2K"
  stty "$stty_saved" <&$tty
  zmodload zsh/zle 2>/dev/null
  bindkey -e   # emacs-style editing (Ctrl-U clears it), whatever $VISUAL says
  local ok=0
  vared -p " ${B}$1${NB} " $2 <&$tty >&$tty 2>&1 && ok=1
  stty -echo -icanon -icrnl -isig min 1 time 0 <&$tty
  print -n -u $tty $'\e[?25l'
  (( ok ))
}

# --- git ------------------------------------------------------------------------------------------
git rev-parse --git-dir >/dev/null 2>&1 || die "not in a git repository"
gitdir=$(git rev-parse --absolute-git-dir)
branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null)

# git's own editor
text_editor() { eval "$(git var GIT_EDITOR)" '"$1"'; }

# Open a file in git's editor, at a line matching a pattern in Vim or Neovim
edit_at() {   # edit_at <file> [<vim search>]
  local ed; ed=$(git var GIT_EDITOR)
  if [[ -n ${2-} && ${${(z)ed}[1]:t} == (vim|nvim|vi) ]]; then
    eval "$ed" '"+/$2"' '"$1"' </dev/tty >/dev/tty
  else
    eval "$ed" '"$1"' </dev/tty >/dev/tty
  fi
}

# The default branch, as git cleanup finds it -> default; its newest copy
# (origin's, if there is one) -> default_ref
find_default() {
  default=${$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)#origin/}
  [[ -n $default ]] || default=$(git config init.defaultBranch || print main)
  default_ref=$default
  git rev-parse --verify --quiet refs/remotes/origin/$default >/dev/null && default_ref=origin/$default
}

# Changed files with + and − counts, from git diff --numstat output on stdin
numstat() {   # ... | numstat -> REPLY
  local a d f out=""
  while IFS=$'\t' read -r a d f; do
    if [[ $a == - ]]; then out+="$f ${DIM}(binary)${FG}   "
    else out+="$f ${GRN}+$a${FG} ${RED}−$d${FG}   "; fi
  done
  REPLY=$out
}

# A diff line in color: + green, − red, the rest dim
diffline() {   # diffline <line> -> REPLY
  case $1 in
    '+'*) REPLY="${GRN}$1" ;;
    '-'*) REPLY="${RED}$1" ;;
    '@@'*) REPLY="${DIM}$1" ;;
    *) REPLY="${DIM}$1" ;;
  esac
}
