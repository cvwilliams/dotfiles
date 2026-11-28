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
