# toolbox/files.zsh -- File tools: renaming, duplicates, zip archives, tidying folders
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

# Shared by the tools that rename or move: show the plan, ask, then do it
_tb_apply_moves() { # _tb_apply_moves <verb> <-y 0/1>; uses the arrays from/to
  local -i i n=${#from} yes=$2
  (( n )) || { print -r -- "Nothing to $1."; return 0; }
  for (( i = 1; i <= n; i++ )); do print -r -- "  ${from[i]/#$HOME/~}  →  ${to[i]/#$HOME/~}"; done
  (( yes )) || _tb_confirm "${(C)1} $n item$( (( n > 1 )) && print s)?" || return 1
  for (( i = 1; i <= n; i++ )); do
    [[ ${to[i]} == */* ]] && mkdir -p -- "${to[i]:h}"
    if [[ ${to[i]:l} == ${from[i]:l} ]]; then   # only the case changes: go via a temporary name
      command mv -- "${from[i]}" "${from[i]}.renaming-$$" && command mv -n -- "${from[i]}.renaming-$$" "${to[i]}"
    else
      command mv -n -- "${from[i]}" "${to[i]}"
    fi || return
  done
  print -r -- "Done."
}

_tb Files rename-files "Rename many files: find and replace, numbering, dates, case"
rename-files() {
  local usage="usage: rename-files [-y] <how> [files...]   (files default to everything here)
  <find> <replace>     replace text in names: rename-files IMG_ photo- *.jpg
  --number [prefix]    prefix-001.jpg, prefix-002.jpg ... (in name order)
  --date               put the modified date first: 2024-05-01 name.jpg
  --lower | --upper    change the case of the names
  Shows every change and asks first; nothing is ever overwritten."
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  local -i yes=0 i=0
  [[ $1 == -y ]] && { yes=1; shift; }
  local how=$1 find="" repl="" prefix="" f new dir name
  case $how in
    --number) shift; [[ -n $1 && ! -e $1 ]] && { prefix=$1; shift; } ;;
    --date|--lower|--upper) shift ;;
    -*|"") print -ru2 -- $usage; return 1 ;;
    *) (( $# >= 2 )) || { print -ru2 -- $usage; return 1; }
       find=$1 repl=$2; shift 2; how=replace ;;
  esac
  local -a files=("$@") from to stamp
  (( $#files )) || files=(*(N.))
  local -i width=${#${#files}}; (( width < 3 )) && width=3
  for f in $files; do
    [[ -e $f ]] || { print -ru2 -- "rename-files: no file $f"; return 1; }
    dir=${f:h} name=${f:t}
    case $how in
      replace)  new=${name//$find/$repl} ;;
      --lower)  new=${(L)name} ;;
      --upper)  new=${(U)name:r}${${name:e}:+.${name:e}} ;;
      --date)   zstat -A stamp +mtime -- "$f"; strftime -s new '%Y-%m-%d' $stamp[1]; new="$new $name" ;;
      --number) (( i++ ))
                if [[ -n $prefix ]]; then new=$prefix-${(l:width::0:)i}${${name:e}:+.${name:e}}
                else new=${(l:width::0:)i}-$name; fi ;;
    esac
    [[ $dir != . ]] && new=$dir/$new
    [[ $new == $f ]] && continue
    if [[ -e $new && ${new:l} != ${f:l} ]] || (( ${to[(Ie)$new]} )); then
      print -ru2 -- "rename-files: skipping $f ($new already exists)"; continue
    fi
    from+=($f) to+=($new)
  done
  _tb_apply_moves rename $yes
}

_tb Files dupes "Find duplicate files (same contents) in a folder"
dupes() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: dupes [folder]   (default: here; looks inside subfolders, skips .git)
  Lists groups of files with identical contents, biggest first. Deletes nothing."; return 0; }
  local dir=${1:-.} f sum
  [[ -d $dir ]] || { print -ru2 -- "dupes: no folder $dir"; return 1; }
  local -A by_size by_hash
  local -a st same
  local -i size wasted=0 groups=0
  # Only files that share a size can match, so only those get hashed
  for f in $dir/**/*(N.D); do
    [[ $f == */.git/* ]] && continue
    zstat -A st +size -- "$f"; size=$st[1]
    (( size )) && by_size[$size]+="$f"$'\0'
  done
  for size in ${(k)by_size}; do
    same=(${(0)by_size[$size]})
    (( ${#same} > 1 )) || continue
    for f in $same; do
      sum=$(shasum -a 256 -- "$f"); sum=${sum%% *}
      by_hash[$size:$sum]+="$f"$'\0'
    done
  done
  for sum in ${(Onk)by_hash}; do
    same=(${(0)by_hash[$sum]})
    (( ${#same} > 1 )) || continue
    (( groups++ )); size=${sum%%:*}; wasted+=$(( size * (${#same} - 1) ))
    _tb_size $size; _tb_head "${#same} copies, $REPLY each"
    print -rl -- "  "${^same#./}
  done
  if (( groups )); then _tb_size $wasted; print -r -- "$groups group(s); $REPLY could be freed"
  else print -r -- "No duplicates."; fi
}

_tb Files mkzip "Zip files and folders (without .DS_Store and __MACOSX clutter)"
mkzip() {
  _tb_usage $# 1 "$1" "usage: mkzip [-o name.zip] <file or folder>...
  Makes name.zip next to the first item. extract unpacks it again." || return $(( $? - 1 ))
  local out=""
  [[ $1 == -o ]] && { out=$2; shift 2; }
  local f
  for f in "$@"; do [[ -e $f ]] || { print -ru2 -- "mkzip: no file or folder $f"; return 1; }; done
  if [[ -z $out ]]; then
    out=${1%/}.zip; local -i n=1
    while [[ -e $out ]]; do out=${1%/}-$(( ++n )).zip; done
  fi
  [[ $out == /* ]] || out=$PWD/$out
  zip -q -r -X -y "$out" "${@%/}" -x '*.DS_Store' -x '__MACOSX/*' || return
  _tb_bytes "$out"; _tb_size $REPLY
  print -r -- "${out#$PWD/}  $REPLY"
}

_tb Files extract "Unpack zip, tar, gz, bz2, xz and zst archives"
extract() {
  _tb_usage $# 1 "$1" "usage: extract <archive>...
  Unpacks into this folder: .zip .tar .tar.gz/.tgz .tar.bz2 .tar.xz .tar.zst,
  and single .gz .bz2 .xz files (keeping the original). .7z needs 7z installed." || return $(( $? - 1 ))
  local f
  for f in "$@"; do
    [[ -f $f ]] || { print -ru2 -- "extract: no file $f"; return 1; }
    case ${f:l} in
      *.tar|*.tar.gz|*.tgz|*.tar.bz2|*.tbz|*.tbz2|*.tar.xz|*.txz|*.tar.zst)
                tar -xf "$f" ;;
      *.zip)    unzip -q "$f" ;;
      *.gz)     gunzip -k "$f" ;;
      *.bz2)    bunzip2 -k "$f" ;;
      *.xz)     unxz -k "$f" ;;
      *.7z)     command -v 7z >/dev/null || { print -ru2 -- "extract: 7z isn't installed"; return 1; }
                7z x "$f" ;;
      *)        print -ru2 -- "extract: don't know how to unpack $f"; return 1 ;;
    esac || return
  done
}

_tb Files tidy-downloads "Sort a messy folder into Images, Documents, Videos, Archives..."
tidy-downloads() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: tidy-downloads [-y] [folder]   (default: ~/Downloads)
  Moves loose files into Images, Videos, Audio, Documents, Archives,
  Installers and Code folders by their type. Shows the plan and asks first."; return 0; }
  local -i yes=0
  [[ $1 == -y ]] && { yes=1; shift; }
  local dir=${1:-$HOME/Downloads} f kind
  [[ -d $dir ]] || { print -ru2 -- "tidy-downloads: no folder $dir"; return 1; }
  local -a from to
  for f in $dir/*(N.); do
    case ${f:e:l} in
      jpg|jpeg|png|gif|heic|heif|webp|avif|tif|tiff|bmp|svg|raw|cr2|nef|dng|psd|ico) kind=Images ;;
      mov|mp4|m4v|mkv|avi|webm|wmv|flv|3gp) kind=Videos ;;
      mp3|m4a|wav|aiff|aif|flac|ogg|opus|aac|caf|mid|midi) kind=Audio ;;
      pdf|doc|docx|rtf|txt|md|pages|key|numbers|ppt|pptx|xls|xlsx|csv|odt|ods|odp|epub|html|htm) kind=Documents ;;
      zip|tar|gz|tgz|bz2|xz|7z|rar|zst) kind=Archives ;;
      dmg|pkg|mpkg|iso) kind=Installers ;;
      js|ts|py|rb|go|rs|java|c|h|cpp|swift|json|yaml|yml|xml|sh|zsh|sql|ipynb) kind=Code ;;
      *) continue ;;
    esac
    local new=$dir/$kind/${f:t} base=$dir/$kind/${f:t:r} ext=${f:e}
    local -i n=1
    while [[ -e $new ]] || (( ${to[(Ie)$new]} )); do new=$base-$(( ++n )).$ext; done
    from+=($f) to+=($new)
  done
  _tb_apply_moves move $yes
}
