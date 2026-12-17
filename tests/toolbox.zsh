# tests/toolbox.zsh -- checks the toolbox (toolbox/)
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder (tests/smoke.sh does this). Tools that change settings,
# restart apps or reset permissions are checked against stand-ins for
# defaults, killall and tccutil, so nothing on the Mac changes. Exits non-zero
# on failure.

setopt extended_glob   # for the (#c8)-style patterns below
typeset -i failures=0
fail() { print -r -- "toolbox ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
has() { [[ $3 == *"$2"* ]] || fail "$1" "expected to see ${(q+)2} in:"$'\n'"$3"; }

TESTS=${${(%):-%x}:A:h}
T=~/toolbox-test
mkdir -p $T && cd $T || return 1
export TZ=UTC XDG_STATE_HOME=$T/state

# --- The menu -------------------------------------------------------------------------
expect "46 tools" 46 "$(toolbox --list | command grep -c '^  ')"
for entry in $_tb_tools; do
  name=${${entry#*$'\t'}%%$'\t'*}
  out=$($name -h 2>&1) || fail "$name -h" "status $?"
  [[ $out == usage:* ]] || fail "$name -h" "no usage: $out"
done
has "toolbox runs a tool" "SHA-256" "$(toolbox checksum hi)"
toolbox nonsense 2>/dev/null && fail "unknown tool" "should fail"
TERM=xterm-256color TTY_READY=$'\e[?1049h' perl $TESTS/tty.pl rot $'\r' -- \
      zsh -i -c "toolbox; read -z line; print -r -- \$line > $T/menu.out" >/dev/null 2>&1
expect "picking a tool puts it on the prompt" rotate-image "$(command cat $T/menu.out 2>/dev/null)"

# --- Video ------------------------------------------------------------------------------
osascript -l JavaScript $TESTS/make-video.js $T/clip.mov >/dev/null
osascript -l JavaScript $TESTS/make-video.js $T/wide.mov 1280 720 >/dev/null
if [[ -s clip.mov && -s wide.mov ]]; then
  info=$(media-info clip.mov)
  has "media-info" "Length      0:02" "$info"
  has "media-info video" "H.264, 160×120, 30 fps" "$info"
  # Each conversion takes a couple of seconds, so they run side by side (each
  # writes its own file) and are checked once they've all finished
  convert-video mp4 clip.mov >| $T/convert.out 2>&1 &
  trim-video clip.mov 0.5 1.5 >| $T/trim.out 2>&1 &
  resize-video 480p wide.mov >| $T/resize.out 2>&1 &
  # A big ProRes copy, so compressing really has something to shrink
  { avconvert -s wide.mov -p PresetAppleProRes422LPCM -o big.mov >/dev/null 2>&1
    compress-video big.mov >| $T/compress.out 2>&1 } &
  compress-video clip.mov >| $T/small.out 2>&1 &
  wait
  expect "convert-video" clip-converted.mp4 "$(<$T/convert.out)"
  [[ $(file -b clip-converted.mp4) == *MP4* ]] || fail "convert-video" "not an MP4: $(file -b clip-converted.mp4)"
  has "convert-video keeps the picture" "H.264, 160×120" "$(media-info clip-converted.mp4)"
  expect "trim-video" clip-trimmed.mov "$(<$T/trim.out)"
  has "trim-video length" "Length      0:01" "$(media-info clip-trimmed.mov)"
  has "resize-video" "wide-480p.mov" "$(<$T/resize.out)"
  has "resize-video size" "640×360" "$(media-info wide-480p.mov)"
  out=$(<$T/compress.out)
  has "compress-video" "big-small.mp4" "$out"
  has "compress-video shrinks it" "(-" "$out"
  has "compress-video makes HEVC" "HEVC, 1280×720" "$(media-info big-small.mp4 2>/dev/null)"
  has "compress-video leaves small files alone" "already small" "$(<$T/small.out)"
  [[ -e clip-small.mp4 ]] && fail "compress-video" "kept a copy bigger than the original"
  extract-audio clip.mov 2>/dev/null && fail "extract-audio" "a silent movie has no sound to extract"
  trim-video clip.mov 2 1 2>/dev/null && fail "trim-video" "an end before the start should fail"
else
  fail "test movie" "tests/make-video.js didn't write one"
fi

# --- Audio (a one-second tone written by hand as a WAV file) ------------------------------
perl -e '
  my ($rate, $n) = (22050, 22050);
  my $data = pack("s<*", map { int(8000 * sin(2 * 3.14159265 * 440 * $_ / $rate)) } 0 .. $n - 1);
  print "RIFF", pack("V", 36 + length $data), "WAVEfmt ", pack("VvvVVvv", 16, 1, 1, $rate, $rate * 2, 2, 16),
        "data", pack("V", length $data), $data;' > tone.wav
afinfo_type() { afinfo "$1" 2>/dev/null | awk '/File type ID/ {t=$NF} /Data format/ {sub(/.*Hz, /, ""); sub(/ .*/, ""); print t, $0}'; }
convert-audio m4a tone.wav >| $T/m4a.out 2>&1 &     # side by side, as for the videos
convert-audio flac tone.wav >| $T/flac.out 2>&1 &
wait
expect "convert-audio m4a" tone-converted.m4a "$(<$T/m4a.out)"
expect "convert-audio m4a is AAC" "m4af aac" "$(afinfo_type tone-converted.m4a)"
expect "convert-audio flac" tone-converted.flac "$(<$T/flac.out)"
expect "convert-audio flac is FLAC" "flac flac" "$(afinfo_type tone-converted.flac)"
convert-audio wav tone-converted.m4a >/dev/null
expect "convert-audio wav is PCM" "WAVE Int16" "$(afinfo_type tone-converted-converted.wav)"
convert-audio mp3 tone.wav 2>/dev/null && fail "convert-audio mp3" "macOS can't encode MP3"
expect "trim-audio" tone-converted-trimmed.m4a "$(trim-audio tone-converted.m4a 0.25 0.75)"
has "trim-audio length" "Length      0:00.5" "$(media-info tone-converted-trimmed.m4a)"
osascript -l JavaScript $TESTS/make-video.js $T/talk.mov 160 120 $T/tone.wav >/dev/null   # a movie with sound
has "media-info sees sound" "Audio       PCM" "$(media-info talk.mov)"
expect "extract-audio" talk-audio.m4a "$(extract-audio talk.mov)"
info=$(media-info talk-audio.m4a)
has "extract-audio is AAC audio" "Audio       AAC" "$info"
[[ $info == *Video* ]] && fail "extract-audio" "the picture came along: $info"

# --- Images ----------------------------------------------------------------------------------
sips -s format png /System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericDocumentIcon.icns --out pic.png >/dev/null
width() { sips -g pixelWidth "$1" 2>/dev/null | awk '/pixelWidth/ {print $2}'; }
size() { sips -g pixelWidth -g pixelHeight "$1" 2>/dev/null | awk '/pixel/ {printf "%s%s", s, $2; s="x"}'; }
format() { sips -g format "$1" 2>/dev/null | awk '/format/ {print $2}'; }
w=$(width pic.png)
expect "convert-image" pic-converted.jpg "$(convert-image jpg pic.png)"
expect "convert-image makes a JPEG" jpeg "$(format pic-converted.jpg)"
expect "convert-image heic" pic-converted.heic "$(convert-image heic pic.png)"
expect "convert-image makes a HEIC" heic "$(format pic-converted.heic)"
out=$(compress-image -q 30 pic-converted.jpg)
has "compress-image" "pic-converted-small.jpg" "$out"
has "compress-image shrinks it" "(-" "$out"
expect "compress-image -t heic" heic "$(compress-image -t heic pic.png >/dev/null; format pic-small.heic)"
expect "resize-image" pic-64.png "$(resize-image 64 pic.png)"
expect "resize-image size" 64 "$(width pic-64.png)"
resize-image 50% pic.png >/dev/null
expect "resize-image percent" $(( w / 2 )) "$(width pic-50pct.png)"
sips -c 100 200 pic.png --out wide.png >/dev/null   # 200 wide, 100 high
expect "rotate-image" wide-rotated.png "$(rotate-image 90 wide.png)"
expect "rotate-image turns it" 100x200 "$(size wide-rotated.png)"
expect "_tb_out never overwrites" wide-rotated-2.png "$(rotate-image flop wide.png)"
expect "flop keeps the size" 200x100 "$(size wide-rotated-2.png)"

# --- Documents -----------------------------------------------------------------------------
print -r -- "Hello from the toolbox." > doc.txt
expect "convert-doc" doc-converted.docx "$(convert-doc docx doc.txt)"
convert-doc txt doc-converted.docx >/dev/null
has "convert-doc round trip" "Hello from the toolbox." "$(command cat doc-converted-converted.txt)"

# --- Text ------------------------------------------------------------------------------------
print -r -- $'One two three. Four five!\n\nSix seven?' > words.txt
wc_out=$(wordcount words.txt)
has "wordcount words" "Words                  7" "$wc_out"
has "wordcount sentences" "Sentences              3" "$wc_out"
has "wordcount paragraphs" "Paragraphs             2" "$wc_out"
has "wordcount from a pipe" "Words                  2" "$(print hello there | wordcount)"
expect "changecase upper" "HELLO WORLD" "$(changecase upper hello world)"
expect "changecase title" "Hello Big World" "$(changecase title "hello BIG world")"
expect "changecase sentence" "Hello there. How are you?" "$(changecase sentence "HELLO THERE. how are you?")"
expect "changecase camel" "parseHtmlFile" "$(changecase camel "parse HTMLFile")"
expect "changecase pascal" "ParseHtmlFile" "$(changecase pascal parse_html_file)"
expect "changecase snake" "user_id_value" "$(changecase snake userIdValue)"
expect "changecase kebab" "my-new-post" "$(changecase kebab "My New Post!")"
expect "changecase constant" "MAX_RETRY_COUNT" "$(print maxRetryCount | changecase constant)"
if say -o said.aiff hi 2>/dev/null; then
  expect "speak -o" said.m4a "$(speak -o said.m4a "testing")"
  [[ -s said.m4a ]] || fail "speak -o" "no audio written"
fi

# --- Files -----------------------------------------------------------------------------------
mkdir -p ren && cd ren
command cp ../pic.png IMG_1.PNG; command cp ../pic.png IMG_2.PNG; print x > note.txt
rename-files -y IMG_ photo- >/dev/null
expect "rename-files find/replace" "note.txt photo-1.PNG photo-2.PNG" "$(print -r -- *)"
rename-files -y --lower >/dev/null
expect "rename-files --lower (case only)" "note.txt photo-1.png photo-2.png" "$(print -r -- *)"
rename-files -y --number trip photo-*.png >/dev/null
expect "rename-files --number" "note.txt trip-001.png trip-002.png" "$(print -r -- *)"
print y > other.txt
has "rename-files won't overwrite" "already exists" "$(rename-files -y other note 2>&1)"
expect "rename-files kept both" "x y" "$(command cat note.txt) $(command cat other.txt)"
cd $T
dupes_out=$(dupes ren)
has "dupes finds copies" "2 copies" "$dupes_out"
has "dupes names them" "ren/trip-002.png" "$dupes_out"
has "mkzip" "ren.zip" "$(mkzip ren)"
expect "mkzip contents" 5 "$(unzip -l ren.zip | tail -1 | awk '{print $2}')"
mkdir -p unpack && command mv ren.zip unpack/ && tar -czf unpack/words.tgz words.txt
( cd unpack && extract ren.zip words.tgz ) || fail "extract" "status $?"
[[ -f unpack/ren/trip-001.png && -f unpack/words.txt ]] || fail "extract" "files missing: $(cd unpack && print -r -- **/*)"
extract unpack/nothing.rar 2>/dev/null && fail "extract" "an unknown kind should fail"
mkdir -p dl/Images && touch dl/a.pdf dl/b.png dl/Images/b.png dl/c.dmg dl/d.weird dl/e.crdownload
tidy-downloads -y dl >/dev/null
tidied=(dl/Documents/a.pdf dl/Images/b-2.png dl/Images/b.png dl/Installers/c.dmg dl/d.weird dl/e.crdownload)
found=(${(f)"$(find dl -type f)"})
expect "tidy-downloads" "${(j: :)${(@o)tidied}}" "${(j: :)${(@o)found}}"

# --- Mac ---------------------------------------------------------------------------------------
has "storage <folder>" "unpack" "$(storage $T)"
mkdir -p ~/.npm && head -c 3000000 /dev/zero > ~/.npm/cache.bin
storage_out=$(storage)
has "storage" "Free:" "$storage_out"
has "storage finds space hogs" "npm cache" "$storage_out"
mkdir -p ~/Library/LaunchAgents
plutil -create xml1 ~/Library/LaunchAgents/com.example.toolbox-test.plist
plutil -insert Label -string com.example.toolbox-test ~/Library/LaunchAgents/com.example.toolbox-test.plist
plutil -insert Program -string /usr/bin/true ~/Library/LaunchAgents/com.example.toolbox-test.plist
items=$(startup-items)
has "startup-items lists launch agents" "com.example.toolbox-test" "$items"
has "startup-items shows the program" "true" "${(M)${(f)items}:#*toolbox-test*}"
expect "awake runs a command" done "$(awake print done)"
has "appcheck" "Gatekeeper     yes" "$(appcheck Calculator)"
mkdir -p Fake.app/Contents && xattr -w com.apple.quarantine "0083;00000000;Test;" Fake.app
has "appcheck sees quarantine" "Quarantined    yes" "$(appcheck $T/Fake.app)"
TERM=xterm-256color TTY_READY='[y/N]' perl $TESTS/tty.pl y -- \
  zsh -i -c "appcheck --fix $T/Fake.app" >/dev/null 2>&1
xattr -p com.apple.quarantine Fake.app >/dev/null 2>&1 && fail "appcheck --fix" "quarantine still there"

# Stand-ins: settings live in an array, and nothing restarts
typeset -gA fake_defaults
defaults() {
  local k="$2/$3" v=$5
  case $1 in
    read)   (( ${+fake_defaults[$k]} )) && print -r -- ${fake_defaults[$k]} || return 1 ;;
    write)  [[ $4 == -bool ]] && { [[ $v == true ]] && v=1 || v=0; }; fake_defaults[$k]=$v ;;
    delete) unset "fake_defaults[$k]" ;;
  esac
}
killall() { :; }
caffeinate() { exec sleep 30; }   # one process, like the real one, so present off can stop it
tccutil() { print -r -- "tccutil $*" >> $T/tccutil.log; }
screencapture() { print -r -- "screencapture $*"; [[ -n ${@[-1]} && ${@[-1]} != -* ]] && : > "${@[-1]}"; }
networkQuality() { print -r -- '{"dl_throughput": 235200000, "ul_throughput": 70200000, "responsiveness": 487.4, "base_rtt": 18}'; }
ioreg() {
  print -r -- '  |   "TimeRemaining" = 5462
  |   "ExternalConnected" = No
  |   "MaxCapacity" = 100
  |   "CurrentCapacity" = 61
  |   "CycleCount" = 51
  |   "BatteryData" = {"AppleRawMaxCapacity"=4551,"DesignCapacity"=4629,"FullyCharged"=0}
  |   "FullyCharged" = No
  |   "IsCharging" = No
  |   "DesignCycleCount9C" = 1000'
}
pmset() { [[ $2 == batt ]] && print -r -- $'Now drawing from \'Battery Power\'\n -InternalBattery-0 (id=1)\t61%; discharging; 4:56 remaining present: true'; }
system_profiler() {
  case $1 in
    SPPowerDataType) print -r -- "      Health Information:
          Cycle Count: 51
          Condition: Normal" ;;
    SPBluetoothDataType) print -r -- "      Connected:
          AirPods Pro:
              Address: 00:00:00:00:00:00
              Left Battery Level: 90%
              Right Battery Level: 80%
              Case Battery Level: 40%
          Magic Keyboard:
              Battery Level: 55%" ;;
  esac
}

fake_defaults[com.apple.dock/autohide]=0
present on >/dev/null
expect "present on hides the Dock" 1 "${fake_defaults[com.apple.dock/autohide]}"
expect "present on hides desktop icons" 0 "${fake_defaults[com.apple.finder/CreateDesktop]}"
has "present says it's on" "is on" "$(present)"
present off >/dev/null
expect "present off restores the Dock" 0 "${fake_defaults[com.apple.dock/autohide]}"
expect "present off restores desktop icons (by removing the setting)" 0 "${+fake_defaults[com.apple.finder/CreateDesktop]}"
has "tweak lists settings" "hidden-files       off" "$(tweak </dev/null)"
tweak hidden-files >/dev/null
expect "tweak switches on" 1 "${fake_defaults[com.apple.finder/AppleShowAllFiles]}"
tweak hidden-files >/dev/null
expect "tweak switches back" 0 "${fake_defaults[com.apple.finder/AppleShowAllFiles]}"
tweak dock-recents off >/dev/null
expect "tweak off" 0 "${fake_defaults[com.apple.dock/show-recents]}"
tweak dock-recents on >/dev/null
expect "tweak on = macOS default" 0 "${+fake_defaults[com.apple.dock/show-recents]}"
reset-permissions Calculator camera >/dev/null
expect "reset-permissions" "tccutil reset Camera com.apple.calculator" "$(tail -1 $T/tccutil.log)"
reset-permissions com.example.app >/dev/null
expect "reset-permissions all" "tccutil reset All com.example.app" "$(tail -1 $T/tccutil.log)"
caffeinate() { print -r -- "caffeinate $*"; }
has "awake for a while" "caffeinate -dims -t 7200" "$(awake 2h)"
has "awake minutes" "caffeinate -dims -t 1800" "$(awake 30)"
mkdir -p ~/Desktop
shot=$(screenshot -w -d 3)
has "screenshot options" "screencapture -i -w -T3 $HOME/Desktop/Screenshot " "$shot"
has "screenshot prints the file" "$HOME/Desktop/Screenshot 2" "${${(f)shot}[-1]}"
has "screenshot -f" "screencapture $T/full.png" "$(screenshot -f $T/full.png)"
has "record-screen options" "screencapture -v -V5 -g $T/rec.mov" "$(record-screen -s 5 -a $T/rec.mov)"
sp=$(speedtest)
has "speedtest download" "Download         235 Mbps" "$sp"
has "speedtest upload" "Upload           70 Mbps" "$sp"
has "speedtest responsiveness" "Responsiveness   487 RPM" "$sp"
has "speedtest history" "235 Mbps    70 Mbps         487 RPM" "$(speedtest --history)"
bat=$(battery)
has "battery charge" "Charge           61% (discharging, 4:56 left)" "$bat"
has "battery health" "Health           100% (holds 4551 mAh; 4629 when new)" "$bat"
has "battery cycles" "Cycles           51 of 1000" "$bat"
has "battery condition" "Condition        Normal" "$bat"
has "battery AirPods" "AirPods Pro (Left)           90%" "$bat"
has "battery keyboard" "Magic Keyboard               55%" "$bat"
ioreg() { print -r -- '  |   "MaxCapacity" = 5000
  |   "CurrentCapacity" = 2500
  |   "DesignCapacity" = 6000
  |   "CycleCount" = 300
  |   "IsCharging" = Yes'; }
bat=$(battery)
has "battery on Intel (mAh)" "Charge           50% (charging" "$bat"
has "battery health on Intel" "Health           83%" "$bat"
ioreg() { :; }
has "battery on a desktop Mac" "no battery" "$(battery)"
unfunction defaults killall caffeinate tccutil screencapture networkQuality ioreg pmset system_profiler

# eject-all, on a disk image mounted inside the test folder
hdiutil create -quiet -size 2m -fs HFS+ -volname ToolboxTest $T/disk.dmg \
  && mkdir -p $T/mnt && hdiutil attach -quiet -nobrowse -mountroot $T/mnt $T/disk.dmg
if [[ -d $T/mnt/ToolboxTest ]]; then
  has "eject-all" "Ejected ToolboxTest" "$(TOOLBOX_VOLUMES=$T/mnt eject-all)"
  [[ -d $T/mnt/ToolboxTest ]] && { fail "eject-all" "still mounted"; hdiutil detach -quiet $T/mnt/ToolboxTest; }
  has "eject-all with nothing left" "Nothing to eject." "$(TOOLBOX_VOLUMES=$T/mnt eject-all)"
fi

# --- Developer ---------------------------------------------------------------------------------
print -r -- '{"name":"Ada","tags":["x","y"],"n":2,"inner":{"k":"é"}}' > d.json
has "json pretty" $'{\n  "name": "Ada",' "$(json d.json)"
expect "json path" '"y"' "$(json d.json .tags.1)"
expect "json path with brackets" '"é"' "$(json d.json '.inner["k"]')"
expect "json -c" '{"name":"Ada","tags":["x","y"],"n":2,"inner":{"k":"é"}}' "$(json -c d.json)"
expect "json from a pipe" 2 "$(print '{"a":2}' | json .a)"
has "json reports bad JSON" "not valid JSON" "$(print '{bad' | json 2>&1)"
expect "b64" aGVsbG8/Pg== "$(b64 'hello?>')"
expect "b64 -u" aGVsbG8_Pg "$(b64 -u 'hello?>')"
expect "b64 -d (url-safe, no padding)" 'hello?>' "$(b64 -d aGVsbG8_Pg)"
expect "b64 file round trip" "$(command cat d.json)" "$(b64 d.json | b64 -d)"
has "checksum" "SHA-256  2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824" "$(checksum hello)"
has "checksum match" "✓ matches the MD5" "$(checksum hello 5D41402ABC4B2A76B9719D911017C592)"
checksum hello nope >/dev/null && fail "checksum mismatch" "should fail"
[[ $(uuid) == [0-9a-f](#c8)-[0-9a-f](#c4)-[0-9a-f](#c4)-[0-9a-f](#c4)-[0-9a-f](#c12) ]] || fail "uuid" "$(uuid)"
expect "uuid count" 3 "$(uuid 3 | wc -l | tr -d ' ')"
token=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJhZGEiLCJleHAiOjE3MTQ1ODEwMDB9.sig
jwt_out=$(jwt $token)
has "jwt payload" '"sub": "ada"' "$jwt_out"
has "jwt expiry" "Expires     2024-05-01 16:30:00 UTC" "$jwt_out"
has "epoch to date" "UTC          2024-05-01T16:30:00Z" "$(epoch 1714581000)"
has "epoch milliseconds" "Seconds      1714581000" "$(epoch 1714581000123)"
has "epoch from a date" "Seconds      1714581000" "$(epoch 2024-05-01 16:30)"
has "epoch from ISO with Z" "Seconds      1714581000" "$(TZ=America/New_York epoch 2024-05-01T16:30:00.000Z)"
compare d.json d.json >/dev/null || fail "compare same" "status $?"
compare "one two" "one three" >/dev/null && fail "compare different" "should return 1"
has "compare shows changes" "+one three" "$(compare "one two" "one three")"
re_out=$(regex '([a-z]+)@([a-z.]+)' "write to ada@x.org")
has "regex match" "Match 1 (line 1): 'ada@x.org'" "$re_out"
has "regex groups" "group 2: 'x.org'" "$re_out"
regex 'zzz' abc >/dev/null && fail "regex no match" "should fail"
has "regex bad pattern" "invalid pattern" "$(regex '(' abc 2>&1)"
expect "cleanlink" "https://example.com/a?id=5#top" "$(cleanlink 'https://example.com/a?utm_source=x&id=5&fbclid=abc#top')"
expect "cleanlink keeps clean links" "https://example.com/" "$(cleanlink https://example.com/)"
expect "cleanlink Amazon" "https://www.amazon.com/dp/B0X?keywords=a" "$(cleanlink 'https://www.amazon.com/dp/B0X/ref=sr_1_1?keywords=a&utm_medium=x')"
expect "cleanlink YouTube" "https://youtu.be/abc?t=42" "$(cleanlink 'https://youtu.be/abc?si=xyz&t=42')"
has "uni" "U+200B   E2 80 8B     ZERO WIDTH SPACE" "$(uni $'a​')"
has "uni emoji" "U+1F600  F0 9F 98 80  GRINNING FACE" "$(uni 😀)"
expect "lorem words" 12 "$(lorem 12 -w | wc -w | tr -d ' ')"
has "lorem starts as usual" "Lorem ipsum dolor sit amet" "$(lorem)"
expect "lorem paragraphs" 5 "$(lorem 3 | wc -l | tr -d ' ')"   # 3 paragraphs, 2 blank lines
pw=$(genpass 32)
(( ${#pw} == 32 )) && [[ $pw == *[a-z]* && $pw == *[A-Z]* && $pw == *[0-9]* && $pw == *[^A-Za-z0-9]* ]] || fail "genpass" "$pw"
[[ $(genpass 16 --no-symbols) == [A-Za-z0-9](#c16) ]] || fail "genpass --no-symbols" "has symbols"
[[ $(genpass --words 4) == [a-z]##-[a-z]##-[a-z]##-[a-z]##-[0-9] ]] || fail "genpass --words" "$(genpass --words 4)"
print -r -- $'name,age,note\nAda,36,"likes ""math"", logic"\nBob,007,"two\nlines"' > p.csv
cj=$(csvjson p.csv)
has "csvjson numbers" '"age": 36' "$cj"
has "csvjson keeps leading zeros as text" '"age": "007"' "$cj"
has "csvjson quotes" '"note": "likes \"math\", logic"' "$cj"
print -r -- $cj > p.json
expect "csvjson round trip" "$(command cat p.csv)" "$(csvjson p.json)"

cd ~
(( failures == 0 ))
