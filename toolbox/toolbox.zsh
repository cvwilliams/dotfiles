# toolbox/toolbox.zsh -- everyday Mac tools built only from what ships with macOS
#
# Tools that make files write new ones next to the originals and never
# overwrite anything. Tools that rename, move or eject things ask first.
#
# This file has the shared helpers and the toolbox command, then loads one
# file per category (video.zsh, audio.zsh, ...). The order they load in is the
# order of the toolbox menu.

zmodload -F zsh/stat b:zstat
zmodload zsh/datetime

typeset -ga _tb_tools=()   # "category<TAB>name<TAB>description", in menu order
_tb() { _tb_tools+=("$1"$'\t'"$2"$'\t'"$3"); }

# ==============================================================================
# HELPERS
# ==============================================================================

# Prints the usage for -h (status 1) or when arguments are missing (to stderr,
# status 2). Tools call it as: _tb_usage ... || return $(( $? - 1 ))
_tb_usage() {   # _tb_usage <arg count> <minimum> <first arg> <text>
  if [[ $3 == (-h|--help) ]]; then print -r -- "$4"; return 1; fi
  if (( $1 < $2 )); then print -ru2 -- "$4"; return 2; fi
  return 0
}

# A new file name next to <file>: photo.jpg -> photo-small.jpg, then
# photo-small-2.jpg if that exists
_tb_out() {     # _tb_out <file> <tag> [new extension] -> REPLY
  local base=${1:r} ext=${3-${1:e}} n=1
  [[ $1 == */* ]] || base=./$base
  REPLY=$base-$2${ext:+.$ext}
  while [[ -e $REPLY ]]; do REPLY=$base-$2-$(( ++n ))${ext:+.$ext}; done
  REPLY=${REPLY#./}
}

# Sizes as Finder shows them: 950 bytes, 12 KB, 3.4 MB, 1.2 GB
_tb_size() {    # _tb_size <bytes> -> REPLY
  local -F b=$1
  if   (( b >= 1e9 )); then printf -v REPLY '%.1f GB' $(( b / 1e9 ))
  elif (( b >= 1e6 )); then printf -v REPLY '%.1f MB' $(( b / 1e6 ))
  elif (( b >= 1e3 )); then printf -v REPLY '%.0f KB' $(( b / 1e3 ))
  else REPLY="${1%.*} bytes"; fi
}
_tb_bytes() { local -a s; zstat -A s +size -- "$1" 2>/dev/null && REPLY=${s[1]} || REPLY=0; }

# "<new file>  2.1 MB → 740 KB (-64%)". With "smaller", a result that isn't
# smaller than the original is deleted again: the original is already small.
_tb_report() {  # _tb_report <original> <new file> [smaller]
  local -i a b
  _tb_bytes "$1"; a=$REPLY; _tb_bytes "$2"; b=$REPLY
  local sa sb pct=""
  _tb_size $a; sa=$REPLY; _tb_size $b; sb=$REPLY
  if [[ $3 == smaller ]] && (( b >= a )); then
    command rm -f -- "$2"
    print -r -- "$1 is already small ($sa); compressing it wouldn't help"
    return 0
  fi
  (( a > 0 )) && pct=" ($(( (b - a) * 100 / a ))%)"
  print -r -- "$2  $sa → $sb$pct"
}

# Seconds from 90, 1:30, 1:02:03 or 12.5
_tb_secs() {    # _tb_secs <time> -> REPLY
  setopt local_options extended_glob
  [[ $1 == [0-9.:]## && $1 != *::* ]] || { print -ru2 -- "not a time: $1 (use seconds or m:ss)"; return 1; }
  local p s=0
  for p in ${(s.:.)1}; do s=$(( s * 60 + p )); done
  REPLY=$s
}

# A yes/no question on the terminal
_tb_confirm() { # _tb_confirm <question>
  local answer
  read -q "answer?$1 [y/N] " </dev/tty; local ok=$?
  print
  return ok
}

# Bold headings when writing to a terminal
_tb_head() { if [[ -t 1 ]]; then print -r -- $'\e[1m'"$1"$'\e[0m'; else print -r -- "$1"; fi; }

# Run JavaScript (with Apple's frameworks) through osascript. The script's
# run(argv) gets the arguments; die() reports an error on stderr.
_tb_js() {      # _tb_js <script> [args...]
  local js=$1; shift
  osascript -l JavaScript -e 'ObjC.import("Foundation"); ObjC.import("stdlib");
function die(m) { $.NSFileHandle.fileHandleWithStandardError.writeData($(m + "\n").dataUsingEncoding(4)); $.exit(1); }
function readText(p) { var s = $.NSString.stringWithContentsOfFileEncodingError(p, 4, null); if (s.isNil()) die("can'"'"'t read " + p + " as text"); return s.js; }
'"$js" -- "$@"
}

# Input for text tools: the named file, the words given, or what's piped in
_tb_input() {   # _tb_input [file | words...] -> REPLY
  if (( $# == 1 )) && [[ -f $1 ]]; then REPLY=$(<"$1")
  elif (( $# )); then REPLY="$*"
  elif [[ ! -t 0 ]]; then REPLY=$(command cat)
  else return 1; fi
}

# Trim with avconvert; shared by trim-video and trim-audio
_tb_av_trim() { # _tb_av_trim <tool> <preset> <new extension or ""> <file> <start> [end]
  local tool=$1 preset=$2 ext=$3 file=$4 start end
  [[ -f $file ]] || { print -ru2 -- "$tool: no file $file"; return 1; }
  _tb_secs $5 || return; start=$REPLY
  local -a opts=(--start $start)
  if [[ -n $6 ]]; then
    _tb_secs $6 || return; end=$REPLY
    (( end > start )) || { print -ru2 -- "$tool: the end must be after the start"; return 1; }
    opts+=(--duration $(( end - start )))
  fi
  _tb_out "$file" trimmed ${ext:-${file:e}}
  avconvert -s "$file" -p $preset -o "$REPLY" $opts >/dev/null 2>&1 \
    || { print -ru2 -- "$tool: couldn't trim $file"; return 1; }
  print -r -- "$REPLY"
}

# ==============================================================================
# TOOLBOX: browse and run the tools
# ==============================================================================
toolbox() {
  local entry cat name desc last=""
  case $1 in
    -h|--help)
      print -r -- "toolbox              pick a tool (Enter puts it on your prompt)
toolbox <tool> ...   run a tool
toolbox --list       list every tool; each tool also explains itself with -h"
      return 0 ;;
    --list|"")
      if [[ -z $1 && -t 0 && -t 1 ]]; then
        entry=$(print -l -- $_tb_tools | pick --columns 3 --prompt "toolbox> ") || return 0
        name=${${entry#*$'\t'}%%$'\t'*}
        print -z -- "$name "
        return 0
      fi
      for entry in $_tb_tools; do
        cat=${entry%%$'\t'*} name=${${entry#*$'\t'}%%$'\t'*} desc=${entry##*$'\t'}
        if [[ $cat != $last ]]; then [[ -n $last ]] && print; _tb_head $cat; last=$cat; fi
        printf '  %-18s %s\n' $name $desc
      done
      return 0 ;;
  esac
  name=$1; shift
  if [[ ${(F)_tb_tools} == *$'\t'$name$'\t'* ]]; then "$name" "$@"
  else print -ru2 -- "toolbox: no tool called $name (toolbox --list shows them)"; return 1; fi
}

# ==============================================================================
# THE TOOLS
# ==============================================================================
() {
  local f
  for f in video audio images documents text files mac developer; do
    source ${${(%):-%x}:A:h}/$f.zsh
  done
}
unfunction _tb
