# toolbox/video.zsh -- Video tools: avconvert (AVFoundation), screencapture
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Video record-screen "Record the screen to a movie, with sound if you like"
record-screen() {
  local usage="usage: record-screen [-s seconds] [-a] [-k] [file.mov]
  Records the whole screen until you press Ctrl-C (or for -s seconds).
  -a  include sound from the microphone   -k  show clicks
  Saved to the Desktop unless you name a file. macOS asks once to allow
  your terminal to record the screen."
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  local -a opts=(-v)
  while [[ $1 == -* ]]; do
    case $1 in
      -s) opts+=(-V$2); shift ;;
      -a) opts+=(-g) ;;
      -k) opts+=(-k) ;;
      *)  print -ru2 -- $usage; return 1 ;;
    esac
    shift
  done
  local file=${1:-$HOME/Desktop/Recording $(strftime '%Y-%m-%d at %H.%M.%S' $EPOCHSECONDS).mov}
  print -r -- "Recording to $file (Ctrl-C stops)"
  screencapture $opts "$file" && print -r -- "$file"
}

_tb Video compress-video "Make videos much smaller (HEVC, up to 1080p)"
compress-video() {
  _tb_usage $# 1 "$1" "usage: compress-video [--720] <video>...
  Saves a smaller copy of each video (name-small.mp4): HEVC at up to
  1920×1080, or H.264 at up to 1280×720 with --720 (plays everywhere)." || return $(( $? - 1 ))
  local preset=PresetHEVC1920x1080 f
  [[ $1 == --720 ]] && { preset=Preset1280x720; shift; }
  for f in "$@"; do
    _tb_out "$f" small mp4
    [[ -t 1 ]] && print -rn -- "Compressing ${f:t}..."$'\r'
    avconvert -s "$f" -p $preset -o "$REPLY" >/dev/null 2>&1
    [[ -t 1 ]] && print -rn -- $'\e[2K'
    [[ -s $REPLY ]] && _tb_report "$f" "$REPLY" smaller || { print -ru2 -- "compress-video: couldn't convert $f"; return 1; }
  done
}

_tb Video convert-video "Change a video to MP4, MOV or M4V (no re-encoding when it can)"
convert-video() {
  _tb_usage $# 2 "$1" "usage: convert-video <mp4|mov|m4v> <video>...
  Copies the picture and sound into the new kind of file without re-encoding
  when possible, so it's fast and loses nothing." || return $(( $? - 1 ))
  local ext=${1:l} f; shift
  [[ $ext == (mp4|mov|m4v) ]] || { print -ru2 -- "convert-video: can make mp4, mov or m4v (not $ext)"; return 1; }
  for f in "$@"; do
    _tb_out "$f" converted $ext
    avconvert -s "$f" -p PresetPassthrough -o "$REPLY" >/dev/null 2>&1 \
      || avconvert -s "$f" -p PresetHighestQuality -o "$REPLY" >/dev/null 2>&1 \
      || { print -ru2 -- "convert-video: couldn't convert $f"; return 1; }
    print -r -- "$REPLY"
  done
}

_tb Video resize-video "Scale videos down to 480p, 540p, 720p, 1080p or 4K"
resize-video() {
  _tb_usage $# 2 "$1" "usage: resize-video <480|540|720|1080|2160> <video>...
  Saves name-720p.mov etc., keeping the shape of the picture." || return $(( $? - 1 ))
  local size=${1%p} preset f; shift
  case $size in
    480) preset=Preset640x480 ;;   540) preset=Preset960x540 ;;
    720) preset=Preset1280x720 ;;  1080) preset=Preset1920x1080 ;;
    2160|4k|4K) preset=Preset3840x2160 size=2160 ;;
    *) print -ru2 -- "resize-video: sizes are 480, 540, 720, 1080 or 2160"; return 1 ;;
  esac
  for f in "$@"; do
    _tb_out "$f" ${size}p mov
    avconvert -s "$f" -p $preset -o "$REPLY" >/dev/null 2>&1 || { print -ru2 -- "resize-video: couldn't resize $f"; return 1; }
    _tb_report "$f" "$REPLY"
  done
}

_tb Video trim-video "Cut a video to a start and end time, without re-encoding"
trim-video() {
  _tb_usage $# 2 "$1" "usage: trim-video <video> <start> [end]
  Times are seconds or m:ss (1:30). Without an end, keeps everything after
  the start. Saves name-trimmed with the same type." || return $(( $? - 1 ))
  _tb_av_trim trim-video PresetPassthrough "" "$@"
}

_tb Video media-info "Length, size, codecs, resolution and frame rate of a video or audio file"
media-info() {
  _tb_usage $# 1 "$1" "usage: media-info <video or audio>..." || return $(( $? - 1 ))
  local f
  for f in "$@"; do
    [[ -f $f ]] || { print -ru2 -- "media-info: no file $f"; return 1; }
    _tb_bytes "$f"; _tb_size $REPLY
    _tb_js '
ObjC.import("AVFoundation"); ObjC.import("CoreMedia");
function fourcc(n) { var s = ""; for (var i = 3; i >= 0; i--) s += String.fromCharCode((n >> (8 * i)) & 255); return s.trim(); }
var names = { avc1: "H.264", hvc1: "HEVC", hev1: "HEVC", ap4h: "ProRes 4444", apcn: "ProRes 422", "aac": "AAC",
  alac: "Apple Lossless", lpcm: "PCM", "mp4a": "AAC", ".mp3": "MP3", ac_3: "AC-3", "ec-3": "E-AC-3", jpeg: "Motion JPEG", flac: "FLAC", opus: "Opus" };
function time(s) { var m = Math.floor(s / 60), h = Math.floor(m / 60); s = s - m * 60;
  var ss = (s < 10 ? "0" : "") + s.toFixed(s % 1 ? 1 : 0); return h ? h + ":" + ("0" + (m % 60)).slice(-2) + ":" + ss : m + ":" + ss; }
function run(argv) {
  var a = $.NSClassFromString("AVURLAsset").URLAssetWithURLOptions($.NSURL.fileURLWithPath(argv[0]), $());
  var secs = $.CMTimeGetSeconds(a.duration), out = [argv[0], "  Length      " + time(secs), "  File size   " + argv[1]];
  var t = a.tracks;
  if (!t.count) die("media-info: " + argv[0] + " has no video or audio that macOS can read");
  for (var i = 0; i < t.count; i++) {
    var tr = t.objectAtIndex(i), kind = tr.mediaType.js, f = tr.formatDescriptions, codec = "";
    if (f.count) { codec = fourcc($.CMFormatDescriptionGetMediaSubType(f.objectAtIndex(0))); codec = names[codec] || codec; }
    var rate = tr.estimatedDataRate > 0 ? Math.round(tr.estimatedDataRate / 1000) + " kbit/s" : "";
    if (kind == "vide") {
      var s = tr.naturalSize;
      out.push("  Video       " + [codec, Math.round(s.width) + "×" + Math.round(s.height),
        tr.nominalFrameRate ? +tr.nominalFrameRate.toFixed(2) + " fps" : "", rate].filter(String).join(", "));
    } else if (kind == "soun") {
      out.push("  Audio       " + [codec, rate].filter(String).join(", "));
    }
  }
  return out.join("\n");
}' "${f:A}" "$REPLY" || return
  done
}
