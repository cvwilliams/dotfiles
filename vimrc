" vimrc -- Vim with Neovim-style defaults and a light/dark colorscheme from themes/
" Requires Vim 9.1+. Sections: 1 General & UI, 2 Indentation, 3 Search & files,
" 4 Keybindings, 5 Colorscheme.

" ==============================================================================
" 1. GENERAL & UI SETTINGS
" ==============================================================================
set nocompatible              " Disable legacy Vi compatibility mode
set encoding=utf-8            " Neovim default; needed for the Unicode chars below
scriptencoding utf-8
filetype plugin indent on     " Enable filetype detection, plugins, and custom indents
syntax on                     " Enable syntax highlighting

" ------------------------------------------------------------------------------
" Neovim defaults (see :help vim-differences in Neovim)
" ------------------------------------------------------------------------------
set backspace=indent,eol,start " Backspace over everything in insert mode
set belloff=all               " No beeps or flashes
set complete-=i               " Don't scan included files for completion (slow)
set display=lastline          " Show as much of a long last line as fits
set fillchars=vert:│,fold:·   " Solid vertical split separator
set formatoptions=tcqj        " 'j' removes comment leaders when joining lines
set history=10000             " Much longer command/search history
set nojoinspaces              " One space after '.' when joining lines
set nolangremap               " Don't let 'langmap' break mappings
set laststatus=2              " Always show the status line
set listchars=tab:>\ ,trail:-,nbsp:+ " Used when :set list is on
set mouse=nvi                 " Mouse in normal, visual and insert mode
set mousemodel=popup_setpos   " Right-click opens a menu at the cursor
set nrformats=bin,hex         " Ctrl-A/Ctrl-X don't treat 007 as octal
set ruler                     " Cursor position in the status line
set sessionoptions-=options   " Don't save options in sessions...
set viewoptions-=options      " ...or views
set shortmess+=CF             " Fewer 'hit-enter' messages
set shortmess-=S              " Show search match count, e.g. [3/12]
set showcmd                   " Show partial commands in the bottom right
set sidescroll=1              " Scroll sideways one column at a time
set smarttab                  " <Tab> at line start uses 'shiftwidth'
set nostartofline             " Keep cursor column on gg, G, Ctrl-D, etc.
set switchbuf=uselast         " Quickfix jumps reuse the last window
set tabpagemax=50             " Allow up to 50 tabs with -p
set tags=./tags;,tags         " Search for tags files upward from the file
set ttimeout ttimeoutlen=50   " Fast <Esc> without breaking key codes
set wildoptions=pum,tagfile   " Show command-line completion as a popup menu
set viminfo+=!                " Remember global variables between sessions

" Cursor shape: bar in insert, underline in replace, block otherwise (like Neovim)
let &t_SI = "\e[6 q"
let &t_SR = "\e[4 q"
let &t_EI = "\e[2 q"

" Built-in plugins Neovim enables by default
packadd! matchit              " % jumps between if/else/endif, HTML tags, etc.
packadd! comment              " gc{motion} / gcc to toggle comments
packadd! editorconfig         " Respect .editorconfig files
runtime ftplugin/man.vim      " :Man command, and K opens man pages in vim

set number                    " Show standard line numbers
set numberwidth=3             " Minimal 3-character width for line numbers
set signcolumn=no             " Completely remove the grey left gutter/sign column
set cursorline                " Needed for cursorlineopt below
set cursorlineopt=number      " Highlight only the current line number, no bar across the text
set scrolloff=8               " Keep 8 lines visible above/below cursor when scrolling
set sidescrolloff=8           " Keep 8 columns visible left/right when scrolling
set nowrap                    " Don't wrap long lines automatically
set termguicolors             " Enable 24-bit True Color support

" Wildmenu: Built-in tab autocompletion menu for commands and files
set wildmenu
set wildmode=longest:full,full
set wildignore=*.o,*.obj,*~,*.pyc,*/.git/*,*/.hg/*,*/.svn/*,*/node_modules/*

" ==============================================================================
" 2. INDENTATION & TABS (Modern Defaults)
" ==============================================================================
set expandtab                 " Use spaces instead of tabs
set tabstop=2                 " 1 tab = 2 spaces
set shiftwidth=2              " Indent level = 2 spaces
set softtabstop=2             " Backspace removes 2 spaces
set autoindent                " Copy indent from current line when starting a new line
set smartindent               " Insert extra indent in C-style blocks/braces

" ==============================================================================
" 3. SEARCH & FILE HANDLING
" ==============================================================================
set ignorecase                " Case-insensitive searching...
set smartcase                 " ...unless search term contains uppercase letters
set incsearch                 " Highlight search matches as you type
set hlsearch                  " Keep search matches highlighted
set hidden                    " Allow switching buffers without saving first
set autoread                  " Reload file if changed externally
" autoread only notices changes when something checks, so check when returning
" to vim or switching buffers
augroup autoread_checktime
  autocmd!
  autocmd FocusGained,BufEnter * if getcmdwintype() ==# '' | checktime | endif
augroup END

" Clean backup/undo directories (prevents cluttering working folders with .swp)
set nobackup
set nowritebackup
set noswapfile
if has('persistent_undo')
  set undofile                " Maintain undo history across Vim restarts
  set undodir=~/.vim/undo//
  " Unlike Neovim, Vim doesn't create the undo folder itself
  if !isdirectory(expand('~/.vim/undo'))
    call mkdir(expand('~/.vim/undo'), 'p', 0700)
  endif
endif

" ==============================================================================
" 4. KEYBINDINGS & EFFICIENCY
" ==============================================================================
" Set Spacebar as the Leader key
let mapleader = " "

" Fast saving and quitting
nnoremap <leader>w :w<CR>
nnoremap <leader>q :q<CR>

" Clear search highlights with Space + Esc
nnoremap <leader><Esc> :noh<CR>

" Space f: open a file by name, searching below the current folder (Tab completes, ** matches)
set path=.,,**
nnoremap <leader>f :find<Space>

" Space /: search the project (git grep in a repository, grep elsewhere); the
" matches open in the quickfix list, and [q / ]q move through them
let &grepprg = 'if git rev-parse --git-dir >/dev/null 2>&1; then git grep -n --no-color $*; '
      \ . 'else grep -rnI --exclude-dir=.git --exclude-dir=node_modules $* .; fi'
nnoremap <leader>/ :silent grep!<Space>
augroup quickfix_open
  autocmd!
  autocmd QuickFixCmdPost grep cwindow | redraw!
augroup END

" Space s: replace the word under the cursor throughout the file
nnoremap <leader>s :%s/\<<C-R><C-W>\>//g<Left><Left>

" Space y / Space p: copy to and paste from the macOS clipboard (the line in
" Normal mode, the selection in Visual mode)
if has('clipboard')
  nnoremap <leader>y "*yy
  xnoremap <leader>y "*y
  nnoremap <leader>p "*p
else
  nnoremap <silent> <leader>y :call system('pbcopy', getline('.') . "\n")<CR>
  xnoremap <silent> <leader>y y:call system('pbcopy', @")<CR>
  nnoremap <silent> <leader>p :put =system('pbpaste')<CR>
endif

" Space e: browse the current file's folder; Space o: open the file in its macOS app
nnoremap <leader>e :Explore<CR>
nnoremap <silent> <leader>o :call system('open ' . shellescape(expand('%:p')))<CR>

" Window navigation shortcuts (Ctrl + h/j/k/l)
nnoremap <C-h> <C-w>h
nnoremap <C-j> <C-w>j
nnoremap <C-k> <C-w>k
nnoremap <C-l> <C-w>l

" Keep selection active when indenting in Visual Mode
vnoremap < <gv
vnoremap > >gv

" j/k move by screen line when 'wrap' is on; with a count (5j) they move real lines
nnoremap <expr> j v:count ? 'j' : 'gj'
nnoremap <expr> k v:count ? 'k' : 'gk'

" --- Neovim default mappings ---
" Neovim's Ctrl-L (clear search highlight) is omitted: Ctrl-L is window navigation
" here, and <leader><Esc> clears highlighting instead.
nnoremap Y y$
nnoremap & :&&<CR>
nnoremap Q @@
" Make Ctrl-U / Ctrl-W in insert mode undoable as a separate step
inoremap <C-U> <C-G>u<C-U>
inoremap <C-W> <C-G>u<C-W>
" * and # in visual mode search for the selected text
xnoremap * y/\V<C-R>=escape(@", '/\')<CR><CR>
xnoremap # y?\V<C-R>=escape(@", '?\')<CR><CR>
" Bracket navigation: quickfix, location list, buffers, args (count works, e.g. 3]q)
nnoremap <silent> [q :<C-U>execute v:count1 . 'cprevious'<CR>
nnoremap <silent> ]q :<C-U>execute v:count1 . 'cnext'<CR>
nnoremap <silent> [l :<C-U>execute v:count1 . 'lprevious'<CR>
nnoremap <silent> ]l :<C-U>execute v:count1 . 'lnext'<CR>
nnoremap <silent> [b :<C-U>execute v:count1 . 'bprevious'<CR>
nnoremap <silent> ]b :<C-U>execute v:count1 . 'bnext'<CR>
nnoremap <silent> [a :<C-U>execute v:count1 . 'previous'<CR>
nnoremap <silent> ]a :<C-U>execute v:count1 . 'next'<CR>

" ==============================================================================
" 5. COLORSCHEME (the chosen theme, following macOS light/dark mode)
" ==============================================================================
" The colors come from a theme file in the repo's themes/ folder (Oceanic Next
" unless the `theme` command has saved another choice), so Vim, the Terminal
" profiles and the shell all use one palette. A theme has a [dark] and a
" [light] section of named colors; themes/oceanic-next.theme explains them.
let s:themes_dir = fnamemodify(resolve(expand('<sfile>:p')), ':h') . '/themes'
let s:theme_choice = (empty($XDG_CONFIG_HOME) ? expand('~/.config') : $XDG_CONFIG_HOME) . '/dotfiles/theme'
let s:palettes = {'dark': {}, 'light': {}}
let s:theme_time = -2

function! s:LoadTheme() abort
  let s:theme_time = getftime(s:theme_choice)
  let name = s:theme_time >= 0 ? trim(get(readfile(s:theme_choice, '', 1), 0, '')) : ''
  if name ==# 'random'   " `theme random`: the theme this shell session picked
    let name = $DOTFILES_THEME
  endif
  let file = s:themes_dir . '/' . name . '.theme'
  if name !~# '^[a-z0-9-]\+$' || !filereadable(file)
    let file = s:themes_dir . '/oceanic-next.theme'
  endif
  let s:palettes = {'dark': {}, 'light': {}}
  let section = ''
  for line in filereadable(file) ? readfile(file) : []
    let m = matchlist(line, '^\[\(dark\|light\)\]')
    if !empty(m) | let section = m[1] | continue | endif
    let m = matchlist(line, '^\(\w\+\)\s\+\(#\x\{6}\)\s*$')
    if !empty(m) && !empty(section) | let s:palettes[section][m[1]] = m[2] | endif
  endfor
endfunction
call s:LoadTheme()

" s:Hi(group, fg, bg, attr) -- '' leaves fg/bg unset, attr defaults to NONE
function! s:Hi(group, fg, bg, ...) abort
  let l:attr = a:0 ? a:1 : 'NONE'
  execute 'highlight' a:group
        \ 'guifg=' . (empty(a:fg) ? 'NONE' : a:fg)
        \ 'guibg=' . (empty(a:bg) ? 'NONE' : a:bg)
        \ 'gui=' . l:attr 'cterm=' . l:attr
endfunction

" Apply the palette that matches the current 'background'
function! s:ApplyColors() abort
  let p = s:palettes[&background ==# 'light' ? 'light' : 'dark']
  if len(p) < 22 | return | endif   " no theme file: keep Vim's own colors

  " The 16 colors for :terminal windows, matching the Terminal.app profiles in
  " terminal/ (with termguicolors, Vim otherwise uses its own defaults)
  let g:terminal_ansi_colors = [
        \ p.ansi_black, p.red, p.green, p.yellow, p.blue, p.purple, p.cyan, p.ansi_white,
        \ p.comment, p.red, p.green, p.yellow, p.blue, p.purple, p.cyan, p.ansi_bright_white]
  highlight clear
  if exists('syntax_on') | syntax reset | endif

  " Editor UI
  call s:Hi('Normal',       p.fg,      p.bg)
  call s:Hi('LineNr',       p.comment, p.bg)
  call s:Hi('CursorLineNr', p.yellow,  p.bg, 'bold')
  call s:Hi('CursorLine',   '',        p.bg_alt)
  call s:Hi('ColorColumn',  '',        p.bg_alt)
  call s:Hi('SignColumn',   p.comment, p.bg)
  call s:Hi('VertSplit',    p.border,  p.bg)
  call s:Hi('StatusLine',   p.strong,  p.bg_alt)
  call s:Hi('StatusLineNC', p.comment, p.bg_alt)
  call s:Hi('StatusLineTerm',   p.strong,  p.bg_alt)   " :terminal windows
  call s:Hi('StatusLineTermNC', p.comment, p.bg_alt)
  call s:Hi('TabLine',      p.comment, p.bg_alt)
  call s:Hi('TabLineFill',  '',        p.bg_alt)
  call s:Hi('TabLineSel',   p.strong,  p.bg, 'bold')
  call s:Hi('Pmenu',        p.fg,      p.bg_alt)
  call s:Hi('PmenuSel',     p.bg,      p.blue)
  call s:Hi('PmenuSbar',    '',        p.sel)
  call s:Hi('PmenuThumb',   '',        p.fg_dim)
  call s:Hi('WildMenu',     p.bg,      p.blue)
  call s:Hi('Visual',       '',        p.sel)
  call s:Hi('Search',       p.on_search, p.search)
  call s:Hi('IncSearch',    p.on_search, p.cursearch)
  call s:Hi('CurSearch',    p.on_search, p.cursearch)
  call s:Hi('MatchParen',   p.strong,  p.sel, 'bold')
  call s:Hi('Folded',       p.comment, p.bg_alt)
  call s:Hi('FoldColumn',   p.comment, p.bg)
  call s:Hi('NonText',      p.border,  '')
  call s:Hi('EndOfBuffer',  p.border,  '')
  call s:Hi('SpecialKey',   p.border,  '')
  call s:Hi('Directory',    p.blue,    '')
  call s:Hi('Title',        p.blue,    '', 'bold')
  call s:Hi('ErrorMsg',     p.red,     '')
  call s:Hi('WarningMsg',   p.orange,  '')
  call s:Hi('MoreMsg',      p.green,   '')
  call s:Hi('ModeMsg',      p.green,   '')
  call s:Hi('Question',     p.blue,    '')
  call s:Hi('QuickFixLine', '',        p.bg_alt)
  call s:Hi('DiffAdd',      p.green,   p.bg_alt)
  call s:Hi('DiffChange',   p.yellow,  p.bg_alt)
  call s:Hi('DiffDelete',   p.red,     p.bg_alt)
  call s:Hi('DiffText',     p.on_search, p.search)
  call s:Hi('SpellBad',     p.red,     '', 'undercurl')
  call s:Hi('SpellCap',     p.blue,    '', 'undercurl')
  call s:Hi('SpellRare',    p.purple,  '', 'undercurl')
  call s:Hi('SpellLocal',   p.cyan,    '', 'undercurl')

  " Syntax
  call s:Hi('Comment',      p.comment, '', 'italic')
  call s:Hi('Constant',     p.orange,  '')
  call s:Hi('String',       p.green,   '')
  call s:Hi('Character',    p.green,   '')
  call s:Hi('Number',       p.orange,  '')
  call s:Hi('Boolean',      p.orange,  '')
  call s:Hi('Float',        p.orange,  '')
  call s:Hi('Identifier',   p.red,     '')
  call s:Hi('Function',     p.blue,    '')
  call s:Hi('Statement',    p.purple,  '')
  call s:Hi('Conditional',  p.purple,  '')
  call s:Hi('Repeat',       p.purple,  '')
  call s:Hi('Label',        p.yellow,  '')
  call s:Hi('Operator',     p.cyan,    '')
  call s:Hi('Keyword',      p.purple,  '')
  call s:Hi('Exception',    p.red,     '')
  call s:Hi('PreProc',      p.yellow,  '')
  call s:Hi('Include',      p.blue,    '')
  call s:Hi('Define',       p.purple,  '')
  call s:Hi('Macro',        p.red,     '')
  call s:Hi('Type',         p.yellow,  '')
  call s:Hi('StorageClass', p.yellow,  '')
  call s:Hi('Structure',    p.purple,  '')
  call s:Hi('Typedef',      p.yellow,  '')
  call s:Hi('Special',      p.cyan,    '')
  call s:Hi('SpecialChar',  p.brown,   '')
  call s:Hi('Tag',          p.yellow,  '')
  call s:Hi('Delimiter',    p.brown,   '')
  call s:Hi('Underlined',   p.blue,    '', 'underline')
  call s:Hi('Error',        p.red,     p.bg, 'bold')
  call s:Hi('Todo',         p.yellow,  p.bg_alt, 'bold')
endfunction

" --- Follow the macOS appearance setting ---
" `defaults read -g AppleInterfaceStyle` prints "Dark" in dark mode and fails in
" light mode. Asking takes a few milliseconds, so the shell saves the answer
" with the time macOS last wrote its global preferences file, where the setting
" lives (see _theme_mode in functions.zsh). While that time still matches, the
" answer holds and macOS isn't asked; as a safety net it's asked once a minute.
let s:appearance_cmd = 'defaults read -g AppleInterfaceStyle 2>/dev/null || echo Light'
let s:prefs_file = expand('~/Library/Preferences/.GlobalPreferences.plist')
let s:mode_file = (empty($XDG_CACHE_HOME) ? expand('~/.cache') : $XDG_CACHE_HOME) . '/dotfiles/appearance'
let s:prefs_time = -2
let s:asked_at = 0

" The shell's saved answer while it still holds: 'dark', 'light' or ''
function! s:SavedAppearance() abort
  let saved = filereadable(s:mode_file) ? split(get(readfile(s:mode_file, '', 1), 0, '')) : []
  if len(saved) == 2 && saved[0] ==# string(getftime(s:prefs_file)) && saved[1] =~# '^\(dark\|light\)$'
    return saved[1]
  endif
  return ''
endfunction

function! s:SetBackground(mode) abort
  if a:mode !=# &background
    let &background = a:mode
    call s:ApplyColors()
    redraw!
  endif
endfunction

function! s:OnAppearance(channel, msg) abort
  call s:SetBackground(a:msg =~? 'dark' ? 'dark' : 'light')
endfunction

" Every few seconds: pick up a new theme choice (from the `theme` command), and
" ask macOS in the background (so Vim never pauses) once its preferences file
" has changed
function! s:CheckAppearance(...) abort
  if getftime(s:theme_choice) != s:theme_time
    call s:LoadTheme()
    call s:ApplyColors()
    redraw!
  endif
  let t = getftime(s:prefs_file)
  if t == s:prefs_time && localtime() - s:asked_at < 60
    return
  endif
  let s:prefs_time = t
  let s:asked_at = localtime()
  call job_start(['sh', '-c', s:appearance_cmd], {'out_cb': function('s:OnAppearance')})
endfunction

if has('mac') && executable('defaults')
  " At startup the first screen needs the right colors, so if there's no saved
  " answer, ask macOS directly (synchronously) this once
  let s:prefs_time = getftime(s:prefs_file)
  let s:asked_at = localtime()
  let s:mode = s:SavedAppearance()
  let &background = !empty(s:mode) ? s:mode : (system(s:appearance_cmd) =~? 'dark' ? 'dark' : 'light')
  if has('job') && has('timers')
    call timer_start(3000, function('s:CheckAppearance'), {'repeat': -1})  " every 3s
    augroup follow_os_appearance
      autocmd!
      autocmd FocusGained * call s:CheckAppearance()  " and when switching back to vim
    augroup END
  endif
else
  set background=dark
endif
call s:ApplyColors()
