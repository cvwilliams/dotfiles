vim9script
# cat-highlight.vim -- syntax colors for the `cat` function in functions.zsh
#
# Writes the current buffer to a file with Vim's syntax highlighting turned
# into 24-bit terminal color codes, using the colors the vimrc set (so light
# and dark mode match Vim). Run headless:
#
#   vim -N -es -u vimrc -S cat-highlight.vim -c 'call g:CatHighlight("out")' -c 'qa!' file
#
# One line is written per buffer line. Plain text gets no codes, so it shows in
# the terminal's normal text color.

var codes: dict<string> = {}

# The escape codes that start a highlight group's color and style (cached)
def Start(id: number): string
  var key = string(id)
  if !has_key(codes, key)
    var fg = synIDattr(id, 'fg#', 'gui')
    var c = ''
    if fg =~ '^#\x\{6}$'
      c ..= printf("\e[38;2;%d;%d;%dm",
        str2nr(fg[1 : 2], 16), str2nr(fg[3 : 4], 16), str2nr(fg[5 : 6], 16))
    endif
    if synIDattr(id, 'bold', 'gui') == '1'
      c ..= "\e[1m"
    endif
    if synIDattr(id, 'italic', 'gui') == '1'
      c ..= "\e[3m"
    endif
    codes[key] = c
  endif
  return codes[key]
enddef

def Piece(text: string, id: number): string
  var start = Start(id)
  return start == '' ? text : start .. text .. "\e[0m"
enddef

def g:CatHighlight(out: string)
  var result: list<string> = []
  for lnum in range(1, line('$'))
    var text = getline(lnum)
    var line = ''
    var from = 0       # byte offset where the current same-color run starts
    var prev = -1      # highlight group of that run
    for col in range(1, strlen(text))
      var id = synIDtrans(synID(lnum, col, 1))
      if id != prev
        if prev >= 0
          line ..= Piece(strpart(text, from, col - 1 - from), prev)
        endif
        prev = id
        from = col - 1
      endif
    endfor
    if prev >= 0
      line ..= Piece(strpart(text, from), prev)
    endif
    add(result, line)
  endfor
  writefile(result, out)
enddef
