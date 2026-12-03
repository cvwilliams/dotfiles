# toolbox/text.zsh -- Text and speech tools: say, and zsh itself
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Text speak "Read text or a file aloud, or save it as audio"
speak() {
  local usage="usage: speak [-v voice] [-r words-per-minute] [-o file.m4a|.aiff|.wav] <text or file>
  speak --voices    list the voices (more in System Settings › Accessibility › Spoken Content)"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  [[ $1 == --voices ]] && { say -v '?'; return; }
  local -a opts
  local out=""
  while [[ $1 == -* ]]; do
    case $1 in
      -v) opts+=(-v "$2"); shift ;;
      -r) opts+=(-r "$2"); shift ;;
      -o) out=$2; shift ;;
      *)  print -ru2 -- $usage; return 1 ;;
    esac
    shift
  done
  if [[ -n $out ]]; then
    case ${out:e:l} in
      m4a) opts+=(-o "$out" --data-format=aac) ;;
      wav) opts+=(-o "$out" --file-format=WAVE --data-format=LEI16) ;;
      aiff|aif) opts+=(-o "$out") ;;
      *) print -ru2 -- "speak: save as .m4a, .wav or .aiff"; return 1 ;;
    esac
  fi
  if (( $# == 1 )) && [[ -f $1 ]]; then say $opts -f "$1"
  elif (( $# )); then say $opts -- "$*"
  elif [[ ! -t 0 ]]; then say $opts -f -
  else print -ru2 -- $usage; return 1; fi
  [[ -z $out ]] || print -r -- "$out"
}

_tb Text wordcount "Words, characters, sentences and reading time"
wordcount() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: wordcount [file | text]   (or pipe text in)"; return 0; }
  _tb_input "$@" || { print -ru2 -- "usage: wordcount [file | text]   (or pipe text in)"; return 1; }
  setopt local_options extended_glob
  local text=$REPLY x
  local -a words=(${=text}) sentences=(${(s:.:)${text//[?!]/.}}) lines=("${(@f)text}")
  local -a paras=(${(ps:\n\n:)${text//$'\n'[[:blank:]]##$'\n'/$'\n\n'}})
  local -i nw=${#words} nc=${#text} ns=${#${text//[[:space:]]/}} nl=${#lines} nsent=0 np=0
  for x in $sentences; do [[ $x == *[[:alnum:]]* ]] && (( nsent++ )); done
  for x in $paras; do [[ $x == *[[:alnum:]]* ]] && (( np++ )); done
  (( nw )) || nl=0
  printf '%-22s %s\n' Words $nw Characters $nc "Characters (no spaces)" $ns Sentences $nsent Paragraphs $np Lines $nl
  _tb_minutes $nw 238; printf '%-22s %s\n' "Reading time" $REPLY
  _tb_minutes $nw 150; printf '%-22s %s\n' "Speaking time" $REPLY
}
_tb_minutes() { # _tb_minutes <words> <words per minute> -> REPLY
  local -i sec=$(( $1 * 60 / $2 ))
  (( sec < 60 )) && REPLY="$sec sec" || REPLY="$(( (sec + 30) / 60 )) min"
}

_tb Text changecase "UPPER, lower, Title, Sentence, camelCase, snake_case, kebab-case..."
changecase() {
  local usage="usage: changecase <style> [text | file]   (or pipe text in)
  styles: upper lower title sentence camel pascal snake kebab constant"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  [[ -n $1 ]] || { print -ru2 -- $usage; return 1; }
  setopt local_options extended_glob
  local style=$1; shift
  _tb_input "$@" || { print -ru2 -- $usage; return 1; }
  local text=$REPLY out="" w
  local -a parts
  case $style in
    upper)    out=${(U)text} ;;
    lower)    out=${(L)text} ;;
    title)
              for w in ${(s: :)text}; do out+=${(U)w[1]}${(L)w[2,-1]}" "; done; out=${out% } ;;
    sentence) local -i cap=1 i
              text=${(L)text}
              for (( i = 1; i <= ${#text}; i++ )); do
                w=${text[i]}
                if (( cap )) && [[ $w == [[:alpha:]] ]]; then out+=${(U)w}; cap=0
                else out+=$w; [[ $w == [.!?] ]] && cap=1; fi
              done ;;
    camel|pascal|snake|kebab|constant)
              # split on anything that isn't a letter or digit, and where a
              # capital starts a new word: fooBar -> foo Bar, HTMLFile -> HTML File
              local before=""
              while [[ $text != $before ]]; do   # repeat: matches can't overlap
                before=$text
                text=${text//(#b)([[:lower:][:digit:]])([[:upper:]][[:lower:]])/$match[1] $match[2]}
                text=${text//(#b)([[:upper:]])([[:upper:]][[:lower:]])/$match[1] $match[2]}
              done
              parts=(${=${text//[^[:alnum:]]/ }})
              parts=(${(L)parts})
              case $style in
                camel)    out=${parts[1]}; for w in ${parts[2,-1]}; do out+=${(U)w[1]}${w[2,-1]}; done ;;
                pascal)   for w in $parts; do out+=${(U)w[1]}${w[2,-1]}; done ;;
                snake)    out=${(j:_:)parts} ;;
                kebab)    out=${(j:-:)parts} ;;
                constant) out=${(U)${(j:_:)parts}} ;;
              esac ;;
    *) print -ru2 -- $usage; return 1 ;;
  esac
  print -r -- $out
}
