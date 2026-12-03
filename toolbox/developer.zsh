# toolbox/developer.zsh -- Developer tools, mostly JavaScript run by osascript
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Developer json "Pretty-print, check and pick values out of JSON"
json() {
  local usage="usage: json [-c] [file] [.path]     (or pipe JSON in)
  Checks the JSON and prints it neatly (in color in a terminal); -c prints it
  on one line. A path picks out a value: json data.json .items.0.name"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  local compact=0 file="" query="" color=0
  while (( $# )); do
    case $1 in
      -c) compact=1 ;;
      *)  if [[ $1 == .* && ! -e $1 ]]; then query=$1; else file=$1; fi ;;
    esac
    shift
  done
  [[ -t 1 ]] && color=1
  local tmp=""
  if [[ -z $file ]]; then
    [[ -t 0 ]] && { print -ru2 -- $usage; return 1; }
    tmp=$(mktemp) && command cat > $tmp && file=$tmp
  fi
  [[ -f $file ]] || { print -ru2 -- "json: no file $file"; return 1; }
  _tb_js '
function run(argv) {
  var text = readText(argv[0]), data;
  try { data = JSON.parse(text); } catch (e) {
    var m = /position (\d+)/.exec(e.message), where = "";
    if (m) { var before = text.slice(0, +m[1]).split("\n"); where = " (line " + before.length + ", column " + (before[before.length - 1].length + 1) + ")"; }
    die("json: not valid JSON" + where + ": " + e.message.replace(/^JSON Parse error: /, ""));
  }
  if (argv[1]) {
    var parts = (argv[1].match(/[^.\[\]]+/g) || []).map(function (p) { return p.replace(/^["\x27]|["\x27]$/g, ""); });
    for (var i = 0; i < parts.length; i++) {
      if (data === null || typeof data !== "object" || !(parts[i] in data)) die("json: nothing at " + argv[1]);
      data = data[parts[i]];
    }
  }
  if (argv[2] == "1") return JSON.stringify(data);
  if (argv[3] != "1") return JSON.stringify(data, null, 2);
  var c = { key: "\x1b[34m", str: "\x1b[32m", num: "\x1b[33m", lit: "\x1b[35m", off: "\x1b[0m" };
  return JSON.stringify(data, null, 2).replace(/("(?:\\.|[^"\\])*")(\s*:)?|\b(true|false|null)\b|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/g,
    function (m, s, colon, lit) {
      if (s) return (colon ? c.key : c.str) + s + c.off + (colon || "");
      return (lit ? c.lit : c.num) + m + c.off;
    });
}' "$file" "$query" $compact $color
  local rc=$?
  [[ -n $tmp ]] && command rm -f -- $tmp
  return rc
}

_tb Developer b64 "Base64 encode or decode text or files (URL-safe too)"
b64() {
  local usage="usage: b64 [-d] [-u] [text | file]   (or pipe data in)
  -d decodes; -u uses the URL-safe alphabet (- and _ , no padding)"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  setopt local_options extended_glob
  local decode=0 url=0
  while [[ $1 == -[du]## ]]; do
    [[ $1 == *d* ]] && decode=1
    [[ $1 == *u* ]] && url=1
    shift
  done
  local data
  if (( decode )); then
    if (( $# == 1 )) && [[ -f $1 ]]; then data=$(<"$1"); elif (( $# )); then data="$*"
    elif [[ ! -t 0 ]]; then data=$(command cat); else print -ru2 -- $usage; return 1; fi
    data=${data//[[:space:]]/}
    (( url )) || [[ $data == *[-_]* ]] && data=${${data//-/+}//_//}
    while (( ${#data} % 4 )); do data+="="; done
    print -rn -- $data | base64 -D
  else
    (( $# )) || [[ ! -t 0 ]] || { print -ru2 -- $usage; return 1; }
    { if (( $# == 1 )) && [[ -f $1 ]]; then base64 -i "$1"
      elif (( $# )); then print -rn -- "$*" | base64
      else base64; fi
    } | if (( url )); then tr '+/' '-_' | tr -d '='; else command cat; fi
  fi
}

_tb Developer checksum "MD5, SHA-1, SHA-256 and SHA-512 of a file or text, or check one"
checksum() {
  _tb_usage $# 1 "$1" "usage: checksum <file | text> [expected]
  Prints the common checksums. Given an expected value (from a download page),
  says whether it matches." || return $(( $? - 1 ))
  local -A sums
  local name
  if [[ -f $1 ]]; then
    sums=(MD5 "$(md5 -q -- "$1")" SHA-1 "${$(shasum -a 1 -- "$1")%% *}" SHA-256 "${$(shasum -a 256 -- "$1")%% *}" SHA-512 "${$(shasum -a 512 -- "$1")%% *}")
  else
    sums=(MD5 "$(print -rn -- "$1" | md5 -q)" SHA-1 "${$(print -rn -- "$1" | shasum -a 1)%% *}" SHA-256 "${$(print -rn -- "$1" | shasum -a 256)%% *}" SHA-512 "${$(print -rn -- "$1" | shasum -a 512)%% *}")
  fi
  for name in MD5 SHA-1 SHA-256 SHA-512; do printf '%-8s %s\n' $name ${sums[$name]}; done
  [[ -n $2 ]] || return 0
  local want=${(L)2//[[:space:]]/}
  for name in MD5 SHA-1 SHA-256 SHA-512; do
    [[ ${sums[$name]} == $want ]] && { print -r -- "✓ matches the $name"; return 0; }
  done
  print -r -- "✗ doesn't match any of these"; return 1
}

_tb Developer uuid "Make UUIDs"
uuid() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: uuid [-U] [count]   (lowercase unless -U)"; return 0; }
  local upper=0
  [[ $1 == -U ]] && { upper=1; shift; }
  local -i n=${1:-1} i
  for (( i = 0; i < n; i++ )); do
    if (( upper )); then uuidgen; else uuidgen | tr A-F a-f; fi
  done
}

_tb Developer jwt "Decode a JSON Web Token: header, claims and when it expires"
jwt() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: jwt <token>   (or pipe it in, or have it on the clipboard)
  Shows what's inside. It doesn't check the signature."; return 0; }
  local token=$1
  [[ -z $token && ! -t 0 ]] && token=$(command cat)
  [[ -z $token ]] && token=$(pbpaste 2>/dev/null)
  token=${${token//[[:space:]]/}#Bearer}
  local -a parts=(${(s:.:)token})
  (( ${#parts} >= 2 )) || { print -ru2 -- "jwt: that doesn't look like a token (header.payload.signature)"; return 1; }
  local header payload
  header=$(b64 -d -u ${parts[1]} 2>/dev/null) && payload=$(b64 -d -u ${parts[2]} 2>/dev/null) \
    || { print -ru2 -- "jwt: couldn't decode the token"; return 1; }
  _tb_head Header;  print -r -- $header | json || return
  _tb_head Payload; print -r -- $payload | json || return
  local claim
  for claim in iat nbf exp; do
    [[ $payload =~ "\"$claim\"[[:space:]]*:[[:space:]]*([0-9]+)" ]] || continue
    local -i at=$match[1]
    local label=""
    case $claim in iat) label=Issued ;; nbf) label="Valid from" ;; exp) label=Expires ;; esac
    printf '%-11s %s (%s)\n' $label "$(strftime '%Y-%m-%d %H:%M:%S %Z' $at)" "$(_tb_rel $at)"
  done
}

# "3 days ago" / "in 2 hours"
_tb_rel() {     # _tb_rel <epoch seconds>
  local -i d=$(( $1 - EPOCHSECONDS )) a n
  a=${d#-}
  local unit
  if   (( a < 60 ));     then n=a unit=second
  elif (( a < 3600 ));   then n=a/60 unit=minute
  elif (( a < 86400 ));  then n=a/3600 unit=hour
  elif (( a < 2592000 )); then n=a/86400 unit=day
  elif (( a < 31536000 )); then n=a/2592000 unit=month
  else n=a/31536000 unit=year; fi
  (( n == 1 )) || unit+=s
  (( d < 0 )) && print -r -- "$n $unit ago" || print -r -- "in $n $unit"
}

_tb Developer epoch "Convert Unix timestamps to dates and back"
epoch() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: epoch [timestamp | date]
  epoch                       now, as seconds, milliseconds and dates
  epoch 1714581000            a timestamp (seconds or milliseconds) as a date
  epoch 2024-05-01 12:30      a date (local time) as a timestamp"; return 0; }
  setopt local_options extended_glob
  local -i t
  local in="$*"
  if [[ -z $in ]]; then t=$EPOCHSECONDS
  elif [[ $in == -#<-> ]]; then
    t=$in; (( ${#in#-} >= 12 )) && t=$(( in / 1000 ))
  else
    local fmt ok=0
    local zone=${TZ-}
    [[ $in == *Z ]] && zone=UTC   # 2024-05-01T12:30:00Z is UTC, not local time
    for fmt in '%Y-%m-%d %H:%M:%S' '%Y-%m-%dT%H:%M:%S' '%Y-%m-%d %H:%M' '%Y-%m-%dT%H:%M' '%Y-%m-%d'; do
      t=$(TZ=$zone strftime -r $fmt "${${in%Z}%.[0-9]*}" 2>/dev/null) && { ok=1; break; }
    done
    (( ok )) || { print -ru2 -- "epoch: can't read $in (try 2024-05-01 12:30)"; return 1; }
  fi
  printf '%-12s %s\n' Seconds $t Milliseconds ${t}000 \
    Local "$(strftime '%Y-%m-%d %H:%M:%S %Z' $t)" \
    UTC "$(TZ=UTC strftime '%Y-%m-%dT%H:%M:%SZ' $t)" Relative "$(_tb_rel $t)"
}

_tb Developer compare "Show the differences between two files or two pieces of text"
compare() {
  _tb_usage $# 2 "$1" "usage: compare [-w] <file | text> <file | text>
  Changed lines in red and green; -w marks changed words within lines.
  Like diff, the status is 0 when they're the same and 1 when they differ." || return $(( $? - 1 ))
  local -a opts=(--no-index --color=auto)
  [[ $1 == -w ]] && { opts+=(--word-diff=color); shift; }
  local a=$1 b=$2 tmp=""
  if [[ ! -e $a || ! -e $b ]]; then
    tmp=$(mktemp -d)
    [[ -e $a ]] || { print -r -- "$a" > $tmp/first; a=$tmp/first; }
    [[ -e $b ]] || { print -r -- "$b" > $tmp/second; b=$tmp/second; }
  fi
  git --no-pager diff $opts -- "$a" "$b"
  local rc=$?
  (( rc == 0 )) && print -r -- "No differences."
  [[ -n $tmp ]] && command rm -rf -- $tmp
  return rc   # like diff: 0 the same, 1 different
}

_tb Developer regex "Try a regular expression: highlighted matches and capture groups"
regex() {
  _tb_usage $# 1 "$1" "usage: regex [-i] <pattern> [text | file]   (or pipe text in)
  Extended regular expressions, as grep -E and sed -E use them. Lists every
  match, the line it's on, and its numbered groups; -i ignores case." || return $(( $? - 1 ))
  local icase=0
  [[ $1 == -i ]] && { icase=1; shift; }
  local pat=$1; shift
  _tb_input "$@" || { print -ru2 -- "regex: give some text, a file, or pipe text in"; return 1; }
  local text=$REPLY line rest
  local -i n=0 g lineno=0
  setopt local_options no_rematch_pcre
  (( icase )) && setopt local_options no_case_match
  local err=$( { [[ "" =~ $pat ]] } 2>&1 )   # zsh reports a bad pattern but returns 1 as for no match
  [[ -z $err ]] || { print -ru2 -- "regex: invalid pattern: ${err##*: }"; return 1; }
  for line in "${(@f)text}"; do
    (( lineno++ ))
    rest=$line
    local -i offset=0
    while match=() && [[ -n $rest && $rest =~ $pat ]]; do
      (( n++ ))
      _tb_head "Match $n (line $lineno): ${(qq)MATCH}"
      for (( g = 1; g <= ${#match}; g++ )); do print -r -- "  group $g: ${(qq)match[g]}"; done
      (( MEND > 0 )) || break
      rest=${rest[MEND+1,-1]}
    done
  done
  (( n )) || { print -r -- "No matches."; return 1; }
}

_tb Developer cleanlink "Strip tracking junk (utm_, fbclid, si...) from links"
cleanlink() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: cleanlink [link...]
  With no link, cleans the one on the clipboard and puts it back."; return 0; }
  local -i clip=0
  local -a links=("$@")
  (( ${#links} )) || { links=("$(pbpaste)"); clip=1; }
  local url base query frag p out
  local -a keep
  for url in $links; do
    url=${url//[[:space:]]/}
    [[ $url == http(s|)://* ]] || { print -ru2 -- "cleanlink: not a link: $url"; return 1; }
    frag="" query=""
    [[ $url == *\#* ]] && { frag="#${url#*\#}"; url=${url%%\#*}; }
    [[ $url == *\?* ]] && { query=${url#*\?}; url=${url%%\?*}; }
    keep=()
    for p in ${(s:&:)query}; do
      case ${p%%=*} in
        utm_*|fbclid|gclid|gclsrc|dclid|gbraid|wbraid|msclkid|yclid|twclid|ttclid|li_fat_id|mc_cid|mc_eid|_hsenc|_hsmi|__hssc|__hstc|__hsfp|hsCtaTracking|mkt_tok|igshid|igsh|si|ref_src|ref_url|spm|vero_id|vero_conv|oly_anon_id|oly_enc_id|_branch_match_id|wickedid|rb_clickid|s_cid|cmpid|trk|trkCampaign|sc_campaign|sc_channel|feature|pp|ved) ;;
        *) keep+=($p) ;;
      esac
    done
    url=${url%/ref=*}   # Amazon's /ref=... path tail
    out=$url${keep:+?${(j:&:)keep}}$frag
    print -r -- $out
    (( clip )) && print -rn -- $out | pbcopy
  done
  (( clip )) && print -r -- "(copied)"
  return 0
}

_tb Developer uni "Look inside text: each character's code point, UTF-8 bytes and name"
uni() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: uni <text>   (or pipe text in)
  Good for spotting invisible characters, look-alikes and odd spaces."; return 0; }
  _tb_input "$@" || { print -ru2 -- "usage: uni <text>"; return 1; }
  local text=$REPLY
  local tmp=$(mktemp)
  print -rn -- $text > $tmp
  _tb_js '
function run(argv) {
  var s = readText(argv[0]), out = [];
  for (var ch of s) {
    var cp = ch.codePointAt(0), hex = cp.toString(16).toUpperCase();
    while (hex.length < 4) hex = "0" + hex;
    var bytes = unescape(encodeURIComponent(ch)).split("").map(function (b) { return ("0" + b.charCodeAt(0).toString(16).toUpperCase()).slice(-2); }).join(" ");
    var name = $(ch).stringByApplyingTransformReverse("Any-Name", false).js.replace(/^\\N\{|\}$/g, "");
    var shown = cp < 32 || (cp >= 127 && cp < 160) || /^(ZERO WIDTH|.*SPACE|SOFT HYPHEN|.*MARK$|WORD JOINER|BYTE ORDER)/.test(name) ? " " : ch;
    if (shown === ch && name.indexOf("COMBINING") === 0) shown = " " + ch;
    out.push(("  " + shown).slice(-3) + "  U+" + (hex + "  ").slice(0, 6) + " " + (bytes + "            ").slice(0, 12) + " " + name);
  }
  return out.join("\n");
}' $tmp
  local rc=$?
  command rm -f -- $tmp
  return rc
}

_tb Developer lorem "Placeholder text: paragraphs, sentences or words"
lorem() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: lorem [count] [-p | -s | -w]
  count paragraphs (default 1), or sentences with -s, or words with -w."; return 0; }
  local -i count=1 i j k
  local unit=p a
  for a in "$@"; do
    case $a in
      -p) unit=p ;; -s) unit=s ;; -w) unit=w ;;
      <1->) count=$a ;;
      *) print -ru2 -- "usage: lorem [count] [-p | -s | -w]"; return 1 ;;
    esac
  done
  local -a w=(lorem ipsum dolor sit amet consectetur adipiscing elit sed do eiusmod tempor incididunt ut
    labore et dolore magna aliqua enim ad minim veniam quis nostrud exercitation ullamco laboris nisi
    aliquip ex ea commodo consequat duis aute irure in reprehenderit voluptate velit esse cillum fugiat
    nulla pariatur excepteur sint occaecat cupidatat non proident sunt culpa qui officia deserunt mollit
    anim id est laborum)
  _tb_lorem_sentence() {
    local -i n=$(( RANDOM % 9 + 6 )) x
    local s="" word
    for (( x = 0; x < n; x++ )); do
      word=${w[RANDOM % ${#w} + 1]}
      (( x == n / 2 && n > 9 )) && word+=","
      s+="$word "
    done
    s=${s% }; s=${s%,}
    REPLY=${(U)s[1]}${s[2,-1]}.
  }
  local first="Lorem ipsum dolor sit amet, consectetur adipiscing elit."
  case $unit in
    w) local -a out=(${w[1,5]})
       while (( ${#out} < count )); do out+=(${w[RANDOM % ${#w} + 1]}); done
       print -r -- ${(j: :)out[1,count]} ;;
    s) local out=$first
       for (( i = 1; i < count; i++ )); do _tb_lorem_sentence; out+=" $REPLY"; done
       print -r -- $out ;;
    p) for (( i = 0; i < count; i++ )); do
         local para=""
         (( i == 0 )) && para=$first
         for (( j = 0, k = RANDOM % 3 + 4; j < k; j++ )); do _tb_lorem_sentence; para+="${para:+ }$REPLY"; done
         (( i )) && print
         print -r -- $para
       done ;;
  esac
  unfunction _tb_lorem_sentence
}

_tb Developer genpass "Make strong passwords or memorable passphrases"
genpass() {
  local usage="usage: genpass [length] [--no-symbols] [-n count]
       genpass --words [count]     a passphrase like maple-oxygen-quietly-tundra-7
  Uses the system's secure random numbers. Default length 20."
  setopt local_options extended_glob
  local -i len=20 n=1 words=0 symbols=1 i
  while (( $# )); do
    case $1 in
      -h|--help) print -r -- $usage; return 0 ;;
      --no-symbols) symbols=0 ;;
      -n) n=$2; shift ;;
      --words) words=5; [[ $2 == <1-> ]] && { words=$2; shift; } ;;
      <4->) len=$1 ;;
      *) print -ru2 -- $usage; return 1 ;;
    esac
    shift
  done
  local pass set='A-Za-z0-9'
  (( symbols )) && set+='!#$%&*+,.:;=?@^_~-'
  if (( words )); then
    local dict=/usr/share/dict/words
    [[ -r $dict ]] || { print -ru2 -- "genpass: no word list at $dict"; return 1; }
    local -a list=(${(M)${(f)"$(<$dict)"}:#[a-z](#c4,7)})
    local -a picks
    local -i r
    for (( i = 0; i < n; i++ )); do
      picks=()
      while (( ${#picks} < words )); do
        r=$(od -An -N4 -tu4 /dev/urandom); picks+=(${list[r % ${#list} + 1]})
      done
      r=$(od -An -N1 -tu1 /dev/urandom)
      print -r -- ${(j:-:)picks}-$(( r % 10 ))
    done
    return 0
  fi
  for (( i = 0; i < n; i++ )); do
    # Redraw until every kind of character is present
    while :; do
      pass=$(LC_ALL=C tr -dc "$set" < /dev/urandom | head -c $len)
      [[ $pass == *[a-z]* && $pass == *[A-Z]* && $pass == *[0-9]* ]] || continue
      (( ! symbols )) || [[ $pass == *[^A-Za-z0-9]* ]] || continue
      break
    done
    print -r -- $pass
  done
}

_tb Developer csvjson "Turn CSV into JSON, or JSON into CSV"
csvjson() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: csvjson <file.csv | file.json>   (or pipe either in)
  CSV becomes a JSON list of objects (the first row names the fields; numbers
  stay numbers). A JSON list of objects becomes CSV."; return 0; }
  local file=$1 tmp=""
  if [[ -z $file ]]; then
    [[ -t 0 ]] && { print -ru2 -- "usage: csvjson <file.csv | file.json>"; return 1; }
    tmp=$(mktemp) && command cat > $tmp && file=$tmp
  fi
  [[ -f $file ]] || { print -ru2 -- "csvjson: no file $file"; return 1; }
  _tb_js '
function parseCSV(t) {
  var rows = [], row = [], f = "", q = false;
  if (t.charCodeAt(0) === 0xFEFF) t = t.slice(1);
  for (var i = 0; i < t.length; i++) {
    var c = t[i];
    if (q) {
      if (c === "\"") { if (t[i + 1] === "\"") { f += "\""; i++; } else q = false; }
      else f += c;
    } else if (c === "\"") q = true;
    else if (c === ",") { row.push(f); f = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && t[i + 1] === "\n") i++;
      row.push(f); rows.push(row); row = []; f = "";
    } else f += c;
  }
  if (f !== "" || row.length) { row.push(f); rows.push(row); }
  return rows.filter(function (r) { return r.length > 1 || r[0] !== ""; });
}
function cell(v) {
  if (v === null || v === undefined) return "";
  if (typeof v === "object") v = JSON.stringify(v);
  v = String(v);
  return /[",\n\r]/.test(v) || /^\s|\s$/.test(v) ? "\"" + v.replace(/"/g, "\"\"") + "\"" : v;
}
function run(argv) {
  var text = readText(argv[0]), trimmed = text.replace(/^\s+/, "");
  if (trimmed[0] === "[" || trimmed[0] === "{") {
    var data;
    try { data = JSON.parse(text); } catch (e) { die("csvjson: not valid JSON: " + e.message.replace(/^JSON Parse error: /, "")); }
    if (!Array.isArray(data)) data = [data];
    var keys = [];
    data.forEach(function (o) { if (o && typeof o === "object") Object.keys(o).forEach(function (k) { if (keys.indexOf(k) < 0) keys.push(k); }); });
    var lines = [keys.map(cell).join(",")];
    data.forEach(function (o) { lines.push(keys.map(function (k) { return cell(o == null ? "" : o[k]); }).join(",")); });
    return lines.join("\n");
  }
  var rows = parseCSV(text);
  if (!rows.length) die("csvjson: the file is empty");
  var head = rows.shift();
  return JSON.stringify(rows.map(function (r) {
    var o = {};
    head.forEach(function (h, i) {
      var v = r[i] === undefined ? "" : r[i];
      o[h] = /^-?(0|[1-9]\d*)(\.\d+)?$/.test(v) && v.length < 16 ? Number(v) : v;
    });
    return o;
  }), null, 2);
}' "$file"
  local rc=$?
  [[ -n $tmp ]] && command rm -f -- $tmp
  return rc
}
