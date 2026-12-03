# toolbox/images.zsh -- Image tools: sips and screencapture
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Images screenshot "Screenshot an area, a window or the whole screen"
screenshot() {
  local usage="usage: screenshot [-w | -f] [-d seconds] [-c] [file]
  Drag to choose an area (Space switches to picking a window).
  -w  pick a window   -f  the whole screen   -d  wait first   -c  to the clipboard
  Saved where macOS saves screenshots (usually the Desktop) unless you name a file."
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  local -a opts=(-i)
  local clip=0
  while [[ $1 == -* ]]; do
    case $1 in
      -w) opts=(-i -w) ;;
      -f) opts=() ;;
      -d) opts+=(-T$2); shift ;;
      -c) clip=1 ;;
      *)  print -ru2 -- $usage; return 1 ;;
    esac
    shift
  done
  if (( clip )); then screencapture $opts -c; return; fi
  local dir=$(defaults read com.apple.screencapture location 2>/dev/null)
  local file=${1:-${${dir:-$HOME/Desktop}/#\~/$HOME}/Screenshot $(strftime '%Y-%m-%d at %H.%M.%S' $EPOCHSECONDS).png}
  screencapture $opts "$file" && [[ -e $file ]] && print -r -- "$file"
}

_tb_img_kind() { # normalize a format name for sips -> REPLY (and the extension in ext)
  case ${1:l} in
    jpg|jpeg) REPLY=jpeg ext=jpg ;;
    tif|tiff) REPLY=tiff ext=tiff ;;
    png|heic|gif|bmp|pdf|avif|ico|icns|psd) REPLY=${1:l} ext=${1:l} ;;
    *) return 1 ;;
  esac
}

_tb Images convert-image "Change images to JPG, PNG, HEIC, AVIF, TIFF, GIF, BMP or PDF"
convert-image() {
  _tb_usage $# 2 "$1" "usage: convert-image <jpg|png|heic|avif|tiff|gif|bmp|pdf> <image>..." || return $(( $? - 1 ))
  local ext f
  _tb_img_kind $1 || { print -ru2 -- "convert-image: can't make $1 images"; return 1; }
  local kind=$REPLY; shift
  for f in "$@"; do
    _tb_out "$f" converted $ext
    sips -s format $kind "$f" --out "$REPLY" >/dev/null 2>&1 || { print -ru2 -- "convert-image: couldn't convert $f"; return 1; }
    print -r -- "$REPLY"
  done
}

_tb Images compress-image "Make photos smaller (JPG, HEIC or AVIF at a quality you choose)"
compress-image() {
  _tb_usage $# 1 "$1" "usage: compress-image [-q 1-100] [-t jpg|heic|avif] <image>...
  Saves name-small.jpg at quality 70 unless you choose otherwise. HEIC and
  AVIF are smaller still but don't open everywhere." || return $(( $? - 1 ))
  local -i q=70
  local kind=jpeg ext=jpg f
  while [[ $1 == -* ]]; do
    case $1 in
      -q) q=$2; shift ;;
      -t) _tb_img_kind $2 && [[ $REPLY == (jpeg|heic|avif) ]] || { print -ru2 -- "compress-image: -t is jpg, heic or avif"; return 1; }
          kind=$REPLY; shift ;;
      *)  print -ru2 -- "compress-image: unknown option $1"; return 1 ;;
    esac
    shift
  done
  (( q >= 1 && q <= 100 )) || { print -ru2 -- "compress-image: quality is 1 to 100"; return 1; }
  for f in "$@"; do
    _tb_out "$f" small $ext
    sips -s format $kind -s formatOptions $q "$f" --out "$REPLY" >/dev/null 2>&1 || { print -ru2 -- "compress-image: couldn't read $f"; return 1; }
    _tb_report "$f" "$REPLY" smaller
  done
}

_tb Images resize-image "Scale images to fit a size in pixels, or by a percentage"
resize-image() {
  _tb_usage $# 2 "$1" "usage: resize-image <pixels | percent%> <image>...
  1200 fits each image within 1200×1200 (longest side 1200), keeping its
  shape; 50% halves it. Saves name-1200.jpg or name-50pct.jpg." || return $(( $? - 1 ))
  local size=$1 f; shift
  local -a dims
  [[ $size == <1->(|%) ]] || { print -ru2 -- "resize-image: give a size in pixels (1200) or a percentage (50%)"; return 1; }
  for f in "$@"; do
    if [[ $size == *% ]]; then
      dims=(${(f)"$(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixel/ {print $2}')"})
      (( ${#dims} == 2 )) || { print -ru2 -- "resize-image: couldn't read $f"; return 1; }
      _tb_out "$f" ${size%\%}pct
      local -i side=$(( (dims[1] > dims[2] ? dims[1] : dims[2]) * ${size%\%} / 100 ))
      sips -Z $side "$f" --out "$REPLY" >/dev/null 2>&1
    else
      _tb_out "$f" $size
      sips -Z $size "$f" --out "$REPLY" >/dev/null 2>&1
    fi || { print -ru2 -- "resize-image: couldn't resize $f"; return 1; }
    print -r -- "$REPLY"
  done
}

_tb Images rotate-image "Rotate images, or flip them"
rotate-image() {
  _tb_usage $# 2 "$1" "usage: rotate-image <90|180|270|-90|flip|flop> <image>...
  Angles turn clockwise; flip turns upside down (mirror top to bottom),
  flop mirrors left to right. Saves name-rotated." || return $(( $? - 1 ))
  local how=$1 f; shift
  local -a opts
  case $how in
    -90) opts=(-r 270) ;;
    90|180|270) opts=(-r $how) ;;
    flip) opts=(-f vertical) ;;
    flop|mirror) opts=(-f horizontal) ;;
    *) print -ru2 -- "rotate-image: use 90, 180, 270, -90, flip or flop"; return 1 ;;
  esac
  for f in "$@"; do
    _tb_out "$f" rotated
    sips $opts "$f" --out "$REPLY" >/dev/null 2>&1 || { print -ru2 -- "rotate-image: couldn't read $f"; return 1; }
    print -r -- "$REPLY"
  done
}
