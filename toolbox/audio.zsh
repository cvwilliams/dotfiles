# toolbox/audio.zsh -- Audio tools: avconvert and afconvert
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Audio trim-audio "Cut audio (or a video's sound) to a start and end time"
trim-audio() {
  _tb_usage $# 2 "$1" "usage: trim-audio <audio or video> <start> [end]
  Times are seconds or m:ss. Saves name-trimmed.m4a." || return $(( $? - 1 ))
  _tb_av_trim trim-audio PresetAppleM4A m4a "$@"
}

_tb Audio extract-audio "Save the sound from a video as an M4A file"
extract-audio() {
  _tb_usage $# 1 "$1" "usage: extract-audio <video>...
  Saves the soundtrack as name-audio.m4a (AAC)." || return $(( $? - 1 ))
  local f
  for f in "$@"; do
    _tb_out "$f" audio m4a
    avconvert -s "$f" -p PresetAppleM4A -o "$REPLY" >/dev/null 2>&1 \
      || { print -ru2 -- "extract-audio: $f has no sound macOS can read"; return 1; }
    print -r -- "$REPLY"
  done
}

_tb Audio convert-audio "Change audio to M4A, ALAC, WAV, AIFF, CAF or FLAC"
convert-audio() {
  _tb_usage $# 2 "$1" "usage: convert-audio <m4a|alac|wav|aiff|caf|flac> <audio>...
  m4a is AAC (small); alac is Apple Lossless in an .m4a. macOS can read MP3
  but can't make it." || return $(( $? - 1 ))
  local kind=${1:l} f ext; shift
  local -a opts
  case $kind in
    m4a|aac) opts=(-f m4af -d aac) ext=m4a ;;
    alac)    opts=(-f m4af -d alac) ext=m4a ;;
    wav)     opts=(-f WAVE -d LEI16) ext=wav ;;
    aiff|aif) opts=(-f AIFF -d BEI16) ext=aiff ;;
    caf)     opts=(-f caff -d aac) ext=caf ;;
    flac)    opts=(-f flac -d flac) ext=flac ;;
    mp3)     print -ru2 -- "convert-audio: macOS can play MP3 but has no MP3 encoder; m4a is the usual choice"; return 1 ;;
    *)       print -ru2 -- "convert-audio: can make m4a, alac, wav, aiff, caf or flac"; return 1 ;;
  esac
  for f in "$@"; do
    _tb_out "$f" converted $ext
    afconvert $opts "$f" "$REPLY" 2>/dev/null || { command rm -f "$REPLY"; print -ru2 -- "convert-audio: couldn't convert $f"; return 1; }
    print -r -- "$REPLY"
  done
}
