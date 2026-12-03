# toolbox/documents.zsh -- Document tools: textutil
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Docs convert-doc "Convert between Word, RTF, HTML, OpenDocument and plain text"
convert-doc() {
  _tb_usage $# 2 "$1" "usage: convert-doc <docx|doc|rtf|html|odt|txt> <document>...
  Reads .docx .doc .rtf .rtfd .html .odt .txt .webarchive. Text, styles,
  lists and tables come across; complex layouts may not." || return $(( $? - 1 ))
  local kind=${1:l} f; shift
  [[ $kind == (docx|doc|rtf|rtfd|html|odt|txt|wordml|webarchive) ]] || { print -ru2 -- "convert-doc: can make docx, doc, rtf, html, odt or txt"; return 1; }
  for f in "$@"; do
    _tb_out "$f" converted $kind
    textutil -convert $kind "$f" -output "$REPLY" 2>/dev/null || { print -ru2 -- "convert-doc: couldn't convert $f"; return 1; }
    print -r -- "$REPLY"
  done
}
