# functions.zsh -- shell functions, loaded by zshrc
# Personal or machine-specific functions go in ~/.zshrc.local instead.

# The dotfiles repo (this file's folder), for functions that use files in it
typeset -g _DOTFILES_DIR=${${(%):-%x}:A:h}

# ==============================================================================
# NAVIGATION
# ==============================================================================

# mkcd <dir> -- create a folder (and parents) and cd into it
mkcd() {
  [[ -n "$1" ]] || { echo "usage: mkcd <dir>" >&2; return 1; }
  mkdir -p -- "$1" && cd -- "$1"
}

# up [n] -- go up n folders (default 1): up 3 = cd ../../..
up() {
  local n=${1:-1}
  [[ "$n" == <-> && "$n" -gt 0 ]] || { echo "usage: up [number]" >&2; return 1; }
  cd "$(printf '../%.0s' {1..$n})"
}

# cdf -- cd to the folder open in the frontmost Finder window
# (macOS may ask once to let your terminal control Finder)
cdf() {
  local dir
  dir="$(osascript -e 'tell application "Finder" to if (count of Finder windows) > 0 then POSIX path of (target of front Finder window as alias)' 2>/dev/null)"
  [[ -n "$dir" ]] || { echo "cdf: no Finder window open" >&2; return 1; }
  cd -- "$dir"
}

# ==============================================================================
# FILES
# ==============================================================================

# ff <text> -- find files whose name contains <text> (case-insensitive), skipping .git
ff() {
  [[ -n "$1" ]] || { echo "usage: ff <part of a file name>" >&2; return 1; }
  find . -iname "*$1*" -not -path '*/.git/*' 2>/dev/null
}

# bak <file> -- make a timestamped copy next to the original
bak() {
  [[ -e "$1" ]] || { echo "usage: bak <file or folder>" >&2; return 1; }
  local copy="${1%/}.bak-$(date +%Y%m%d-%H%M%S)"
  command cp -R -- "${1%/}" "$copy" && echo "$copy"
}

# ql <file...> -- preview files with Quick Look (Esc or Space to close)
ql() {
  [[ $# -gt 0 ]] || { echo "usage: ql <file>..." >&2; return 1; }
  qlmanage -p "$@" >/dev/null 2>&1
}

# ==============================================================================
# DEVELOPMENT
# ==============================================================================

# gclone <url> [dir] -- git clone, then cd into the new folder
gclone() {
  [[ -n "$1" ]] || { echo "usage: gclone <url> [dir]" >&2; return 1; }
  local dir="${2:-${${1%/}:t}}"
  dir="${dir%.git}"
  git clone -- "$1" "$dir" && cd -- "$dir"
}

# serve [port] -- share the current folder at http://localhost:<port> (default 8000)
# Bound to 127.0.0.1, so only this Mac can reach it
serve() {
  local port=${1:-8000}
  echo "Serving $PWD at http://localhost:$port  (Ctrl-C to stop)"
  python3 -m http.server "$port" --bind 127.0.0.1
}

# port <number> -- show what's listening on a TCP port
port() {
  [[ "$1" == <-> ]] || { echo "usage: port <number>" >&2; return 1; }
  lsof -nP -iTCP:"$1" -sTCP:LISTEN || echo "Nothing is listening on port $1"
}

# localip -- this Mac's IP address on the local network (Wi-Fi or Ethernet)
localip() {
  local iface ip
  for iface in en0 en1 en2; do
    ip="$(ipconfig getifaddr "$iface" 2>/dev/null)" && { echo "$ip"; return; }
  done
  echo "localip: not connected to a network" >&2
  return 1
}

# ==============================================================================
# CAT: bat-style viewing in the terminal, from what macOS already has
# ==============================================================================
# In a terminal, `cat file` shows the file with syntax colors (from Vim, in your
# vimrc's light/dark colors), a header, line numbers, git change markers, and
# paging through less when it's longer than the screen. Pipes, redirects,
# `cat` with no files, and cat's own options (-n, -v, ...) use the real cat,
# so scripts and `cat a b > c` behave exactly as before. `cat --help` lists
# the extra options.

# Files bigger than this are shown without syntax colors, which take a moment
: ${CAT_HIGHLIGHT_MAX_BYTES:=524288}

cat() {
  if [[ ! -t 1 || $# -eq 0 ]]; then command cat "$@"; return; fi
  local arg
  for arg in "$@"; do
    [[ $arg == -- ]] && break
    [[ $arg == -[benstuvl]* ]] && { command cat "$@"; return; }   # cat's own options
  done
  _cat_render "$@"
}

_cat_help() {
  print -r -- "cat [options] [file...]   (bat-style when the output is a terminal)

  -p, --plain               colors only: no header, line numbers or git markers
  -A, --show-all            show tabs (→), spaces (·), line ends (␊) and control characters
  -r, --line-range A:B      only lines A to B (A: from A to the end, :B up to B, A just A)
  -H, --highlight-line N    highlight line N
      --language=NAME       color as NAME (any Vim syntax: json, sh, python, ...)
  -L, --list-languages      list the language names
      --paging=auto|always|never
                            page through less when longer than the screen (auto)
  -                         read standard input
  -h, --help                this help

Any of cat's own options (-n, -b, -s, -v, -e, -t, -u, -l) runs the normal cat.
To print a binary file or skip all of this: command cat file"
}

# A new empty temporary file -> REPLY. Made with builtins (no mktemp to
# start), and opened with O_EXCL so it can't be a file or link already there.
_cat_tmpfile() {
  local fd
  REPLY=${TMPDIR:-/tmp}/cat.$$.$RANDOM$RANDOM
  sysopen -w -o excl,creat -m 600 -u fd -- $REPLY 2>/dev/null || return 1
  exec {fd}>&-
}

# Colored lines of a file, one per line, via Vim (empty output if it fails)
_cat_highlight() {   # _cat_highlight <file> [language]
  local tmp lang=${2//[^A-Za-z0-9_+-]/}
  _cat_tmpfile || return 1; tmp=$REPLY
  vim -N -u "$_DOTFILES_DIR/vimrc" -i NONE -n -es \
      ${lang:+-c "set filetype=$lang"} \
      -S "$_DOTFILES_DIR/vim/cat-highlight.vim" \
      -c "call g:CatHighlight('$tmp')" -c 'qa!' -- "$1" </dev/null >/dev/null 2>&1
  [[ -s $tmp ]] && print -r -- "$(<$tmp)"
  zf_rm -f -- "$tmp"
}

# Does a file look binary? Like git and less: a zero byte in its first 8 KB.
# Text in UTF-16 has zero bytes too, so `file` gets the final word on those.
_cat_is_binary() {
  local fd chunk=""
  sysopen -r -u fd -- "$1" 2>/dev/null || return 1
  sysread -i $fd -s 8192 chunk 2>/dev/null
  exec {fd}<&-
  [[ $chunk == *$'\0'* ]] || return 1
  [[ "$(file --brief --mime-encoding -- "$1")" == binary ]]
}

_cat_render() {
  local plain=0 showall=0 paging=auto range="" lang="" f
  local -i hl=0 st=0
  local -a files
  while (( $# )); do
    case $1 in
      -p|--plain)          plain=1 ;;
      -A|--show-all)       showall=1 ;;
      --paging=*)          paging=${1#*=} ;;
      -r|--line-range)     range=$2; shift ;;
      --line-range=*)      range=${1#*=} ;;
      -H|--highlight-line) hl=$2; shift ;;
      --highlight-line=*)  hl=${1#*=} ;;
      --language=*)        lang=${1#*=} ;;
      -L|--list-languages)   # Vim's syntax files are the languages it can color
        local -a langs=(/usr/share/vim/vim*/syntax/*.vim(N:t:r) ~/.vim/syntax/*.vim(N:t:r))
        print -l -- ${(ou)langs}
        return ;;
      -h|--help)           _cat_help; return ;;
      --)                  shift; files+=("$@"); break ;;
      -)                   files+=(-) ;;
      -*)                  print -u2 "cat: unknown option $1 (see cat --help)"; return 2 ;;
      *)                   files+=("$1") ;;
    esac
    shift
  done
  (( ${#files} )) || files=(-)

  # Line range A:B (either side may be empty; a single number is just that line)
  local -i from=1 to=0
  if [[ -n $range ]]; then
    if [[ $range == *:* ]]; then
      from=${${range%%:*}:-1}; to=${${range#*:}:-0}
    else
      from=$range; to=$range
    fi
  fi

  local -i width=${COLUMNS:-80} numw=4
  (( width > 20 )) || width=80
  local dim=$'\e[90m' reset=$'\e[0m' hlbg=""
  if (( hl )); then _theme_line_bg; hlbg=$REPLY; fi   # the theme's current-line color

  local out="" name src tmp="" left right rule_top rule_mid rule_end
  local -a info
  local -i size
  for f in $files; do
    name=$f
    if [[ $f == - ]]; then
      _cat_tmpfile || return 1; tmp=$REPLY
      command cat >| "$tmp"
      src=$tmp name=STDIN
    elif [[ -d $f ]]; then
      out+=$'\e[1m'"$f"$'\e[0m is a folder:\n'"$(CLICOLOR_FORCE=1 ls -G -- "$f")"$'\n'
      continue
    elif [[ ! -e $f ]]; then
      print -u2 -r -- "cat: $f: No such file or directory"; st=1
      continue
    else
      src=$f
    fi

    # Rules are repeated with printf, which counts characters correctly in any locale
    printf -v left '─%.0s' {1..$((numw + 3))}; printf -v right '─%.0s' {1..$((width - numw - 4))}
    rule_top="${dim}${left}┬${right}${reset}"
    rule_mid="${dim}${left}┼${right}${reset}"
    rule_end="${dim}${left}┴${right}${reset}"
    (( plain )) || out+="$rule_top"$'\n'"${dim}${(l:numw+3:: :)}│${reset} File: "$'\e[1m'"${name}${reset}"$'\n'"$rule_mid"$'\n'

    if [[ ! -s $src ]]; then
      (( plain )) || out+="${dim}${(l:numw+3:: :)}│${reset} <EMPTY>"$'\n'
    elif _cat_is_binary "$src"; then
      zstat -A info +size -- "$src"; size=$info[1]
      out+="${(l:numw+3:: :)}"$'\e[33m'"<binary: $(file --brief -- "$src"), $size bytes; not printed>${reset}"$'\n'
    else
      # Git change markers come from `git diff`, started now so it runs while
      # Vim colors the file (a process substitution runs in the background)
      local diff_fd=""
      if (( ! plain )) && [[ -z $tmp || $src != $tmp ]]; then
        exec {diff_fd}< <(git -C "${src:h}" diff --no-color --no-ext-diff -U0 -- "${src:t}" 2>/dev/null)
      fi
      zstat -A info +size -- "$src"; size=$info[1]

      # The text, one array element per line (keeping blank and final lines).
      # Read whole with sysread and split once: reading line by line took
      # 10 ms for a 700-line file. A last newline ends the last line rather
      # than starting an empty one.
      local -a lines shown
      local data="" chunk="" rfd
      if sysopen -r -u rfd -- "$src" 2>/dev/null; then
        while sysread -i $rfd -s 1048576 chunk; do data+=$chunk; done
        exec {rfd}<&-
      fi
      lines=("${(@ps:\n:)data}")
      [[ $data == *$'\n' ]] && lines[-1]=()

      if (( showall )); then
        shown=("${(@f)$(command cat -v -- "$src" \
          | sed -e 's/ /·/g' -e $'s/\t/→   /g' -e 's/\^M$/␍/' -e 's/$/␊/')}")
      elif (( size <= CAT_HIGHLIGHT_MAX_BYTES )); then
        shown=("${(@f)$(_cat_highlight "$src" "$lang")}")
        (( ${#shown} == ${#lines} )) || shown=("${lines[@]}")   # fall back if Vim failed
      else
        shown=("${lines[@]}")
      fi

      # Git change markers: + added, ~ modified, _ lines deleted below this one
      local -A mark
      mark=()
      if [[ -n $diff_fd ]]; then
        local hunk diff=""
        local -i old new start i
        IFS= read -r -d '' -u $diff_fd diff
        exec {diff_fd}<&-
        for hunk in ${(f)diff}; do
          [[ $hunk =~ '^@@ -[0-9]+(,([0-9]+))? \+([0-9]+)(,([0-9]+))? @@' ]] || continue
          old=${match[2]:-1} start=${match[3]} new=${match[5]:-1}
          if (( old == 0 )); then
            for (( i = start; i < start + new; i++ )); do mark[$i]='+'; done
          elif (( new == 0 )); then
            mark[$(( start > 0 ? start : 1 ))]='_'
          else
            for (( i = start; i < start + new; i++ )); do mark[$i]='~'; done
          fi
        done
      fi

      local -i n
      local m mcolor body
      for (( n = from; n <= ${#shown} && (to == 0 || n <= to); n++ )); do
        body=${shown[n]}
        if (( n == hl )); then
          # Re-apply the background after each color reset inside the line, then
          # extend it to the right edge (\e[K)
          body="${hlbg}${body//$reset/$reset$hlbg}"$'\e[K'"${reset}"
        fi
        if (( plain )); then
          out+="$body"$'\n'
        else
          m=${mark[$n]:- }
          case $m in
            +) mcolor=$'\e[32m' ;; '~') mcolor=$'\e[33m' ;; _) mcolor=$'\e[31m' ;; *) mcolor="" ;;
          esac
          out+="${dim}${(l:numw:)n}${reset} ${mcolor}${m}${reset} ${dim}│${reset} ${body}"$'\n'
        fi
      done
    fi
    (( plain )) || out+="$rule_end"$'\n'
    [[ -n $tmp ]] && zf_rm -f -- "$tmp" && tmp=""
  done

  if [[ $paging == never ]] || [[ ! -t 1 && $paging != always ]]; then
    print -rn -- "$out"
  else
    print -rn -- "$out" | less -RFX
  fi
  return st
}

# vless <file>... or ... | vless -- page through text in Vim's built-in pager
# mode, with syntax colors (space/b to page, / to search, q to quit)
vless() {
  if (( $# == 0 )) && [[ -t 0 ]]; then
    print -u2 "usage: vless <file>...   or   some-command | vless"; return 1
  fi
  vim --cmd 'let no_plugin_maps = 1' -c 'runtime! macros/less.vim' -- "${@:--}"
}

# ==============================================================================
# LISTINGS: eza-style ll/la and a tree-style lt
# ==============================================================================
# ll (la with dotfiles) is a long listing with folders first, colored
# permissions, readable sizes, relative dates, a git status column and symlink
# targets. lt draws a tree that respects .gitignore. File details come from
# zsh's built-in zstat, so the only outside command is git, at most twice per
# listing. Piped output falls back to plain `ls -lh` (ll/la) or an uncolored
# tree (lt).

zmodload zsh/stat zsh/datetime 2>/dev/null

# Colors, empty when color is off ($color is set by the caller)
_ls_colors() {
  if (( color )); then
    c_reset=$'\e[0m' c_dim=$'\e[90m' c_bold=$'\e[1m' c_dir=$'\e[1;34m' c_link=$'\e[35m'
    c_exec=$'\e[32m' c_r=$'\e[33m' c_w=$'\e[31m' c_x=$'\e[32m' c_other=$'\e[33m'
    c_green=$'\e[32m' c_blue=$'\e[34m' c_yellow=$'\e[33m' c_red=$'\e[31m' c_cyan=$'\e[36m'
  else
    c_reset= c_dim= c_bold= c_dir= c_link= c_exec= c_r= c_w= c_x= c_other=
    c_green= c_blue= c_yellow= c_red= c_cyan=
  fi
}

# Git status for everything under a folder, in _ls_git (path -> XY) and
# _ls_gitdir (folder -> combined state of its contents), paths relative to it.
# Sets _ls_in_repo. One rev-parse and one status call.
_ls_git_load() {   # _ls_git_load <folder>
  typeset -gA _ls_git _ls_gitdir
  typeset -g _ls_in_repo=0
  _ls_git=() _ls_gitdir=()
  local prefix
  prefix=$(git -C "$1" rev-parse --show-prefix 2>/dev/null) || return 0
  _ls_in_repo=1
  # --untracked-files=normal reports untracked and ignored folders as one entry
  # (overriding status.showUntrackedFiles=all in the gitconfig)
  local -a items=("${(@0)$(git -C "$1" status --porcelain=v1 -z --ignored \
                           --untracked-files=normal 2>/dev/null)}")
  local -i i
  local item xy p d s x y
  for (( i = 1; i <= ${#items}; i++ )); do
    item=${items[i]}
    [[ -n $item ]] || continue
    xy=${item[1,2]} p=${item[4,-1]}
    [[ $xy == [RC]* ]] && (( i++ ))          # renames/copies are followed by the old path
    [[ $p == $prefix* ]] || continue
    p=${p#$prefix}
    _ls_git[$p]=$xy
    [[ $xy == '!!' ]] && continue            # ignored files don't change a folder's state
    d=${p%/}
    while [[ $d == */* ]]; do                # mark each parent folder as changed
      d=${d%/*}
      s=${_ls_gitdir[$d]:-'  '} x=${s[1]} y=${s[2]}
      [[ ${xy[1]} == [^\ ?] ]] && x=M
      [[ ${xy[2]} != ' ' ]] && y=M
      _ls_gitdir[$d]="$x$y"
    done
  done
}

# The two-letter git column for a path (relative to the loaded folder)
_ls_git_state() {  # _ls_git_state <path> <is-folder 0/1>
  local p=$1 xy=${_ls_git[$1]:-${_ls_git[$1/]}}
  if [[ -z $xy ]]; then                       # inside an untracked or ignored folder?
    local d=$p
    while [[ $d == */* ]]; do
      d=${d%/*}
      case ${_ls_git[$d/]} in '??') xy='??'; break ;; '!!') xy='!!'; break ;; esac
    done
  fi
  [[ -z $xy && $2 == 1 ]] && xy=${_ls_gitdir[$p]}
  local x=${xy[1]:- } y=${xy[2]:- }
  case $xy in
    '??') x=' ' y=N ;;
    '!!') x=' ' y=I ;;
  esac
  [[ $x == A ]] && x=N
  local out="" ch
  for ch in $x $y; do
    case $ch in
      ' ') out+="${c_dim}-${c_reset}" ;;
      N)   out+="${c_green}N${c_reset}" ;;
      M)   out+="${c_blue}M${c_reset}" ;;
      D)   out+="${c_red}D${c_reset}" ;;
      R|C) out+="${c_yellow}${ch}${c_reset}" ;;
      I)   out+="${c_dim}I${c_reset}" ;;
      *)   out+="${c_yellow}${ch}${c_reset}" ;;
    esac
  done
  REPLY=$out
}

# A name, colored like ls: bold blue folders (with /), magenta links (with
# their target), green executables
_ls_name() {       # _ls_name <path> <display name> <mode string>
  local mode=$3 target
  case ${mode[1]} in
    d) REPLY="${c_dir}$2/${c_reset}" ;;
    l) zstat -L -A target +link -- "$1" 2>/dev/null
       REPLY="${c_link}$2${c_reset} ${c_dim}→${c_reset} ${target[1]/#$HOME/~}" ;;
    *) if [[ ${mode[4]} == [xs] ]]; then REPLY="${c_exec}$2${c_reset}"; else REPLY=$2; fi ;;
  esac
}

# Readable size: 312, 2.1k, 14k, 1.3M (powers of 1000, as eza shows them)
_ls_size() {       # _ls_size <bytes>
  local -i b=$1
  local unit="" color=$c_green
  local -F v=$b
  if (( b >= 1000000000 )); then v=b/1e9 unit=G color=$c_red
  elif (( b >= 1000000 )); then v=b/1e6 unit=M color=$c_yellow
  elif (( b >= 1000 )); then v=b/1e3 unit=k
  fi
  if [[ -z $unit ]]; then REPLY=$b
  elif (( v < 9.95 )); then printf -v REPLY '%.1f%s' $v $unit
  else printf -v REPLY '%.0f%s' $v $unit; fi
  REPLY_COLOR=$color
}

# Relative date: just now, 5 minutes ago, 3 days ago, ... then a plain date
_ls_ago() {        # _ls_ago <mtime>
  local -i d=$(( EPOCHSECONDS - $1 )) n
  local unit
  if (( d < 0 || d >= 180 * 86400 )); then
    strftime -s REPLY '%e %b %Y' $1; REPLY=${REPLY# }; REPLY_COLOR=$c_dim; return
  fi
  if   (( d < 60 ));      then REPLY="just now"; REPLY_COLOR=$c_cyan; return
  elif (( d < 3600 ));    then n=d/60 unit=minute REPLY_COLOR=$c_cyan
  elif (( d < 86400 ));   then n=d/3600 unit=hour REPLY_COLOR=$c_cyan
  elif (( d < 7*86400 )); then n=d/86400 unit=day REPLY_COLOR=$c_blue
  elif (( d < 30*86400 )); then n=d/604800 unit=week REPLY_COLOR=$c_reset
  else n=d/2592000 unit=month REPLY_COLOR=$c_dim
  fi
  (( n == 1 )) && REPLY="1 $unit ago" || REPLY="$n ${unit}s ago"
}

# Permissions with each letter colored: r yellow, w red, x green, - dim
_ls_perms() {      # _ls_perms <mode string>
  local m=$1 out="" ch
  local -i i
  case ${m[1]} in
    d) out="${c_dir}d${c_reset}" ;;
    l) out="${c_link}l${c_reset}" ;;
    -) out="${c_dim}.${c_reset}" ;;
    *) out="${c_other}${m[1]}${c_reset}" ;;
  esac
  for (( i = 2; i <= 10; i++ )); do
    ch=${m[i]}
    case $ch in
      r) out+="${c_r}r${c_reset}" ;;
      w) out+="${c_w}w${c_reset}" ;;
      x|s|t) out+="${c_x}${ch}${c_reset}" ;;
      -) out+="${c_dim}-${c_reset}" ;;
      *) out+="${c_w}${ch}${c_reset}" ;;
    esac
  done
  REPLY=$out
}

ll() {
  if [[ ! -t 1 ]]; then command ls -lh "$@"; return; fi
  _ll_render "$@"
}

la() {
  if [[ ! -t 1 ]]; then command ls -lah "$@"; return; fi
  _ll_render -a "$@"
}

_ll_render() {
  local -i all=0 rev=0 hide_ignored=0 color=1 st=0
  local sortby=name
  local -a targets
  while (( $# )); do
    case $1 in
      -a|--all)       all=1 ;;
      -t)             sortby=time ;;
      -S)             sortby=size ;;
      -r|--reverse)   rev=1 ;;
      --git-ignore)   hide_ignored=1 ;;
      --color=never)  color=0 ;;
      --)             shift; targets+=("$@"); break ;;
      -*)             print -u2 "ll: unknown option $1 (options: -a -t -S -r --git-ignore)"; return 2 ;;
      *)              targets+=("$1") ;;
    esac
    shift
  done
  (( ${#targets} )) || targets=(.)
  local c_reset c_dim c_bold c_dir c_link c_exec c_r c_w c_x c_other c_green c_blue c_yellow c_red c_cyan
  _ls_colors

  # (all locals declared up front: re-declaring an existing one prints its value.
  # No $(...) in the per-file loop: each one starts a subshell, about 2 ms a file)
  local target base mode rel key line header
  local -i first=1 i k sw dw isd
  local -a paths names perms sizes scolors dates dcolors gits shown keys order modes
  local -A sti
  for target in $targets; do
    if [[ ! -e $target && ! -L $target ]]; then
      print -u2 -r -- "ll: $target: No such file or directory"; st=1; continue
    fi
    if [[ -d $target && ! -L $target ]]; then
      base=$target
      if (( all )); then paths=($target/*(DN)); else paths=($target/*(N)); fi
      names=(${paths:t})
      (( ${#targets} > 1 )) && { (( first )) || print; print -r -- "${c_bold}${target}:${c_reset}"; }
    else
      base=${target:h} paths=($target) names=($target)
    fi
    first=0
    _ls_git_load "$base"

    # Gather one row per entry
    perms=() sizes=() scolors=() dates=() dcolors=() gits=() shown=() keys=()
    for (( i = 1; i <= ${#paths}; i++ )); do
      zstat -L -H sti -- "${paths[i]}" 2>/dev/null || continue
      zstat -L -s -A modes +mode -- "${paths[i]}" 2>/dev/null; mode=${modes[1]}
      isd=0; [[ ${mode[1]} == d ]] && isd=1
      rel=${${paths[i]#$base/}#./}
      if (( _ls_in_repo )); then
        _ls_git_state "$rel" $isd
        (( hide_ignored )) && [[ $REPLY == *I* ]] && continue
        gits+=("$REPLY")
      fi
      _ls_perms "$mode"; perms+=("$REPLY")
      if [[ ${mode[1]} == [dl] ]]; then sizes+=("-"); scolors+=("$c_dim")
      else _ls_size ${sti[size]}; sizes+=("$REPLY"); scolors+=("$REPLY_COLOR"); fi
      _ls_ago ${sti[mtime]}; dates+=("$REPLY"); dcolors+=("$REPLY_COLOR")
      _ls_name "${paths[i]}" "${names[i]}" "$mode"; shown+=("$REPLY")
      case $sortby in
        name) keys+=("$(( 1 - isd ))${(L)names[i]}"$'\t'"${#shown}") ;;   # folders first
        time) keys+=("${(l:12::0:)$(( 99999999999 - sti[mtime] ))}"$'\t'"${#shown}") ;;
        size) # folders count as 0 so files come first
              local -i bytes=${sti[size]}
              [[ ${mode[1]} == d ]] && bytes=0
              keys+=("${(l:16::0:)$(( 999999999999999 - bytes ))}"$'\t'"${#shown}") ;;
      esac
    done

    # Column widths, then the header and rows in sorted order
    sw=4 dw=8
    for (( k = 1; k <= ${#sizes}; k++ )); do
      (( ${#sizes[k]} > sw )) && sw=${#sizes[k]}
      (( ${#dates[k]} > dw )) && dw=${#dates[k]}
    done
    header="Permissions ${(l:sw:)${:-Size}} ${(r:dw:)${:-Modified}}"
    (( _ls_in_repo )) && header+=" Git"
    print -r -- "${c_bold}${header} Name${c_reset}"
    order=(${(o)keys})
    (( rev )) && order=(${(Oa)order})
    for key in $order; do
      k=${key##*$'\t'}
      line="${perms[k]}  ${scolors[k]}${(l:sw:)sizes[k]}${c_reset} ${dcolors[k]}${(r:dw:)dates[k]}${c_reset}"
      (( _ls_in_repo )) && line+="  ${gits[k]}"
      print -r -- "$line ${shown[k]}"
    done
  done
  return st
}

lt() {
  if [[ -t 1 ]]; then _lt_render "$@" | less -RFX
  else _lt_render --color=never "$@"; fi
}

# The visible children of a folder, sorted folders first, in reply
_lt_children() {   # _lt_children <folder> <relative path> <depth>
  local dir=$1 rel=$2 p name r pat
  local -i depth=$3 skip ok has
  local -a items dirs files reply_saved
  if (( all )); then items=($dir/*(DN)); else items=($dir/*(N)); fi
  for p in $items; do
    name=${p:t}
    [[ $name == .git ]] && continue
    r=${rel:+$rel/}$name
    if (( _ls_in_repo && ! no_ignore )); then
      [[ ${_ls_git[$r]} == '!!' || ${_ls_git[$r/]} == '!!' ]] && continue
    fi
    if (( ${#ignore_pats} )); then
      skip=0
      for pat in $ignore_pats; do [[ $name == ${~pat} ]] && { skip=1; break; }; done
      (( skip )) && continue
    fi
    if [[ -d $p && ! -L $p ]]; then
      # With -P, keep a folder only if something inside it matches
      if (( ${#only_pats} )) && (( max_depth == 0 || depth < max_depth )); then
        reply_saved=("${reply[@]}")
        _lt_children "$p" "$r" $(( depth + 1 ))
        has=${#reply}
        reply=("${reply_saved[@]}")
        (( has )) || continue
      elif (( ${#only_pats} )); then
        continue
      fi
      dirs+=("$p")
    else
      (( dirs_only )) && continue
      if (( ${#only_pats} )); then
        ok=0
        for pat in $only_pats; do [[ $name == ${~pat} ]] && { ok=1; break; }; done
        (( ok )) || continue
      fi
      files+=("$p")
    fi
  done
  reply=(${(oi)dirs} ${(oi)files})
}

_lt_walk() {       # _lt_walk <folder> <relative path> <line prefix> <depth>
  local dir=$1 rel=$2 prefix=$3 p name r mode connector more size_txt git_txt s
  local -i depth=$4 i n isdir bytes
  local -a kids all_sizes modes
  local -A sti
  _lt_children "$dir" "$rel" $depth
  kids=("${reply[@]}")
  n=${#kids}
  for (( i = 1; i <= n; i++ )); do
    p=${kids[i]} name=${p:t} r=${rel:+$rel/}$name
    zstat -L -s -A modes +mode -- "$p" 2>/dev/null; mode=${modes[1]}
    isdir=0; [[ ${mode[1]} == d ]] && isdir=1
    if (( i == n )); then connector="└── " more="    "; else connector="├── " more="│   "; fi
    size_txt=""
    if (( show_size )); then
      bytes=0
      if (( isdir )); then
        all_sizes=()
        zstat -A all_sizes +size -- $p/**/*(.DN) 2>/dev/null
        for s in $all_sizes; do (( bytes += s )); done
      else
        zstat -L -H sti -- "$p" 2>/dev/null; bytes=${sti[size]}
      fi
      _ls_size $bytes
      size_txt="${c_dim}[${c_reset}${(l:4:)REPLY}${c_dim}]${c_reset}  "
    fi
    git_txt=""
    if (( _ls_in_repo )); then
      _ls_git_state "$r" $isdir
      [[ $REPLY == *[NMDRCIT]* ]] && git_txt=" $REPLY"
    fi
    _ls_name "$p" "$name" "$mode"
    print -r -- "${c_dim}${prefix}${connector}${c_reset}${size_txt}${REPLY}${git_txt}"
    if (( isdir )); then
      (( ndirs++ ))
      (( max_depth == 0 || depth < max_depth )) && _lt_walk "$p" "$r" "$prefix$more" $(( depth + 1 ))
    else
      (( nfiles++ ))
    fi
  done
}

_lt_render() {
  local -i all=0 dirs_only=0 show_size=0 no_ignore=0 max_depth=0 color=1 ndirs=0 nfiles=0
  local -a only_pats ignore_pats
  local root=""
  while (( $# )); do
    case $1 in
      -a|--all)        all=1 ;;
      -d|--dirs-only)  dirs_only=1 ;;
      -s|--size)       show_size=1 ;;
      -L|--level)      max_depth=$2; shift ;;
      -P|--pattern)    only_pats+=("$2"); shift ;;
      -I|--ignore)     ignore_pats+=("$2"); shift ;;
      --no-ignore)     no_ignore=1 ;;
      --color=never)   color=0 ;;
      --color=always)  color=1 ;;
      -h|--help)
        print -r -- "lt [options] [folder]   tree view, folders first, .gitignore respected

  -L, --level N       only N levels deep
  -a, --all           include dotfiles (.git is always skipped)
  -d, --dirs-only     folders only
  -s, --size          sizes ([2.1k]); folders show the total of their contents
  -P, --pattern GLOB  only files matching GLOB, and the folders that contain them
  -I, --ignore GLOB   skip names matching GLOB (repeatable)
      --no-ignore     include files that .gitignore excludes"
        return ;;
      --)              shift; root=$1; break ;;
      -*)              print -u2 "lt: unknown option $1 (see lt --help)"; return 2 ;;
      *)               root=$1 ;;
    esac
    shift
  done
  [[ -n $root ]] || root=.
  [[ -d $root ]] || { print -u2 -r -- "lt: $root: not a folder"; return 1; }
  local c_reset c_dim c_bold c_dir c_link c_exec c_r c_w c_x c_other c_green c_blue c_yellow c_red c_cyan
  _ls_colors
  _ls_git_load "$root"

  print -r -- "${c_dir}${root}${c_reset}"
  _lt_walk "$root" "" "" 1
  local summary
  (( ndirs == 1 )) && summary="1 directory" || summary="$ndirs directories"
  if (( ! dirs_only )); then
    (( nfiles == 1 )) && summary+=", 1 file" || summary+=", $nfiles files"
  fi
  print -r -- $'\n'"$summary"
}

# ==============================================================================
# Z: jump to folders you use often, from anywhere (like zoxide / z)
# ==============================================================================
# Every folder change (cd, .., up, z itself) is recorded in $Z_DATA, outside the
# repo. Folders are ranked by "frecency": visit count, weighted by how recently
# (x4 within the hour, x2 within the day, x0.5 within the week, x0.25 after).
# When the counts add up past Z_MAX_SCORE they're all scaled down, so folders
# you stop using fade out.
#
#   z dot          jump to the best folder matching "dot"
#   z proj dot     words must appear in that order; the last one should be in
#                  the folder's own name (so "dot" prefers .../dotfiles)
#   z              list your top folders     z -l word   list matches
#   z -            previous folder           z -x [dir]  forget a folder
#   z --import     seed from past `cd /path` commands in your shell history
#
# Lowercase words ignore case; any capital makes the match case-sensitive.
# `cd` itself is unchanged.

: ${Z_DATA:=${XDG_STATE_HOME:-$HOME/.local/state}/zsh/z}
: ${Z_MAX_SCORE:=9000}
zmodload zsh/datetime zsh/system zsh/mathfunc 2>/dev/null
# zsh's built-in mv/chmod/mkdir, under zf_ names only (the normal commands are
# untouched): this runs on every cd, so it avoids starting any process
zmodload -F zsh/files b:zf_mv b:zf_chmod b:zf_mkdir b:zf_rm 2>/dev/null
autoload -Uz add-zsh-hook

# The database is one "path|rank|time" line per entry. A cd only appends a
# "path|1|now" line, so it costs one small write; repeated paths are added up
# here, when z reads the file, and the file is compacted back to one line per
# folder (with aging applied) whenever it has grown.

# Read the database into _z_rank / _z_time (path -> value), adding up repeats.
# Sets _z_dirty when the file should be compacted.
_z_load() {
  typeset -gA _z_rank _z_time
  typeset -g _z_dirty=0
  _z_rank=() _z_time=()
  [[ -r $Z_DATA ]] || return 0
  local -a f=("${(@s:|:)${(@f)"$(<$Z_DATA)"}}")   # every field, three per line
  local -i i lines=0
  local p
  for (( i = 1; i + 2 <= ${#f}; i += 3 )); do
    p=${f[i]}
    [[ -n $p ]] || continue
    (( lines++ ))
    if (( ${+_z_rank[$p]} )); then
      _z_rank[$p]=$(( _z_rank[$p] + f[i+1] ))
      (( f[i+2] > _z_time[$p] )) && _z_time[$p]=${f[i+2]}
    else
      _z_rank[$p]=${f[i+1]} _z_time[$p]=${f[i+2]}
    fi
  done
  (( lines > ${#_z_rank} )) && _z_dirty=1
  # Aging: once the ranks add up past Z_MAX_SCORE, scale them all down
  local -F total=0 r
  for r in $_z_rank; do (( total += r )); done
  if (( total > Z_MAX_SCORE )); then
    for p in ${(k)_z_rank}; do
      r=$(( _z_rank[$p] * 0.99 ))
      if (( r < 1 )); then unset "_z_rank[${(b)p}]" "_z_time[${(b)p}]"
      else printf -v "_z_rank[$p]" '%.2f' $r; fi
    done
    _z_dirty=1
  fi
}

# Write it back atomically (temp file + rename), readable only by you
_z_save() {
  local tmp="$Z_DATA.$$" p
  local -a lines
  for p in ${(k)_z_rank}; do lines+=("$p|${_z_rank[$p]}|${_z_time[$p]}"); done
  print -rl -- $lines >| "$tmp" && zf_chmod 600 "$tmp" && zf_mv -f "$tmp" "$Z_DATA"
}

# Run a function while holding a lock, so two shells don't overwrite each other
_z_locked() {
  [[ -d ${Z_DATA:h} ]] || zf_mkdir -p "${Z_DATA:h}" 2>/dev/null
  local -i fd=-1
  zsystem flock -t 2 -f fd "$Z_DATA.lock" 2>/dev/null
  "$@"
  (( fd >= 0 )) && zsystem flock -u $fd 2>/dev/null
  return 0
}

# Compact the file to one line per folder (only when reading found repeats)
_z_compact_now() { _z_load; (( _z_dirty )) && _z_save; return 0; }

# chpwd hook: record the folder we just moved to (not home or /). Appending a
# short line is a single write, safe alongside other shells without a lock.
_z_add() {
  local dir=$PWD   # the path as you navigated it (symlinks kept, like zoxide)
  [[ $dir == $HOME || $dir == / || $dir == *$'\n'* || $dir == *'|'* ]] && return 0
  if [[ ! -e $Z_DATA ]]; then
    [[ -d ${Z_DATA:h} ]] || zf_mkdir -p "${Z_DATA:h}" 2>/dev/null
    : >> "$Z_DATA" && zf_chmod 600 "$Z_DATA"
  fi
  print -r -- "$dir|1|$EPOCHSECONDS" >> "$Z_DATA"
}
add-zsh-hook chpwd _z_add

_z_forget_now() {   # remove folders from the database
  local p
  _z_load
  for p in "$@"; do unset "_z_rank[${(b)p}]" "_z_time[${(b)p}]"; done
  _z_save
}

# Frecency score of a folder, scaled to an integer for sorting
_z_score() {
  local -i age=$(( EPOCHSECONDS - ${_z_time[$1]:-0} ))
  local -F w=0.25
  if   (( age < 3600 ));   then w=4
  elif (( age < 86400 ));  then w=2
  elif (( age < 604800 )); then w=0.5
  fi
  REPLY=$(( ${_z_rank[$1]} * w ))
}

# Folders matching the words, best first, in reply (missing folders are forgotten)
_z_matches() {
  setopt local_options extended_glob
  _z_load
  local -a strict loose gone
  local p flags="(#i)" pat last
  [[ "$*" == *[[:upper:]]* ]] && flags=""        # smart case
  if (( $# )); then
    pat="*${(j:*:)${(@b)@}}*"                     # words in order, glob characters escaped
    last="*${(b)${@[-1]}}*"
  else
    pat="*" last="*"
  fi
  for p in ${(k)_z_rank}; do
    [[ $p == ${~flags}${~pat} ]] || continue
    if [[ ! -d $p ]]; then gone+=("$p"); continue; fi
    _z_score "$p"
    if [[ ${p:t} == ${~flags}${~last} ]]; then strict+=("${(l:12::0:)$(( int(REPLY * 1000) ))} $p")
    else loose+=("${(l:12::0:)$(( int(REPLY * 1000) ))} $p"); fi
  done
  # Forget deleted folders, or at least compact the file if visits piled up
  if (( ${#gone} )); then _z_locked _z_forget_now "${gone[@]}"
  elif (( _z_dirty )); then _z_locked _z_compact_now; fi
  (( ${#strict} )) || strict=("${loose[@]}")
  reply=("${(@)${(@On)strict}#* }")
}

_z_list() {
  local p
  local -i n=0
  _z_matches "$@"
  if (( ! ${#reply} )); then
    if (( $# )); then
      print -u2 -r -- "z: no folder matching '$*'"; return 1
    fi
    print -r -- "z: no folders yet. They're added as you cd around (or run: z --import)"
    return 0
  fi
  for p in $reply; do
    _z_score "$p"
    printf '\e[90m%6.1f\e[0m  %s\n' $REPLY "${p/#$HOME/~}"
    (( ++n >= 20 && $# == 0 )) && break
  done
  return 0   # (the loop's last test would otherwise become the exit status)
}

_z_import_now() {   # add each existing absolute/~ folder from `cd` lines in history
  local line arg t
  local -i added=0
  _z_load
  while IFS= read -r line; do
    t=$EPOCHSECONDS
    if [[ $line == :\ <->:<->\;* ]]; then           # extended history: ": time:0;command"
      t=${${line#: }%%:*}; line=${line#*;}
    fi
    [[ $line == cd\ * ]] || continue
    arg=${${line#cd }%% *}
    arg=${~arg/#\~/$HOME}
    [[ $arg == /* && -d $arg && ${arg:a} != $HOME ]] || continue
    arg=${arg:a}
    _z_rank[$arg]=$(( ${_z_rank[$arg]:-0} + 1 ))
    (( t > ${_z_time[$arg]:-0} )) && _z_time[$arg]=$t
    (( added++ ))
  done < "${HISTFILE:-$HOME/.zsh_history}"
  _z_save
  print "z: imported $added visits from ${HISTFILE:-~/.zsh_history}"
}

z() {
  case $1 in
    -)          cd -; return ;;
    -l|--list)  shift; _z_list "$@"; return ;;
    -x|--remove)
      local dir=${${2:-$PWD}:a}
      _z_locked _z_forget_now "$dir"; return ;;
    --import)   _z_locked _z_import_now; return ;;
    -h|--help)
      print -r -- "z [words]   jump to the best-ranked folder matching the words
z           list your top folders          z -l [words]  list matches with scores
z -         previous folder                z -x [dir]    forget a folder (default: this one)
z --import  add folders from past cd commands in your history"
      return ;;
  esac
  (( $# )) || { _z_list; return; }
  # A real folder path (or a subfolder of here) just goes there, like cd
  if (( $# == 1 )) && [[ -d $1 ]]; then cd -- "$1"; return; fi
  _z_matches "$@"
  if (( ${#reply} )); then cd -- "${reply[1]}"; return; fi
  print -u2 -r -- "z: no folder matching '$*' (see z for your folders)"
  return 1
}

# Tab completion: the ranked folders matching what's typed so far
_z_complete() {
  local -a words_so_far=(${words[2,CURRENT]})
  _z_matches $words_so_far
  local -a shown=(${reply/#$HOME/~})
  compadd -U -Q -V z-folders -- $shown
}
(( $+functions[compdef] )) && compdef _z_complete z

# ==============================================================================
# PICK: a fuzzy picker in plain zsh (like fzf)
# ==============================================================================
#   some-command | pick [options]       prints the chosen line(s)
#   pick [options] -- item item ...     or pick from arguments
#
# Type to filter: letters in order, gaps allowed (fnz finds functions.zsh);
# lowercase ignores case, a capital makes it exact. Lines containing what you
# typed as one piece come first, earliest match first. ↑/↓ or Ctrl-P/Ctrl-N
# (Ctrl-K/Ctrl-J) move, Enter chooses, Esc / Ctrl-C / Ctrl-G cancel (status 130).
#
#   --query TEXT       start with TEXT typed       --prompt TEXT   (default "> ")
#   --header TEXT      a line above the list       --header-lines N  first N lines are a header
#   --multi            Tab marks lines; Enter prints every marked line
#   --custom           accept what you typed: Enter when nothing matches, or Ctrl-Y
#   --columns N        lines are tab-separated; the first N fields are shown as
#                      aligned columns (cyan, blue, then normal; see --colors)
#   --colors LIST      column colors, e.g. cyan,blue,default
#   --style shell      color the text (the last column with --columns) as shell
#                      commands, like the command line; typed letters underlined
#   --style path       color it as paths: folders grey, the name like ll does
#   --detail           show the next tab-separated field for the current line:
#                      under the list, or in a box above it with --preview top
#                      (\x1f in it starts a new line). The whole line is printed.
pick() {
  setopt local_options extended_glob no_nomatch
  local query="" header="" prompt="> " position=bottom colorspec="cyan,blue,default" style=""
  local -i hlines=0 multi=0 custom=0 detail=0 ncols=0
  while (( $# )); do
    case $1 in
      --query)        query=$2; shift ;;
      --query=*)      query=${1#*=} ;;
      --header)       header=$2; shift ;;
      --header=*)     header=${1#*=} ;;
      --header-lines) hlines=$2; shift ;;
      --prompt)       prompt=$2; shift ;;
      --multi)        multi=1 ;;
      --custom)       custom=1 ;;
      --detail)       detail=1 ;;
      --columns)      ncols=$2; shift ;;
      --colors)       colorspec=$2; shift ;;
      --preview)      position=$2; shift ;;
      --style)        style=$2; shift ;;
      --style=*)      style=${1#*=} ;;
      --)             shift; break ;;
      -h|--help)      print -r -- "usage: some-command | pick [--query T] [--header T] [--header-lines N] [--multi] [--custom] [--columns N] [--colors LIST] [--detail] [--preview top|bottom] [--style shell|path]"; return 0 ;;
      *)              break ;;
    esac
    shift
  done

  # (all locals declared up front: re-declaring an existing one prints its value)
  local -a all heads shown details fields colw colmax colcolor matches out cells dlines
  local -a _pick_lines _pick_pool   # for _pick_filter
  local -A marked
  local -i i k n idx cur=1 top=1 rows width ok=0 dmax=1 tty avail used cap
  local line key k2 k3 flags sub screen stty_saved bar row gut d plain c _pick_poolq="" fq=$'\0'
  if (( $# )); then all=("$@")
  elif [[ ! -t 0 ]]; then all=("${(@f)$(command cat)}")
  fi
  (( hlines )) && { heads=("${(@)all[1,hlines]}"); all=("${(@)all[hlines+1,-1]}"); }

  # Split each line into what's matched, its columns, and its detail. Plain
  # lines, and one column (Ctrl-R's history), are done for the whole list at
  # once; a long history would take a moment line by line.
  local -A named=(default 39 cyan 36 blue 34 green 32 yellow 33 magenta 35 red 31 grey 90)
  for c in ${(s:,:)colorspec}; do colcolor+=($'\e['"${named[$c]:-39}m"); done
  if (( ! detail && ncols <= 1 )); then
    if (( ncols )); then shown=("${(@)all%%$'\t'*}"); else shown=("${(@)all}"); fi
  else for (( i = 1; i <= ${#all}; i++ )); do
    if (( ncols )); then
      fields=("${(@ps:\t:)all[i]}")
      for (( k = 1; k < ncols; k++ )); do   # (the last column gets the rest of the width)
        (( ${#fields[k]} > ${colmax[k]:-0} )) && colmax[k]=${#fields[k]}
      done
      shown+=("${(j:  :)${(@)fields[1,ncols]}}")
      details+=("${fields[ncols+1]}")
    elif (( detail )); then
      shown+=("${all[i]%%$'\t'*}")
      d=${all[i]}; [[ $d == *$'\t'* ]] && d=${${d#*$'\t'}%%$'\t'*} || d=""
      details+=("$d")
    else
      shown+=("${all[i]}")
    fi
    if (( detail )); then   # the preview keeps one height, so the list doesn't jump
      dlines=("${(@ps:\x1f:)details[i]}")
      (( ${#dlines} > dmax )) && dmax=${#dlines}
    fi
  done; fi
  (( dmax > 4 )) && dmax=4

  _pick_index

  # The current-row bar and gutter: the theme's current-line color
  _theme_line_bg; bar=$REPLY

  # Draw on the terminal itself, so pick works in the middle of a pipeline
  exec {tty}<>/dev/tty || return 1
  stty_saved=$(stty -g <&$tty)
  # Raw-ish input: no echo, keys one at a time, Enter (\r) distinct from
  # Ctrl-J (\n), Ctrl-C delivered as a key instead of a signal
  stty -echo -icanon -icrnl -isig min 1 time 0 <&$tty
  print -n -u $tty $'\e[?1049h\e[?25l'   # alternate screen, hidden cursor
  {
    while :; do
      # --- filter: substring matches first (earliest first), then letters-in-order
      # (only when the query changed: moving up and down doesn't search again)
      flags="(#i)"; [[ $query == *[[:upper:]]* ]] && flags=""
      if [[ $query != "$fq" ]]; then _pick_filter "$query"; matches=("${reply[@]}") fq=$query; fi
      (( cur > ${#matches} )) && cur=${#matches}
      (( cur < 1 )) && cur=1

      # --- layout
      width=$(( COLUMNS > 20 ? COLUMNS : 80 ))
      rows=$(( LINES - 1 - ${#heads} - (${#header} ? 1 : 0) ))
      if (( detail )); then
        if [[ $position == top ]]; then (( rows -= dmax + 3 )); else (( rows -= dmax + 1 )); fi
      fi
      (( rows < 3 )) && rows=3
      (( cur < top )) && top=$cur
      (( cur >= top + rows )) && top=$(( cur - rows + 1 ))
      if (( ncols )); then   # column widths: first ~22%, middle ones share ~40%, last gets the rest
        colw=()
        avail=$(( width - 3 - 2 * (ncols - 1) )) used=0
        for (( k = 1; k < ncols; k++ )); do
          if (( k == 1 )); then cap=$(( avail * 22 / 100 )); else cap=$(( avail * 40 / 100 / (ncols - 1 > 1 ? ncols - 2 : 1) )); fi
          (( cap < 6 )) && cap=6
          colw[k]=$(( colmax[k] < cap ? colmax[k] : cap ))
          (( used += colw[k] + 2 ))
        done
        colw[ncols]=$(( avail + 2 * (ncols - 1) - used ))
      fi

      # --- draw
      screen=$'\e[H\e[J'
      if (( detail )) && [[ $position == top ]]; then
        screen+=$'\e[90m┌'"${(l:width-2::─:)}"$'┐\e[0m\n'
        dlines=()
        (( ${#matches} )) && dlines=("${(@ps:\x1f:)details[matches[cur]]}")
        for (( k = 1; k <= dmax; k++ )); do
          _pick_cut "${dlines[k]}" $(( width - 4 ))
          screen+=$'\e[90m│\e[0m '"${REPLY}"$'\e[0m'"${(l:width-4-REPLY_WIDTH:: :)}"$' \e[90m│\e[0m\n'
        done
        screen+=$'\e[90m└'"${(l:width-2::─:)}"$'┘\e[0m\n\n'
      fi
      screen+=$'\e[1;34m'"${prompt}"$'\e[0m'"${query}"$'\e[7m \e[0m \e[90m<\e[0m \e[33m'"${#matches}/${#all}"$'\e[0m\n'
      [[ -n $header ]] && screen+=$'\e[90m'"${header}"$'\e[0m\n'
      for line in "${heads[@]}"; do screen+=$'\e[1m'"${line[1,width]}"$'\e[0m\n'; done
      for (( n = top; n < top + rows && n <= ${#matches}; n++ )); do
        idx=${matches[n]}
        _pick_qi=1 _pick_done=0
        sub=0; [[ -n $query && ${shown[idx]} == ${~flags}*${(b)query}* ]] && sub=1
        row=""
        if (( ncols )); then
          fields=("${(@ps:\t:)all[idx]}")
          for (( k = 1; k <= ncols; k++ )); do
            _pick_fit "${fields[k]}" ${colw[k]} $(( k < ncols ))
            if [[ -n $style ]] && (( k == ncols )); then
              _pick_style "$style" "$REPLY" "${fields[k]}" "$query" "$flags" $sub $(( n == cur ))
            else
              _pick_hl "$REPLY" "$query" "$flags" $sub "${colcolor[k]:-$'\e[39m'}"
            fi
            row+="${colcolor[k]:-$'\e[39m'}${REPLY}"$'\e[39m'
            (( k < ncols )) && row+="  "
          done
        else
          _pick_fit "${shown[idx]}" $(( width - 3 )) 0
          if [[ -n $style ]]; then
            _pick_style "$style" "$REPLY" "${shown[idx]}" "$query" "$flags" $sub $(( n == cur ))
          else
            _pick_hl "$REPLY" "$query" "$flags" $sub $'\e[39m'
          fi
          row=$REPLY
        fi
        gut=" "
        (( ${+marked[$idx]} )) && gut=$'\e[35m•\e[39m'
        if (( n == cur )); then
          screen+="${bar}"$'\e[1;35m>\e[22;39m'" "$'\e[1m'"${row}"$'\e[K\e[0m\n'
        else
          screen+="${bar}${gut}"$'\e[49m'" ${row}"$'\e[0m\n'
        fi
      done
      if (( detail )) && [[ $position != top ]] && (( ${#matches} )); then
        screen+=$'\e[90m'"${(l:width::─:)}"$'\e[0m\n'
        dlines=("${(@ps:\x1f:)details[matches[cur]]}")
        for (( k = 1; k <= dmax && k <= ${#dlines}; k++ )); do
          _pick_cut "${dlines[k]}" $width; screen+="${REPLY}"$'\e[0m\n'
        done
      fi
      print -rn -u $tty -- "$screen"

      # --- keys
      read -rsk1 -u $tty key || break
      case $key in
        $'\r') # Enter
          if (( multi && ${#marked} )); then
            for i in ${(onk)marked}; do out+=("${all[i]}"); done; ok=1; break
          elif (( ${#matches} )); then out=("${all[matches[cur]]}"); ok=1; break
          elif (( custom )) && [[ -n $query ]]; then out=("$query"); ok=1; break
          fi ;;
        $'\x19') # Ctrl-Y: use what was typed
          (( custom )) && [[ -n $query ]] && { out=("$query"); ok=1; break; } ;;
        $'\e')
          k2="" k3=""
          read -rsk1 -t 0.03 -u $tty k2
          if [[ $k2 == '[' || $k2 == O ]]; then
            read -rsk1 -t 0.03 -u $tty k3
            case $k3 in A) (( cur-- )) ;; B) (( cur++ )) ;; esac
          elif [[ -z $k2 ]]; then break   # Esc on its own
          fi ;;
        $'\x03'|$'\x07') break ;;                 # Ctrl-C, Ctrl-G
        $'\x10'|$'\x0b') (( cur-- )) ;;           # Ctrl-P, Ctrl-K
        $'\x0e'|$'\n')   (( cur++ )) ;;           # Ctrl-N, Ctrl-J
        $'\t')                                    # Tab: mark and move down
          if (( multi && ${#matches} )); then
            idx=${matches[cur]}
            if (( ${+marked[$idx]} )); then unset "marked[$idx]"; else marked[$idx]=1; fi
            (( cur++ ))
          fi ;;
        $'\x7f'|$'\b') query=${query[1,-2]}; cur=1 ;;   # Backspace
        $'\x15') query=""; cur=1 ;;                     # Ctrl-U
        $'\x17') query=${query% *}; [[ $query != *' '* ]] && query=""; cur=1 ;;  # Ctrl-W
        *) [[ $key == [[:print:]] ]] && { query+=$key; cur=1; } ;;
      esac
    done
  } always {
    print -n -u $tty $'\e[?25h\e[?1049l'   # restore the screen and cursor
    stty "$stty_saved" <&$tty
    exec {tty}>&-
  }
  (( ok )) || return 130
  print -rl -- "${out[@]}"
}

# What _pick_filter searches, from pick's shown lines: each as
# "text<US>number", the number padded to 6 digits (US is \x1f, so it's taken
# out of the text first). Made in one printf: ${a:^b} pairs up the two lists.
_pick_index() {
  local -a nums
  local out
  _pick_lines=()
  (( ${#shown} )) || return 0
  nums=({1..${#shown}}); nums=(${(l:6::0:)nums})
  printf -v out '%s\x1f%s\x1e' "${(@)${(@)${(@)shown//$'\x1f'/ }//$'\x1e'/ }:^nums}"
  _pick_lines=("${(@ps:\x1e:)out}"); _pick_lines[-1]=()
}

# The lines matching a query, best first, as numbers in reply: lines with the
# query as one piece come first (where it starts earliest first, then in
# order), then lines with its letters in order. Uses pick's _pick_lines
# ("text<US>number") and works on the whole list at once, with zsh's own
# filters instead of a loop over the lines, so 10,000 lines stay quick. Typing
# another letter can only narrow the list, so then just the last matches
# (_pick_pool, for the query _pick_poolq) are searched.
_pick_filter() {   # _pick_filter <query>
  setopt local_options extended_glob
  local query=$1 flags="(#i)" q pat out
  local -a found strong weak before nums keys
  if [[ -z $query ]]; then
    reply=(); (( ${#_pick_lines} )) && reply=({1..${#_pick_lines}})
    _pick_pool=() _pick_poolq=""
    return
  fi
  [[ $query == *[[:upper:]]* ]] && flags=""        # smart case
  if [[ -z $_pick_poolq || $query != ${(b)_pick_poolq}* ]]; then _pick_pool=("${_pick_lines[@]}"); fi
  q=${(b)query}
  pat="*${(j:*:)${(@b)${(s::)query}}}*"
  # Each pattern ends in <US><digits>, so it can only match in the text part
  found=(${(M)_pick_pool:#${~flags}${~pat}$'\x1f'<->})   # letters in order (lines stay in order)
  _pick_pool=("${found[@]}") _pick_poolq=$query
  strong=(${(M)found:#${~flags}*${~q}*$'\x1f'<->})       # the query as one piece
  (( ${#strong} < ${#found} )) && weak=(${found:#${~flags}*${~q}*$'\x1f'<->})
  # Sort key for the strong ones: where the query starts (the length of the
  # text before it, from (#m)'s MATCH), then the line number, both padded
  before=("${(@)strong%%${~flags}${~q}*}")
  before=("${(@)before/(#m)*/${(l:6::0:)#MATCH}}")
  nums=("${(@)strong##*$'\x1f'}")
  printf -v out '%s%s\x1e' "${(@)before:^nums}"
  keys=("${(@ps:\x1e:)out}"); keys=(${keys:#})
  reply=(${${(o)keys}#??????} ${weak##*$'\x1f'})
  reply=(${reply##0#})   # drop the padding zeros
}

# Fit text to a width: cut with … when too long, pad with spaces if asked
_pick_fit() {   # _pick_fit <text> <width> <pad 0/1>
  local t=$1
  local -i w=$2
  if (( ${#t} > w )); then t="${t[1,w-1]}…"
  elif (( $3 )); then t=${(r:w:)t}; fi
  REPLY=$t
}

# Cut text that may contain color codes to a visible width (REPLY_WIDTH = visible length)
_pick_cut() {   # _pick_cut <text> <width>
  setopt local_options extended_glob
  local t=$1 plain=${1//$'\e'\[[0-9;]#m/}
  if (( ${#plain} > $2 )); then t="${plain[1,$2-1]}…"; plain=$t; fi
  REPLY=$t REPLY_WIDTH=${#plain}
}

# Highlight the typed letters in one piece of a line. A query typed as one
# piece is highlighted where it first appears (_pick_done), otherwise letters
# are highlighted in order, carrying on across columns (_pick_qi).
_pick_hl() {   # _pick_hl <text> <query> <case flags> <substring 0/1> <color to return to>
  local text=$1 q=$2 back=$5 lt lq out="" ch
  local -i at ti
  if [[ -z $q ]]; then REPLY=$text; return; fi
  lt=$text lq=$q
  [[ -n $3 ]] && { lt=${(L)text}; lq=${(L)q}; }
  if (( $4 )); then
    REPLY=$text
    (( _pick_done )) && return
    at=${lt[(i)${(b)lq}]}
    if (( at <= ${#text} )) && [[ ${lt[at,at+${#q}-1]} == $lq ]]; then
      REPLY="${text[1,at-1]}"$'\e[33m'"${text[at,at+${#q}-1]}${back}${text[at+${#q},-1]}"
      _pick_done=1
    fi
    return
  fi
  for (( ti = 1; ti <= ${#text}; ti++ )); do
    ch=${text[ti]}
    if (( _pick_qi <= ${#q} )) && [[ ${lt[ti]} == ${lq[_pick_qi]} ]]; then
      out+=$'\e[33m'"$ch${back}"; (( _pick_qi++ ))
    else
      out+=$ch
    fi
  done
  REPLY=$out
}

# Color one row's text by --style, then mark the typed letters (underlined,
# yellow) the same way _pick_hl finds them. Only rows on screen are colored,
# so long lists stay fast. Colors change with fg/intensity/underline codes
# only, never a full reset, so the current row's highlight bar stays.
_pick_style() {   # _pick_style <style> <shown text> <full text> <query> <case flags> <substring 0/1> <bold 0/1>
  local text=$2 q=$4 lt lq out="" code last=""
  local -i i n=${#2} at base=$(( $7 ? 1 : 22 ))
  local -a fg bold
  local -A hit
  case $1 in
    shell) _pick_style_shell "$text" ;;
    path)  _pick_style_path "$text" "$3" ;;
  esac
  if [[ -n $q ]]; then
    lt=$text lq=$q
    [[ -n $5 ]] && { lt=${(L)text}; lq=${(L)q}; }
    if (( $6 )); then
      if (( ! _pick_done )); then
        at=${lt[(i)${(b)lq}]}
        if (( at <= n )) && [[ ${lt[at,at+${#q}-1]} == $lq ]]; then
          for (( i = at; i < at + ${#q}; i++ )); do hit[$i]=1; done
          _pick_done=1
        fi
      fi
    else
      for (( i = 1; i <= n; i++ )); do
        if (( _pick_qi <= ${#q} )) && [[ ${lt[i]} == ${lq[_pick_qi]} ]]; then
          hit[$i]=1; (( _pick_qi++ ))
        fi
      done
    fi
  fi
  for (( i = 1; i <= n; i++ )); do
    if (( ${+hit[$i]} )); then code="33;$base;4"
    else code="${fg[i]:-39};$(( ${bold[i]:-0} ? 1 : base ));24"; fi
    [[ $code != $last ]] && { out+=$'\e['"${code}m"; last=$code; }
    out+=${text[i]}
  done
  REPLY=$out$'\e[39;24m'
}

# Shell colors from the command-line highlighter (zshrc), when it's loaded
_pick_style_shell() {   # sets fg and bold for each character of <text>
  (( ${+functions[_highlight_text]} )) || return 0
  local span c
  local -i s e i
  _highlight_text "$1"
  for span in $_hl; do
    s=${${(s: :)span}[1]} e=${${(s: :)span}[2]} c=${${(s: :)span}[3]}
    for (( i = s + 1; i <= e; i++ )); do
      case $c in
        fg=green)   fg[i]=32 ;;
        fg=red)     fg[i]=31 ;;
        fg=yellow)  fg[i]=33 ;;
        fg=cyan)    fg[i]=36 ;;
        fg=magenta) fg[i]=35 ;;
        fg=8)       fg[i]=90 ;;
        bold)       bold[i]=1 ;;
      esac
    done
  done
}

# Path colors like ll: the folders leading to it grey, then the name blue and
# bold for a folder, magenta for a link, green for a program
_pick_style_path() {   # sets fg and bold for each character of <text>; <path> is checked on disk
  local t=$1 p=${2/#\~/$HOME} c=39
  local -i i slash b=0
  if [[ -L $p ]]; then c=35
  elif [[ -d $p ]]; then c=34 b=1
  elif [[ -x $p ]]; then c=32; fi
  slash=${${t%/}[(I)/]}
  for (( i = 1; i <= ${#t}; i++ )); do
    if (( i <= slash )); then fg[i]=90; else fg[i]=$c bold[i]=$b; fi
  done
}

# ==============================================================================
# EMILY: an interactive cheat sheet (like navi), named for Tower of God's guide
# ==============================================================================
# Commands live in .cheat files with <blanks>; emily lets you search them, then
# guides you through filling in each blank (offering real values where a cheat
# says how to list them) and puts the finished command on your prompt to
# review and run. Ctrl-G does the same from the middle of typing.
#
#   emily [search]      choose a cheat; the result lands on your next prompt
#   emily --print [s]   print the result instead (for scripts)
#   emily --list        list every cheat          emily --edit   your own cheats
#   Ctrl-G              choose a cheat and insert it at the prompt
#
# Cheat files use navi's format, so navi cheats work as-is:
#   % tags, for, the, cheats, below
#   # Description of the next command
#   git checkout <branch>
#   $ branch: git branch --format='%(refname:short)'
#   ; comments are ignored     @ tag   borrow another group's $ definitions
# After "---" a $ line may add: --column N, --delimiter REGEX, --header-lines N,
# --map CODE, --multi, --expand, --prevent-extra, --query TEXT, --header TEXT.
# A $ command can use earlier choices as <name> or $name. Blanks without a $
# line are typed in.
#
# Cheats are read from EMILY_PATH (colon-separated folders): the repo's emily/
# folder, then ~/.local/share/emily for your own.

typeset -g _emily_default_path="$_DOTFILES_DIR/emily:${XDG_DATA_HOME:-$HOME/.local/share}/emily"
_emily_dirs() { reply=(${(s.:.)${EMILY_PATH:-$_emily_default_path}}); }   # default whenever unset

# Parse every cheat file into _em_* arrays (one entry per cheat)
#
# The result is kept for the session: it's only read again when a cheat file
# is added, removed or changed (the list of files with their times and sizes),
# so Ctrl-G opens straight away after the first time.
_emily_load() {
  typeset -ga _em_desc _em_cmd _em_tags _em_group
  typeset -gA _em_def _em_gtags _em_gext
  typeset -g _em_stamp
  local dir file line desc cmd tags def name stamp   # (declared once: re-declaring prints)
  local -a files times sizes
  local -i gid=0 incont=0
  _emily_dirs; for dir in $reply; do files+=($dir/*.cheat(N)); done
  if (( ${#files} )); then zstat -N -A times +mtime -- $files; zstat -N -A sizes +size -- $files; fi
  stamp="${(j:/:)files} ${times} ${sizes}"
  [[ $stamp == "$_em_stamp" ]] && return 0
  _em_stamp=$stamp
  _em_desc=() _em_cmd=() _em_tags=() _em_group=() _em_def=() _em_gtags=() _em_gext=()
  for file in $files; do
    (( gid++ )); tags="" desc="" cmd="" incont=0
    _em_gtags[$gid]=""
    # The whole file in one read; "${(@f)...}" keeps the blank lines
    for line in "${(@f)$(<$file)}"; do
      if (( incont )); then                      # continuation of a multi-line command
        cmd+=$'\n'"$line"
        [[ $line == *\\ ]] || incont=0
        continue
      fi
      case $line in
        '%'*) _emily_flush; (( gid++ )); tags=${${line#%}## }; _em_gtags[$gid]=$tags ;;
        '#'*) _emily_flush; desc=${${line#\#}## } ;;
        ';'*|'```'*) ;;
        '$'*) _emily_flush
              def=${${line#\$}## }
              name=${def%%:*}; name=${name// /}
              _em_def[$gid:$name]=${${def#*:}## } ;;
        '@'*) _em_gext[$gid]=${${line#@}## } ;;
        '')   _emily_flush ;;
        *)    if [[ -n $cmd ]]; then cmd+=$'\n'"$line"; else cmd=$line; fi
              [[ $line == *\\ ]] && incont=1 ;;
      esac
    done
    _emily_flush
  done
}

# Store the command collected so far as a cheat (uses the parser's locals)
_emily_flush() {
  [[ -n $cmd ]] || return 0
  _em_desc+=("${desc:-${cmd%%$'\n'*}}") _em_cmd+=("$cmd") _em_tags+=("$tags") _em_group+=($gid)
  desc="" cmd=""
}

# The $ definition of a blank for a cheat's group, or one it extends with @
_emily_def() {   # _emily_def <group> <name> -> REPLY ("" if none)
  REPLY=${_em_def[$1:$2]}
  [[ -n $REPLY ]] && return 0
  local want g t
  for want in ${(s:,:)_em_gext[$1]}; do
    want=${want// /}
    for g in ${(k)_em_gtags}; do
      for t in ${(s:,:)_em_gtags[$g]}; do
        if [[ ${t// /} == $want && -n ${_em_def[$g:$2]} ]]; then REPLY=${_em_def[$g:$2]}; return 0; fi
      done
    done
  done
  REPLY=""
}

# Choose a cheat and fill in its blanks; the finished command goes in REPLY
_emily_choose() {   # _emily_choose [search words]
  _emily_load
  if (( ! ${#_em_cmd} )); then
    print -u2 "emily: no cheats found in ${${EMILY_PATH:-$_emily_default_path}//:/, }"; return 1
  fi
  local -a items
  local -i i
  for (( i = 1; i <= ${#_em_cmd}; i++ )); do
    # Laid out like navi: columns of tags, description and command (all
    # searchable, tags first so "git" ranks git cheats first), and a box above
    # the list with the description, [tags] and the whole command
    items+=("${_em_tags[i]}"$'\t'"${_em_desc[i]}"$'\t'"${_em_cmd[i]//$'\n'/ ⏎ }"$'\t'$'\e[34m'"${_em_desc[i]}"$'\e[36m'" [${_em_tags[i]}]"$'\e[0m\x1f'"${_em_cmd[i]//$'\n'/$'\x1f'}"$'\t'"$i")
  done
  local chosen
  chosen=$(pick --columns 3 --detail --preview top --query "$*" -- "${items[@]}") || return 130
  i=${chosen##*$'\t'}
  local cmd=${_em_cmd[i]} gid=${_em_group[i]}

  # The blanks, in order of first appearance
  local -a blanks
  local rest=$cmd b
  while [[ $rest =~ '<([A-Za-z0-9_]+)>' ]]; do
    b=${match[1]}
    (( ${blanks[(Ie)$b]} )) || blanks+=($b)
    rest=${rest#*<$b>}
  done

  local -A value
  local def src opts val col delim hl map query header out shown k run
  local -a words picked cut mapped
  local -i w
  local -i multi expand prevent
  local -a cands pickopts
  for b in $blanks; do
    _emily_def $gid $b; def=$REPLY
    src=${def%% --- *} opts=""
    [[ $def == *' --- '* ]] && opts=${def#* --- }
    col="" delim="" hl=0 map="" query="" header="" multi=0 expand=0 prevent=0
    words=("${(@Q)${(z)opts}}")
    for (( w = 1; w <= ${#words}; w++ )); do
      case ${words[w]} in
        --column)        col=${words[w+1]}; (( w++ )) ;;
        --delimiter)     delim=${words[w+1]}; (( w++ )) ;;
        --header-lines)  hl=${words[w+1]}; (( w++ )) ;;
        --map)           map=${words[w+1]}; (( w++ )) ;;
        --query)         query=${words[w+1]}; (( w++ )) ;;
        --header)        header=${words[w+1]}; (( w++ )) ;;
        --multi)         multi=1 ;;
        --expand)        expand=1 ;;
        --prevent-extra) prevent=1 ;;
        --preview|--preview-window|--fzf-overrides|--filter) (( w++ )) ;;  # fzf-only: ignored
      esac
    done

    # The command so far, with this blank marked, as the picker's header
    shown=$cmd
    for k in ${(k)value}; do shown=${shown//<$k>/${value[$k]}}; done
    shown=${shown//<$b>/$'\e[1;33m'"<$b>"$'\e[0;90m'}
    pickopts=(--prompt "$b> " --header "${shown//$'\n'/ ⏎ }${header:+  ($header)}" --query "$query")
    (( hl )) && pickopts+=(--header-lines $hl)
    (( multi )) && pickopts+=(--multi)
    (( prevent )) || pickopts+=(--custom)

    cands=()
    if [[ -n $src ]]; then
      # Earlier choices are available as <name> and as $name
      run=$src
      for k in ${(k)value}; do run=${run//<$k>/${value[$k]}}; done
      cands=("${(@f)$(
        for k in ${(k)value}; do typeset -x "$k=${value[$k]}"; done
        eval "$run" 2>/dev/null
      )}")
      cands=(${cands:#})
    fi
    if (( ${#cands} )); then
      out=$(pick "${pickopts[@]}" -- "${cands[@]}") || return 130
    else
      # nothing to choose from: type the value (without the list-only options)
      out=$(pick --prompt "$b> " --header "${pickopts[4]}" --query "$query" --custom) || return 130
    fi

    # Column, map, and joining several choices
    picked=("${(@f)out}")
    if [[ -n $col ]]; then
      cut=()
      for val in $picked; do
        cut+=("$(print -r -- "$val" | awk -F "${delim:- }" -v c="$col" '{ gsub(/^[ \t]+/, ""); print $c }')")
      done
      picked=("${cut[@]}")
    fi
    if [[ -n $map ]]; then
      mapped=()
      for val in $picked; do mapped+=("$(print -r -- "$val" | eval "$map")"); done
      picked=("${mapped[@]}")
    fi
    if (( expand )); then local -a quoted=(); for val in $picked; do quoted+=("\"$val\""); done; value[$b]=${(j: :)quoted}
    else value[$b]="${(j: :)picked}"; fi
  done

  for b in $blanks; do cmd=${cmd//<$b>/${value[$b]}}; done
  REPLY=$cmd
}

emily() {
  local mode=prompt dir file
  case $1 in
    --print)   mode=print; shift ;;
    --list)
      _emily_load
      local -i i
      for (( i = 1; i <= ${#_em_cmd}; i++ )); do
        print -r -- "- ${_em_desc[i]}${_em_tags[i]:+   (${_em_tags[i]})}"
        print -r -- "    ${_em_cmd[i]//$'\n'/$'\n'    }"
      done
      return 0 ;;
    --path)    _emily_dirs; print -l -- $reply; return 0 ;;
    --edit)
      _emily_dirs; dir=${reply[-1]} file=$dir/my.cheat
      [[ -d $dir ]] || mkdir -p "$dir"
      [[ -e $file ]] || print -r -- $'% mine\n\n# Example: say hello to someone\necho "hello <name>"\n$ name: printf \'world\\nthere\\n\'' > "$file"
      ${EDITOR:-vim} "$file"; return ;;
    -h|--help)
      print -r -- "emily [search]       choose a cheat and fill in its blanks; the command lands on your prompt
emily --print [s]    print the finished command instead
emily --list         list every cheat
emily --edit         edit your own cheats (the last folder in emily --path)
emily --path         where cheats are read from
Ctrl-G               the same, inserting the command where you're typing"
      return 0 ;;
  esac
  _emily_choose "$@" || return
  if [[ $mode == print ]]; then print -r -- "$REPLY"
  else print -z -- "$REPLY"; fi   # onto the next prompt, ready to review and run
}

# Ctrl-G: choose a cheat, using what's typed so far as the search, and put the
# result on the command line
_emily_widget() {
  local REPLY
  zle -I
  if _emily_choose $BUFFER </dev/tty; then
    BUFFER=$REPLY
    CURSOR=${#BUFFER}
  fi
  zle reset-prompt
}
zle -N _emily_widget
bindkey '^G' _emily_widget

# ==============================================================================
# KEYS: line-editor widgets built on pick and z
# ==============================================================================
#   Ctrl-R      search history with pick; the chosen command replaces the line
#   Ctrl-T      pick files and folders below here; their paths go in at the cursor
#   Alt-C       pick one of your z folders and cd there
#   Alt-G       pick files git reports as changed; their paths go in at the cursor
#   Esc Esc     put sudo in front of the line, or take it off (empty line: the last command)
#   Ctrl-Z      on an empty line: fg, back to the job you suspended (e.g. Vim)
#
# Alt keys need Terminal's "Use Option as Meta key", which the dotfiles
# profiles turn on. Esc then the key (one after the other) works either way.

# Most recent first, each command once; multi-line commands show on one line.
# zsh lists $history newest first, and (u) keeps the first of each command, so
# the list is made in one go instead of a loop (150 ms -> 20 ms for 50,000).
# Each line is "command<tab>number", the number being its place in cmds.
_keys_history() {
  local -a cmds items nums
  local n out
  cmds=("${(@u)${(@v)history}}")
  cmds=("${(@)cmds[1,10000]}")
  if (( ${#cmds} )); then
    nums=({1..${#cmds}})
    printf -v out '%s\t%s\x1e' "${(@)${(@)${(@)${(@)cmds//$'\n'/ ↵ }//$'\t'/ }//$'\x1e'/ }:^nums}"
    items=("${(@ps:\x1e:)out}"); items[-1]=()
  fi
  zle -I
  n=$(pick --columns 1 --style shell --prompt "history> " --query "$BUFFER" -- "${items[@]}") || { zle reset-prompt; return 0; }
  BUFFER=${cmds[${n##*$'\t'}]}
  CURSOR=${#BUFFER}
  zle reset-prompt
}

# Insert words at the cursor, quoted, with a space on each side when needed
_keys_insert() {
  (( $# )) || return 0
  local text=${(j: :)${(@q-)@}}
  [[ -n $LBUFFER && $LBUFFER != *' ' ]] && text=" $text"
  [[ -n $RBUFFER && $RBUFFER != ' '* ]] && text="$text "
  LBUFFER+=$text
}

# Files and folders below here: git's list in a repository (fast, and it skips
# what's ignored), otherwise four levels deep without hidden ones. Outside a
# repository git ls-files fails, which is the test (no separate git rev-parse).
_keys_files() {
  local -a found picked
  local list
  if list=$(command git ls-files --cached --others --exclude-standard 2>/dev/null); then
    found=("${(@f)list}")
  else
    found=("${(@f)$(command find . -mindepth 1 -maxdepth 4 -not -path '*/.*' 2>/dev/null | command head -n 20000)}")
    found=("${(@)found#./}")
  fi
  zle -I
  picked=("${(@f)$(pick --multi --style path --prompt "files> " -- "${(@)found:#}")}") || { zle reset-prompt; return 0; }
  _keys_insert "${(@)picked:#}"
  zle reset-prompt
}

# A z folder: cd there as a command, so the prompt and history catch up. Text
# already typed is kept and comes back at the next prompt.
_keys_z() {
  local dir
  _z_matches
  if (( ! ${#reply} )); then zle -M "z: no folders yet. They're added as you cd around"; return 0; fi
  zle -I
  dir=$(pick --style path --prompt "z> " -- "${(@)reply/#$HOME/~}") || { zle reset-prompt; return 0; }
  dir=${dir/#\~/$HOME}
  zle push-line
  BUFFER="cd -- ${(q-)dir}"
  zle accept-line
}

# Changed files from git status (renames give their new path)
_keys_git() {
  local -a entries items picked
  local -i i
  local list
  list=$(command git status --porcelain=v1 -z 2>/dev/null) || { zle -M "not in a git repository"; return 0; }
  entries=("${(@0)list}")
  for (( i = 1; i <= ${#entries}; i++ )); do
    [[ -n ${entries[i]} ]] || continue
    items+=("${entries[i][1,2]}"$'\t'"${entries[i][4,-1]}")
    [[ ${entries[i][1]} == [RC] ]] && (( i++ ))   # the old path follows; skip it
  done
  if (( ! ${#items} )); then zle -M "git: nothing changed"; return 0; fi
  zle -I
  picked=("${(@f)$(pick --multi --columns 2 --colors yellow,default --style path --prompt "git> " -- "${items[@]}")}") || { zle reset-prompt; return 0; }
  _keys_insert "${(@)${(@)picked:#}#*$'\t'}"
  zle reset-prompt
}

_keys_sudo() {
  [[ -z $BUFFER ]] && BUFFER=${history[$((HISTCMD - 1))]}
  if [[ $BUFFER == 'sudo '* ]]; then
    BUFFER=${BUFFER#sudo }
    CURSOR=$(( CURSOR > 5 ? CURSOR - 5 : 0 ))
  else
    BUFFER="sudo $BUFFER"
    (( CURSOR += 5 ))
  fi
}

_keys_fg() {
  if [[ -z $BUFFER ]]; then
    BUFFER=fg
    zle accept-line
  else
    zle push-input   # park what's typed; it comes back at the next prompt
  fi
}

if [[ -o interactive ]]; then
  zle -N _keys_history
  zle -N _keys_files
  zle -N _keys_z
  zle -N _keys_git
  zle -N _keys_sudo
  zle -N _keys_fg
  bindkey '^R'   _keys_history
  bindkey '^T'   _keys_files
  bindkey '^[c'  _keys_z
  bindkey '^[g'  _keys_git
  bindkey '^[^[' _keys_sudo
  bindkey '^Z'   _keys_fg
fi

# ==============================================================================
# THEME: one color theme for Terminal, Vim and the shell
# ==============================================================================
#   theme              pick a theme, with a preview in its colors
#   theme <name>       switch to a theme (theme gruvbox, theme "Tokyo Night")
#   theme --list       list the themes
#
# Themes are files in themes/, each with a dark and a light palette. Switching
# imports the theme's two Terminal profiles (the first time), turns every
# Terminal tab over to the one for the current light/dark mode, and saves the
# choice, which Vim, cat, pick and new shells all read.
typeset -g _theme_dir=$_DOTFILES_DIR/themes
typeset -g _theme_choice_file=${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/theme
typeset -gA _theme

# The saved choice: a theme, "random", or "" when there's none (or it's bad)
_theme_saved() {     # -> REPLY
  local t=""
  [[ -r $_theme_choice_file ]] && t=${"$(<$_theme_choice_file)"%%$'\n'*}
  [[ $t == random ]] || _theme_exists $t || t=""
  REPLY=$t
}
_theme_exists() { [[ $1 =~ '^[a-z0-9-]+$' && -f $_theme_dir/$1.theme ]]; }

# The theme in use (gruvbox, tokyo-night, ...), or oceanic-next. With "random"
# saved, each session picks a theme the first time it asks and keeps it in
# DOTFILES_THEME, which Vim and anything else started from the session inherit.
_theme_current() {   # -> REPLY
  _theme_saved
  if [[ $REPLY == random ]]; then
    if ! _theme_exists $DOTFILES_THEME; then
      local -a all=($_theme_dir/*.theme(N:t:r))
      export DOTFILES_THEME=${all[RANDOM % ${#all} + 1]}
    fi
    REPLY=$DOTFILES_THEME
  fi
  [[ -n $REPLY ]] || REPLY=oceanic-next
}

# Read a theme file into $_theme: name, dark_name, light_name, dark.bg, light.red, ...
_theme_read() {      # _theme_read <theme>
  setopt local_options extended_glob
  local line section="" key
  _theme=()
  [[ -r $_theme_dir/$1.theme ]] || return 1
  for line in "${(@f)$(<$_theme_dir/$1.theme)}"; do
    [[ $line == ('#'*|[[:space:]]#) ]] && continue
    if [[ $line == '['(dark|light)']'* ]]; then section=${${line#\[}%%\]*}; continue; fi
    key=${line%%[[:space:]]*}
    _theme[${section:+$section.}$key]=${${line#$key}##[[:space:]]#}
  done
}

# dark or light, as macOS is set
#
# Asking macOS (`defaults read`) takes about 4 ms, so the answer is kept with
# the time macOS last wrote its global preferences file, where the setting
# lives, and macOS is only asked again once that file changes (checked with
# the zstat builtin, which takes microseconds). The answer is also saved to a
# small file that new shells and Vim read, so they don't ask either. As a
# safety net, a shell asks again at least once a minute.
typeset -g _theme_prefs_file=~/Library/Preferences/.GlobalPreferences.plist
typeset -g _theme_mode_file=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/appearance
typeset -g _theme_mode_seen=""      # "<prefs file time> <dark|light>"
typeset -gi _theme_mode_asked=-999  # $SECONDS when macOS was last asked
_theme_mode() {      # -> REPLY
  local -a st
  zstat -A st +mtime -- $_theme_prefs_file 2>/dev/null || st=(none)
  if (( SECONDS - _theme_mode_asked < 60 )) && [[ ${_theme_mode_seen% *} == $st[1] ]]; then
    REPLY=${_theme_mode_seen#* }; return 0
  fi
  # Another shell may have asked since the file last changed
  if [[ -z $_theme_mode_seen && -r $_theme_mode_file ]]; then
    local saved=$(<$_theme_mode_file)
    if [[ ${saved% *} == $st[1] && ${saved#* } == (dark|light) ]]; then
      _theme_mode_seen=$saved _theme_mode_asked=$SECONDS
      REPLY=${saved#* }; return 0
    fi
  fi
  REPLY=light
  [[ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" == Dark ]] && REPLY=dark
  _theme_mode_asked=$SECONDS
  if [[ $_theme_mode_seen != "$st[1] $REPLY" ]]; then
    _theme_mode_seen="$st[1] $REPLY"
    [[ $st[1] == none ]] || { zf_mkdir -p ${_theme_mode_file:h} 2>/dev/null; print -r -- $_theme_mode_seen >| $_theme_mode_file; } 2>/dev/null
  fi
  return 0
}

# A true-color escape for #RRGGBB: 38 for text, 48 for background. Hex digits
# go through a table: $(( 16#C8 )) would make zsh show later integers in base
# 16 (an fd from exec {fd}> comes out as 16#C), which breaks pick.
typeset -gA _theme_hex=(0 0 1 1 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9 A 10 B 11 C 12 D 13 E 14 F 15)
_theme_esc() {       # _theme_esc <38|48> <#RRGGBB> -> REPLY
  local h=${(U)2#\#} i rgb=""
  for i in 1 3 5; do rgb+=";$(( _theme_hex[${h[i]}] * 16 + _theme_hex[${h[i+1]}] ))"; done
  REPLY=$'\e['"$1;2${rgb}m"
}

# The current theme's current-line background, for pick and cat
_theme_line_bg() {   # -> REPLY
  local mode
  _theme_mode; mode=$REPLY
  _theme_current; _theme_read $REPLY
  _theme_esc 48 "${_theme[$mode.bg_alt]:-#343D46}"
}

# Four preview lines in a theme's colors (a prompt, a listing, code and its
# palette), separated by \x1f for pick --detail
_theme_preview() {   # _theme_preview <theme> <dark|light> -> REPLY
  local m=$2 bg k b=$'\e[1m' nb=$'\e[22m'
  local -A c
  _theme_read $1 || return 1
  for k in bg fg comment red orange yellow green cyan blue purple strong; do
    _theme_esc 38 ${_theme[$m.$k]}; c[$k]=$REPLY
  done
  _theme_esc 48 ${_theme[$m.bg]}; bg=$REPLY
  local -a lines=(
    "$bg $c[cyan]~/Projects/dotfiles $c[purple]🌿 main $c[green]+$c[red]* $c[yellow]\$2 $c[green]❯ $c[fg]git status"
    "$bg $c[comment]drwxr-xr-x  $c[blue]${b}docs/$nb  $c[comment].rwxr-xr-x  $c[green]install.sh  $c[comment].rw-r--r--  $c[fg]README.md  $c[purple]vimrc $c[comment]→ ~/.vimrc"
    "$bg $c[purple]if $c[fg][[ -n $c[red]\$name $c[fg]]]; $c[purple]then $c[cyan]print $c[green]\"Hello, \$name\" $c[orange]42 $c[comment]# greet them"
    "$bg $c[red]██ $c[orange]██ $c[yellow]██ $c[green]██ $c[cyan]██ $c[blue]██ $c[purple]██  $c[strong]${_theme[${m}_name]}"
  )
  REPLY=${(pj:\x1f:)${lines/%/$'\e[K'}}
}

# Switch to a theme: import its Terminal profiles, save it, recolor every tab
_theme_apply() {     # _theme_apply <theme | random>
  local t=$1 f
  local -a install=($t)
  if [[ $t == random ]]; then
    install=($_theme_dir/*.theme(N:t:r))   # every theme, so new sessions never have to import
  else
    _theme_read $t || { print -ru2 -- "theme: no theme called $t (theme --list shows them)"; return 1; }
  fi
  if [[ $TERM_PROGRAM == Apple_Terminal ]]; then
    for f in $install; do
      "$_DOTFILES_DIR/terminal/install-profiles.sh" $f >/dev/null || { print -ru2 -- "theme: couldn't import the Terminal profiles for $f"; return 1; }
    done
  fi
  mkdir -p ${_theme_choice_file:h} && print -r -- $t > $_theme_choice_file || return 1
  unset DOTFILES_THEME   # a fresh pick for this session when random
  _theme_current; t=$REPLY
  _theme_read $t
  local name=$_theme[name]
  if (( $+functions[_sync_terminal_appearance] )); then
    _terminal_profiles_found+=("$name Dark" 1 "$name Light" 1)   # just imported
    _appearance_checked_at=-999 _appearance_profile=""
    _sync_terminal_appearance
  fi
  if (( ${#install} > 1 )); then
    print -r -- "Theme: random. Each new session picks one of the ${#install} themes; this one has $name."
  else
    print -r -- "Theme: $name ($_theme[dark_name] when dark, $_theme[light_name] when light)"
  fi
  [[ $TERM_PROGRAM == Apple_Terminal ]] || print -r -- "  Vim follows; Terminal.app's colors switch when you run theme from Terminal."
}

theme() {
  local f t entry mode cur mark
  local -a files=($_theme_dir/*.theme(N))
  case $1 in
    -h|--help)
      print -r -- "usage: theme [name | random | --list]
  theme            pick a theme, with a preview in its colors
  theme <name>     switch to it: Terminal, Vim, cat and pick all follow
  theme random     a different theme in each new session (each tab its own)
  theme --list     list the themes (* marks the current choice)
Each theme has a dark and a light palette and follows macOS's appearance."
      return 0 ;;
    --list)
      _theme_saved; cur=${REPLY:-oceanic-next}
      for f in $files; do
        t=${f:t:r}
        _theme_read $t
        if [[ $t == $cur ]]; then mark='*'; else mark=' '; fi
        printf '%s %-14s %s\n' $mark $t "$_theme[dark_name] / $_theme[light_name]"
      done
      if [[ $cur == random ]]; then
        _theme_current; _theme_read $REPLY
        printf '* %-14s %s\n' random "a different theme in each session (this one: $_theme[name])"
      else
        printf '  %-14s %s\n' random "a different theme in each session"
      fi
      return 0 ;;
    "")
      [[ -t 0 && -t 1 ]] || { theme --list; return 0; }
      _theme_mode; mode=$REPLY
      _theme_saved; cur=${REPLY:-oceanic-next}
      local -a items
      for f in $files; do
        t=${f:t:r}
        _theme_preview $t $mode
        items+=("${_theme[name]}${${(M)t:#$cur}:+  (current)}"$'\t'"$REPLY"$'\t'$t)
      done
      items+=("Random${${(M)cur:#random}:+  (current)}"$'\t'"A different theme in each new session, picked from all ${#files}."$'\x1f'"Each tab keeps its own, and Vim and cat in it follow."$'\x1f'$'\x1f'"Picking it imports every theme's Terminal profiles once."$'\t'random)
      entry=$(pick --detail --header "Previewing the $mode versions. Enter switches, Esc keeps the current theme." --prompt "theme> " -- $items) || return 0
      _theme_apply ${entry##*$'\t'} ;;
    *)
      # "Tokyo Night", tokyo_night and Rosé Pine all find their file
      t=${${${(L)*}//[ _]/-}//é/e}
      _theme_apply $t ;;
  esac
}

# With "random" saved, pick this session's theme now, so Vim and anything else
# started from this shell get the same one
_theme_current

# ==============================================================================
# DOTFILES: check the setup and keep it up to date
# ==============================================================================
#   dotfiles           go to the dotfiles repo
#   dotfiles doctor    check that everything is set up, and say how to fix what isn't
#   dotfiles update    get the latest version: shows what's new, pulls, relinks, reloads
#   dotfiles uninstall undo install.sh and delete the caches (uninstall.sh)
#
# Once a week, a new shell checks for updates in the background (git fetch),
# and shells after that mention them in one line until you update. Set
# DOTFILES_NO_UPDATE_CHECK=1 in ~/.zshrc.local to turn the check off.
typeset -g _dotfiles_check_file=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/update-check

dotfiles() {
  case $1 in
    "") cd -- $_DOTFILES_DIR ;;
    doctor) shift; _dotfiles_doctor "$@" ;;
    update) shift; _dotfiles_update "$@" ;;
    uninstall) shift; "$_DOTFILES_DIR/uninstall.sh" "$@" ;;
    -h|--help|help)
      print -r -- "usage: dotfiles [doctor|update|uninstall]
  dotfiles           go to the dotfiles repo (${_DOTFILES_DIR/#$HOME/~})
  dotfiles doctor    check that everything is set up, and say how to fix what isn't
  dotfiles update    show what's new, pull it, relink and reload the shell
  dotfiles uninstall remove the links, put back what they replaced, delete
                     the caches (shows what it will do and asks first)

New shells check for updates once a week and mention them. To turn that
off, put DOTFILES_NO_UPDATE_CHECK=1 in ~/.zshrc.local." ;;
    *) print -ru2 -- "dotfiles: no command '$1' (see dotfiles help)"; return 1 ;;
  esac
}
_dotfiles_complete() { (( CURRENT == 2 )) && compadd -- doctor update uninstall help; }
(( $+functions[compdef] )) && compdef _dotfiles_complete dotfiles

# One status line: _dotfiles_line <ok|fix|note|skip> <text> [hint lines...]
_dotfiles_line() {
  local kind=$1 text=$2 on="" off="" dim="" hint; shift 2
  if [[ -t 1 ]]; then
    case $kind in ok) on=$'\e[32m' ;; fix) on=$'\e[31m' ;; note) on=$'\e[33m' ;; *) on=$'\e[2m' ;; esac
    off=$'\e[0m' dim=$'\e[2m'
  fi
  printf '%s%-7s%s %s\n' "$on" "$kind" "$off" "$text"
  for hint in "$@"; do printf '        %s%s%s\n' "$dim" "$hint" "$off"; done
}

# Stand-ins the tests replace: the settings macOS has, the login shell
#
# A preferences domain's top-level settings -> reply (key value ...), from one
# `defaults export` (reading settings one at a time costs a `defaults` run, about
# 4 ms, each). true/false come back as 1/0, like `defaults read` gives them;
# nested settings (dictionaries, lists) are left out.
_dotfiles_domain() {   # _dotfiles_domain <-currentHost or ""> <domain>
  local line key=""
  reply=()
  for line in "${(@f)$(defaults ${1:+$1} export $2 - 2>/dev/null)}"; do
    if [[ $line == $'\t<key>'*'</key>' ]]; then
      key=${${line#$'\t<key>'}%'</key>'}
      continue
    fi
    [[ -n $key ]] || continue
    case $line in
      $'\t<true/>')  reply+=("$key" 1) ;;
      $'\t<false/>') reply+=("$key" 0) ;;
      $'\t<'(integer|real|string)'>'*'</'*)
        line=${${line#*>}%</*}
        reply+=("$key" "${${${line//&lt;/<}//&gt;/>}//&amp;/&}") ;;
    esac
    key=""
  done
}
_dotfiles_login_shell() { REPLY=${$(dscl . -read "/Users/$USER" UserShell 2>/dev/null)##* }; }
# Is a Terminal.app profile installed? (reads Terminal's settings file)
_dotfiles_has_profile() {
  /usr/libexec/PlistBuddy -c "Print ':Window Settings:$1:name'" \
    ~/Library/Preferences/com.apple.Terminal.plist >/dev/null 2>&1
}

# The settings macos.sh applies, compared with what macOS has. Each
# `defaults write <domain> <key> -<type> <value>` line in it is read back, one
# `defaults export` per domain.
# -> reply: the keys that differ; REPLY: how many settings were checked
_dotfiles_macos_differs() {
  setopt local_options extended_glob
  local line got want type host place k v
  local -a w differ
  local -A have loaded
  integer checked=0
  for line in "${(@f)$(<$_DOTFILES_DIR/macos.sh)}"; do
    [[ $line == [[:space:]]#defaults\ * ]] || continue
    w=("${(@Q)${(Z+C+)line}}")                 # shell words, comment dropped
    host=""; [[ $w[2] == -currentHost ]] && { host=-currentHost; w[2]=(); }
    [[ $w[2] == write && ${#w} == 6 && $w[3]$w[4] != *'$'* ]] || continue   # skip loops over "$domain"
    type=$w[5] want=${w[6]//\$HOME/$HOME} place="$host $w[3]"
    if (( ! ${+loaded[$place]} )); then
      loaded[$place]=1
      _dotfiles_domain "$host" $w[3]
      for k v in "${reply[@]}"; do have[$place/$k]=$v; done
    fi
    got=${have[$place/$w[4]]-}
    (( checked++ ))
    case $type in
      -bool)  [[ $want == true ]] && want=1 || want=0 ;;
      # Decimals are stored with float precision (0.3 as 0.30000001...)
      -int|-float) [[ $got == [0-9.-]## ]] && (( abs(got - want) < 1e-6 )) && continue; differ+=($w[4]); continue ;;
    esac
    [[ $got == "$want" ]] || differ+=($w[4])
  done
  reply=($differ)
  REPLY=$checked
}

# Settings in an old file install.sh kept that nothing loads now -> reply,
# shortened so a secret isn't printed (just "export TOKEN=…"). Shell files:
# lines (not blank, not comments, not ones loading a .local file) that the
# .local file doesn't have. Git: settings the git config in use doesn't have
# (the repo's gitconfig and ~/.gitconfig.local, with their includes). Other
# files can't be checked, so they give nothing.
_dotfiles_unloaded() {   # _dotfiles_unloaded <backup file> <name, e.g. .zshrc>
  setopt local_options extended_glob
  local line l key value
  local -a have entries
  local -A local_lines
  reply=()
  case $2 in
    .zshrc|.zprofile)
      [[ -r ~/$2.local ]] && for line in "${(@f)$(<~/$2.local)}"; do local_lines[$line]=1; done
      for line in "${(@f)$(<$1)}"; do
        [[ $line == [[:space:]]#(\#*|) ]] && continue
        [[ $line == *(source|.)[[:space:]]*.local* ]] && continue
        (( ${+local_lines[$line]} )) && continue
        l=${line##[[:space:]]#}
        [[ $l == *=* ]] && l="${l%%=*}=…"
        (( ${#l} > 30 )) && l="${l[1,29]}…"
        reply+=("$l")
      done ;;
    .gitconfig)
      entries=("${(@0)$(git config --file $1 --list -z 2>/dev/null)}")
      for line in $entries; do
        key=${line%%$'\n'*}
        if [[ $line == *$'\n'* ]]; then value=${line#*$'\n'}; else value=true; fi
        [[ $key == (include.path|includeif.*.path) && $value == *.gitconfig.local ]] && continue
        have=("${(@f)$(git config --global --includes --get-all $key 2>/dev/null)}")
        (( ${have[(Ie)$value]} )) || reply+=($key)
      done ;;
  esac
}

_dotfiles_doctor() {
  setopt local_options extended_glob
  local repo=$_DOTFILES_DIR line short=${_DOTFILES_DIR/#$HOME/\~} key value
  local -a w linked missing unset_keys backups
  integer problems=0
  print -r -- "Checking the dotfiles in $short"

  # Links: everything install.sh links is a link into this repo
  for line in "${(@f)$(<$repo/install.sh)}"; do
    [[ $line == link\ * ]] || continue
    w=(${(z)line})
    if [[ -L ~/$w[3] && ~/$w[3] -ef $repo/$w[2] ]]; then linked+=("~/$w[3]"); else missing+=("~/$w[3]"); fi
  done
  if (( ${#missing} )); then
    _dotfiles_line fix "not linked into the repo: ${(j:, :)missing}" \
      "run $short/install.sh (anything in the way is kept as a .backup file)"
    (( problems++ ))
  else
    _dotfiles_line ok "${#linked} dotfiles linked (${(j:, :)linked})"
  fi

  # Git identity, kept in ~/.gitconfig.local
  for key in user.name user.email; do
    git config --global --includes --get $key >/dev/null 2>&1 || unset_keys+=($key)
  done
  if (( ${#unset_keys} )); then
    _dotfiles_line fix "git doesn't know your ${(j: or :)${unset_keys#user.}}" \
      ${${unset_keys/user.name/git config --file ~/.gitconfig.local user.name \"Your Name\"}/user.email/git config --file ~/.gitconfig.local user.email you@example.com}
    (( problems++ ))
  else
    _dotfiles_line ok "git name and email are set (in ~/.gitconfig.local)"
  fi

  # Apple's Command Line Tools (git, and the compilers some tools want)
  if xcode-select -p >/dev/null 2>&1; then
    _dotfiles_line ok "Command Line Tools are installed"
  else
    _dotfiles_line fix "Command Line Tools aren't installed" "run xcode-select --install"
    (( problems++ ))
  fi

  # zsh as the login shell
  _dotfiles_login_shell
  if [[ $REPLY == */zsh ]]; then
    _dotfiles_line ok "zsh is your login shell"
  else
    _dotfiles_line fix "your login shell is ${REPLY:-unknown}, not zsh" "run chsh -s /bin/zsh"
    (( problems++ ))
  fi

  # The theme, and its Terminal profiles when this is Terminal.app
  _theme_saved; local saved=$REPLY
  _theme_current; _theme_read $REPLY
  if [[ -s $_theme_choice_file && -z $saved ]]; then
    _dotfiles_line note "the saved theme isn't one of the themes, so $_theme[name] is used" "run theme to pick one"
  elif [[ $saved == random ]]; then
    _dotfiles_line ok "theme: random (this session: $_theme[name])"
  else
    _dotfiles_line ok "theme: $_theme[name]"
  fi
  if [[ $TERM_PROGRAM == Apple_Terminal ]]; then
    local -a absent=()
    for key in Dark Light; do _dotfiles_has_profile "$_theme[name] $key" || absent+=("$_theme[name] $key"); done
    if (( ${#absent} )); then
      _dotfiles_line fix "Terminal is missing the profile${${absent[2]:+s}:-} ${(j: and :)absent}" \
        "run $short/terminal/install-profiles.sh"
      (( problems++ ))
    else
      _dotfiles_line ok "Terminal has the $_theme[name] Dark and $_theme[name] Light profiles"
    fi
  else
    _dotfiles_line skip "Terminal profiles (this isn't Terminal.app)"
  fi

  # macOS preferences from macos.sh
  _dotfiles_macos_differs
  if (( ! ${#reply} )); then
    _dotfiles_line ok "macOS preferences from macos.sh are applied ($REPLY settings)"
  elif (( ${#reply} * 2 > REPLY )); then
    _dotfiles_line fix "macOS preferences from macos.sh aren't applied (${#reply} of $REPLY differ)" \
      "read $short/macos.sh, then run it"
    (( problems++ ))
  else
    _dotfiles_line note "${#reply} of the $REPLY macOS preferences differ from macos.sh: ${(j:, :)reply}" \
      "fine if you changed them on purpose; run $short/macos.sh to set them back"
  fi

  # Leftovers from install.sh: old shell and git files with settings that
  # nothing loads any more get a note of their own, saying what's missing
  local b name
  local -a quiet_backups
  backups=(~/.*.backup-[0-9]##-[0-9]##(N))
  for b in $backups; do
    name=${${b:t}%.backup-*}
    _dotfiles_unloaded $b $name
    if (( ${#reply} )); then
      _dotfiles_line note "${b/#$HOME/~} has ${#reply} setting${${reply[2]:+s}:-} nothing loads: ${(j:, :)${(@)reply[1,3]}}${reply[4]:+, ...}" \
        "copy what you still want into ~/$name.local (it's loaded last), then delete the backup"
    else
      quiet_backups+=($b)
    fi
  done
  (( ${#quiet_backups} )) && _dotfiles_line note "install.sh kept ${#quiet_backups} old file${${quiet_backups[2]:+s}:-}: ${(j:, :)${(@)quiet_backups/#$HOME/~}}" \
    "delete them once you're sure you don't need them"

  # The repo itself, and updates (from the last weekly check: no network here)
  if ! git -C $repo symbolic-ref -q HEAD >/dev/null 2>&1; then
    _dotfiles_line note "the repo isn't on a branch, so it can't be updated" "git -C $short switch main"
  elif [[ -n $(git -C $repo status --porcelain --untracked-files=no 2>/dev/null) ]]; then
    _dotfiles_line note "the repo has changes that aren't committed (fine; dotfiles update waits for them)"
  fi
  if _dotfiles_pending; then
    _dotfiles_line note "$REPLY update${${REPLY:#1}:+s} available" "run dotfiles update"
  elif [[ -r $_dotfiles_check_file ]]; then
    local -a c=(${=${"$(<$_dotfiles_check_file)"}})
    integer days=$(( (EPOCHSECONDS - ${c[1]:-0}) / 86400 ))
    _dotfiles_line ok "up to date (checked ${${${days:#0}:+$days day${${days:#1}:+s} ago}:-today})"
  else
    _dotfiles_line skip "updates haven't been checked yet (dotfiles update checks now)"
  fi

  # How long a new shell takes to start
  local t0=$EPOCHREALTIME
  zsh -l -i -c exit </dev/null >/dev/null 2>&1
  integer ms=$(( (EPOCHREALTIME - t0) * 1000 ))
  if (( ms > 500 )); then
    _dotfiles_line note "a new shell takes ${ms}ms to start" "see what ~/.zshrc.local and ~/.zprofile.local load"
  else
    _dotfiles_line ok "a new shell starts in ${ms}ms"
  fi

  print
  if (( problems )); then
    print -r -- "$problems thing${${problems:#1}:+s} to fix."
    return 1
  fi
  print -r -- "Everything looks good."
}

# --- Updates -------------------------------------------------------------------
# The check file holds "<when it was checked> <commits behind> <upstream commit>"

_dotfiles_fetch() {
  GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10" \
    git -C $_DOTFILES_DIR fetch -q 2>/dev/null
}
_dotfiles_save_check() {   # _dotfiles_save_check <commits behind> [when]
  local up=$(git -C $_DOTFILES_DIR rev-parse -q --verify '@{u}' 2>/dev/null)
  mkdir -p ${_dotfiles_check_file:h} && print -r -- "${2:-$EPOCHSECONDS} $1 ${up:--}" >| $_dotfiles_check_file
}

# How many updates are waiting, from the last check -> REPLY. Updates pulled
# some other way since then don't count.
_dotfiles_pending() {
  setopt local_options extended_glob
  local -a c
  REPLY=0
  [[ -r $_dotfiles_check_file ]] && c=(${=${"$(<$_dotfiles_check_file)"}})
  (( ${c[2]:-0} > 0 )) && [[ ${c[3]} == [0-9a-f]## ]] || return 1
  REPLY=$(git -C $_DOTFILES_DIR rev-list --count HEAD..${c[3]} 2>/dev/null) || REPLY=0
  (( REPLY > 0 ))
}

# The weekly check (run in the background by new shells)
_dotfiles_check() {
  local -a c
  git -C $_DOTFILES_DIR rev-parse -q --verify '@{u}' >/dev/null 2>&1 || return 1
  [[ -r $_dotfiles_check_file ]] && c=(${=${"$(<$_dotfiles_check_file)"}})
  # Claim this week's check first, so other shells opening now don't start one too
  mkdir -p ${_dotfiles_check_file:h} && print -r -- "$EPOCHSECONDS ${c[2]:-0} ${c[3]:--}" >| $_dotfiles_check_file
  if _dotfiles_fetch; then
    _dotfiles_save_check $(git -C $_DOTFILES_DIR rev-list --count 'HEAD..@{u}')
  else
    # Offline: try again tomorrow
    print -r -- "$(( EPOCHSECONDS - 6 * 86400 )) ${c[2]:-0} ${c[3]:--}" >| $_dotfiles_check_file
    return 1
  fi
}

# At the first prompt: start the weekly check if it's due, and mention updates
_dotfiles_startup() {
  add-zsh-hook -d precmd _dotfiles_startup
  [[ -z $DOTFILES_NO_UPDATE_CHECK && -e $_DOTFILES_DIR/.git ]] || return 0
  local -a c
  [[ -r $_dotfiles_check_file ]] && c=(${=${"$(<$_dotfiles_check_file)"}})
  if (( EPOCHSECONDS - ${c[1]:-0} >= 7 * 86400 )); then
    _dotfiles_check >/dev/null 2>&1 &!
  fi
  if _dotfiles_pending; then
    local on="" off=""; [[ -t 1 ]] && on=$'\e[2m' off=$'\e[0m'
    print -r -- "${on}dotfiles: $REPLY update${${REPLY:#1}:+s} available. Run: dotfiles update${off}"
  fi
  return 0
}
[[ -o interactive ]] && add-zsh-hook precmd _dotfiles_startup

# An error from dotfiles update, with lines of advice under it
_dotfiles_err() { print -ru2 -- "dotfiles update: $1"; shift; local l; for l in "$@"; do print -ru2 -- "  $l"; done; }

_dotfiles_update() {
  setopt local_options extended_glob
  local repo=$_DOTFILES_DIR short=${_DOTFILES_DIR/#$HOME/\~} old f t out
  local -a counts changed

  if ! git -C $repo symbolic-ref -q HEAD >/dev/null 2>&1; then
    _dotfiles_err "the repo isn't on a branch" "git -C $short switch main"; return 1
  fi
  if ! git -C $repo rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
    _dotfiles_err "the repo's branch doesn't track one on GitHub, so there's nothing to update from"; return 1
  fi
  out=$(git -C $repo status --short --untracked-files=no 2>/dev/null)
  if [[ -n $out ]]; then
    _dotfiles_err "the repo has changes that aren't committed:" ${(f)out} \
      "commit them, or put them aside with: git -C $short stash"
    return 1
  fi

  print -r -- "Checking for updates..."
  if ! _dotfiles_fetch; then
    _dotfiles_err "couldn't reach $(git -C $repo remote get-url "$(git -C $repo config "branch.$(git -C $repo branch --show-current).remote")" 2>/dev/null)"
    return 1
  fi
  counts=($(git -C $repo rev-list --left-right --count 'HEAD...@{u}'))   # ahead behind
  _dotfiles_save_check ${counts[2]}
  if (( counts[2] == 0 )); then
    print -r -- "Already up to date."
    return 0
  fi
  if (( counts[1] )); then
    _dotfiles_err "the repo has ${counts[1]} commit${${counts[1]:#1}:+s} of its own that aren't on GitHub, so it can't just move forward" \
      "git -C $short pull --rebase   (then run dotfiles update again)"
    return 1
  fi

  print -r -- $'\n'"What's new:"
  git -C $repo log --reverse --color=$([[ -t 1 ]] && print always || print never) \
    --format='  %s %C(dim)(%cr)%C(reset)' 'HEAD..@{u}'
  print
  old=$(git -C $repo rev-parse HEAD)
  git -C $repo merge -q --ff-only '@{u}' || { _dotfiles_err "couldn't move to the new version"; return 1; }
  changed=(${(f)"$(git -C $repo diff --name-only $old HEAD)"})
  _dotfiles_save_check 0

  # Relink (new dotfiles get linked; what's already linked is left alone)
  out=$("$repo/install.sh" 2>&1) || { _dotfiles_err "install.sh failed:" ${(f)out}; return 1; }
  for f in ${(f)out}; do [[ $f == (linked|backup|moved|import|note|install-profiles)* ]] && print -r -- $f; done

  # What it can't do by itself
  if (( ${changed[(I)macos.sh]} )); then
    _dotfiles_line note "macos.sh changed" "see what changed: git -C $short diff ${old[1,7]} -- macos.sh" "then run $short/macos.sh"
  fi
  for f in ${(M)changed:#themes/*.theme}; do
    t=${f:t:r}
    _theme_read $t || continue
    _dotfiles_has_profile "$_theme[name] Dark" || _dotfiles_has_profile "$_theme[name] Light" || continue
    _dotfiles_line note "$_theme[name]'s colors changed (Vim and the shell already use them)" \
      "for Terminal: delete the $_theme[name] Dark and $_theme[name] Light profiles in Terminal > Settings > Profiles," \
      "then run theme $t"
  done

  print -r -- "Updated to $(git -C $repo log -1 --format='%h, %s')."
  if [[ -o interactive && -t 0 && -t 1 && -z $ZSH_EXECUTION_STRING ]]; then
    print -r -- "Reloading the shell (run reload in other open tabs too)."
    exec zsh
  fi
  print -r -- "Run reload in open tabs to load the new version."
}
