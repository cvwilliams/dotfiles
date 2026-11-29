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

# extract <archive> -- unpack any common archive format
extract() {
  [[ -f "$1" ]] || { echo "usage: extract <archive>" >&2; return 1; }
  case "${1:l}" in
    *.tar|*.tar.gz|*.tgz|*.tar.bz2|*.tbz|*.tbz2|*.tar.xz|*.txz|*.tar.zst)
                tar -xf "$1" ;;
    *.zip)      unzip -q "$1" ;;
    *.gz)       gunzip -k "$1" ;;
    *.bz2)      bunzip2 -k "$1" ;;
    *.xz)       unxz -k "$1" ;;
    *.7z)       command -v 7z >/dev/null || { echo "extract: 7z isn't installed" >&2; return 1; }
                7z x "$1" ;;
    *)          echo "extract: don't know how to unpack '$1'" >&2; return 1 ;;
  esac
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

# Colored lines of a file, one per line, via Vim (empty output if it fails)
_cat_highlight() {   # _cat_highlight <file> [language]
  local tmp lang=${2//[^A-Za-z0-9_+-]/}
  tmp=$(mktemp -t cat-highlight) || return 1
  vim -N -u "$_DOTFILES_DIR/vimrc" -i NONE -n -es \
      ${lang:+-c "set filetype=$lang"} \
      -S "$_DOTFILES_DIR/vim/cat-highlight.vim" \
      -c "call g:CatHighlight('$tmp')" -c 'qa!' -- "$1" </dev/null >/dev/null 2>&1
  command cat -- "$tmp"
  command rm -f -- "$tmp"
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
  if (( hl )); then   # the vimrc's CursorLine color for the current appearance
    hlbg=$'\e[48;2;52;61;70m'
    [[ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" == Dark ]] || hlbg=$'\e[48;2;216;222;231m'
  fi

  local out="" name src tmp="" left right rule_top rule_mid rule_end
  for f in $files; do
    name=$f
    if [[ $f == - ]]; then
      tmp=$(mktemp -t cat-stdin) || return 1
      command cat > "$tmp"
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
    left=$(printf '─%.0s' {1..$((numw + 3))}) right=$(printf '─%.0s' {1..$((width - numw - 4))})
    rule_top="${dim}${left}┬${right}${reset}"
    rule_mid="${dim}${left}┼${right}${reset}"
    rule_end="${dim}${left}┴${right}${reset}"
    (( plain )) || out+="$rule_top"$'\n'"${dim}${(l:numw+3:: :)}│${reset} File: "$'\e[1m'"${name}${reset}"$'\n'"$rule_mid"$'\n'

    if [[ ! -s $src ]]; then
      (( plain )) || out+="${dim}${(l:numw+3:: :)}│${reset} <EMPTY>"$'\n'
    elif [[ "$(file --brief --mime-encoding -- "$src")" == binary ]]; then
      out+="${(l:numw+3:: :)}"$'\e[33m'"<binary: $(file --brief -- "$src"), $(command wc -c < "$src" | tr -d ' ') bytes; not printed>${reset}"$'\n'
    else
      # The text, one array element per line (keeping blank and final lines)
      local -a lines shown
      local line
      lines=()
      while IFS= read -r line || [[ -n $line ]]; do lines+=("$line"); done < "$src"

      if (( showall )); then
        shown=("${(@f)$(command cat -v -- "$src" \
          | sed -e 's/ /·/g' -e $'s/\t/→   /g' -e 's/\^M$/␍/' -e 's/$/␊/')}")
      elif (( $(command wc -c < "$src") <= CAT_HIGHLIGHT_MAX_BYTES )); then
        shown=("${(@f)$(_cat_highlight "$src" "$lang")}")
        (( ${#shown} == ${#lines} )) || shown=("${lines[@]}")   # fall back if Vim failed
      else
        shown=("${lines[@]}")
      fi

      # Git change markers: + added, ~ modified, _ lines deleted below this one
      local -A mark
      mark=()
      if (( ! plain )) && [[ -z $tmp || $src != $tmp ]]; then
        local hunk
        local -i old new start i
        for hunk in ${(f)"$(git -C "${src:h}" diff --no-color --no-ext-diff -U0 -- "${src:t}" 2>/dev/null)"}; do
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
    [[ -n $tmp ]] && command rm -f -- "$tmp" && tmp=""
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
zmodload -F zsh/files b:zf_mv b:zf_chmod b:zf_mkdir 2>/dev/null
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
