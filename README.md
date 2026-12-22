# dotfiles

[![CI](https://github.com/cvwilliams/dotfiles/actions/workflows/ci.yml/badge.svg)](https://github.com/cvwilliams/dotfiles/actions/workflows/ci.yml)

A small, dependency-free setup for zsh, Vim and git on macOS. No plugin managers, no
frameworks: everything is plain config files using what ships with macOS.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.jpg">
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshot-light.jpg">
  <img alt="Vim editing functions.zsh with the Oceanic Next colorscheme, above a shell showing the git-aware prompt" src="docs/screenshot-dark.jpg">
</picture>

*Vim and the shell in Terminal.app, following macOS light/dark mode. GitHub
shows the version that matches your theme.*

## Features

**Vim** (`vimrc`)
- Neovim's sensible defaults ported to Vim: mouse support, search match counts,
  popup command-line completion, faster `<Esc>`, mode-aware cursor shapes
- Neovim's default mappings: `Y`, `&`, visual `*`/`#`, undoable `Ctrl-U`/`Ctrl-W`,
  and `[q` `]q` `[b` `]b` `[l` `]l` `[a` `]a` bracket navigation
- Built-in packages enabled: `gc` commenting, `%` matching (matchit),
  EditorConfig support and `:Man`
- A colorscheme from the chosen theme (Oceanic Next unless you pick another
  with `theme`) that **follows the macOS light/dark setting automatically**,
  even while Vim is open, and picks up a new theme the same way
- Persistent undo, no swap files, space as the leader key

**zsh** (`zshrc`)
- Large deduplicated history shared across sessions
- Built-in completion with case-insensitive and fuzzy matching
- Mistyped commands get an offer to fix them, in plain words, with what you
  typed in red and the fix in green; one keypress answers:

  ```
  ❯ gti → git?  y yes · n run as typed · e edit · a cancel
  ```

  It never offers the shell's internal helper functions (names starting with `_`)
- A one-line prompt that shows only what applies right now:

  ```
  dotfiles/tests 🌿 main|rebase 2/5=*+? ↑2↓1 $1 (venv) ⚙1 🔒 ↳2 ✘ INT ❯
  ```

  | Part | Meaning |
  |---|---|
  | `dotfiles/tests` | Current folder. Inside a git repo it starts at the repo (`dotfiles/…/b/c` when deep); elsewhere it's `~/path`, shortened to the last three parts |
  | `🌿 main` | Git branch (a short commit hash when detached) |
  | `\|rebase 2/5` | An operation in progress: merge, cherry-pick, revert, bisect, or a rebase with how far it has got |
  | `=` `*` `+` `?` | Merge conflicts, unstaged changes, staged changes, untracked files |
  | `↑2↓1` | Commits ahead of and behind the upstream branch |
  | `$1` | Number of stashes |
  | `(venv)` | Active Python virtual environment |
  | `user@host` | Shown only when connected over SSH |
  | `⚙1` | Number of background or suspended jobs |
  | `🔒` | You can't write to this folder |
  | `↳2` | You're in a shell inside another shell (`zsh`, vim's `:terminal`); `exit` returns to the outer one |
  | `✘ INT ❯` | The last command failed: its exit code, or the signal's name when one stopped it (`INT` for Ctrl-C, `KILL`, `TERM`). The `❯` turns red |

  Once you press Enter, that prompt collapses to just `❯ command`, so your
  scrollback shows commands instead of repeated folders and branches (a
  "transient prompt"). All of it is plain zsh, with no prompt framework.

  The prompt never waits for git: it shows at once (with just the branch, read
  from `.git/HEAD`, in a repo it hasn't seen yet), while `git status` runs in
  the background, and fills in the rest when that's done. In a small repo
  that's before you've started typing; in a big one, you can type straight away.

- Run time shown for commands that take 3 seconds or more (`⏱️ 2m 5s`). Commands
  taking 30 seconds or more also post a macOS notification if you've switched
  to another app; change the threshold with `PROMPT_NOTIFY_SECONDS` in
  `~/.zshrc.local` (`0` turns it off)
- **Syntax coloring as you type**, built from zsh itself with no plugin: the
  command turns green if it exists and red if it doesn't (programs, aliases,
  functions, paths to executables, and folders you can `cd` into by name).
  Options are cyan, strings yellow, `$variables` magenta, comments grey and
  `|` `&&` `;` bold. It's tested by `tests/highlight.zsh`. It only recolors
  when the line has changed, and colors the first 1,000 characters of a very
  long paste (`HIGHLIGHT_MAX_CHARS`), so typing never lags.
- In macOS Terminal, **switches the Terminal profile to match light/dark mode**,
  using the chosen theme's profiles so the shell matches Vim

**Themes** (`themes/`, `terminal/`)
- 11 color themes, each with a dark and a light palette: Oceanic Next,
  Catppuccin, Solarized, Gruvbox, Rosé Pine, Tokyo Night, Everforest, GitHub,
  One, Monokai and Bluloco. Each theme is one small file, the only place its colors live
- `theme` opens a picker with a preview of each theme in its own colors (a
  prompt, a listing, some code); Enter switches. `theme gruvbox` switches
  directly and `theme --list` lists them
- Switching recolors Terminal.app, Vim, `cat` and `pick` together: every open
  Terminal tab changes at once, and open Vims follow within a few seconds
- `theme random` gives each new session a theme of its own, picked at random:
  every tab can have a different one, and Vim and `cat` started from a tab
  match it. Picking any other theme turns random off everywhere
- The Terminal profiles (`Gruvbox Dark`, `Gruvbox Light`, ...) are built from
  the theme file by `generate-profiles.js`, using macOS's built-in JavaScript
  for Automation, and imported the first time you pick the theme. They use the
  system monospace font and an opaque background so Vim's lines up exactly
- Loads `~/.zshrc.local` for machine-specific settings and secrets
- No "Last login: …" line in new terminal windows (`hushlogin`, linked to
  `~/.hushlogin`)

**Functions** (`functions.zsh`)

| Command | What it does |
|---|---|
| `mkcd <dir>` | Create a folder (and parents) and `cd` into it |
| `up [n]` | Go up `n` folders: `up 3` = `cd ../../..` |
| `cdf` | `cd` to the folder open in the front Finder window |
| `ff <text>` | Find files by name, case-insensitive, skipping `.git` |
| `bak <file>` | Timestamped copy: `notes.txt.bak-20260101-120000` |
| `ql <file>` | Quick Look preview from the terminal |
| `gclone <url>` | `git clone`, then `cd` into it |
| `serve [port]` | Share this folder at `http://localhost:8000` (this Mac only) |
| `port <n>` | What's listening on a TCP port |
| `localip` | This Mac's address on the local network |
| `vless <file>` | Page through a file (or `cmd \| vless`) in Vim's pager mode, with syntax colors |

**A bat-style `cat`** (`functions.zsh`, `vim/cat-highlight.vim`)

In a terminal, `cat file` looks like [bat](https://github.com/sharkdp/bat),
built only from what macOS ships with:

- Syntax colors for any language Vim knows (758), in the same light/dark
  theme colors as Vim, using Vim's own syntax files run headless
- A header with the file name, line numbers, and git change markers in the
  margin: `+` added, `~` modified, `_` lines deleted below
- Pages through `less` only when the file is longer than the screen
- Binary files get a one-line description instead of garbage; empty files show
  `<EMPTY>`; folders are listed

| Option | What it does |
|---|---|
| `-p`, `--plain` | Colors only, no header, numbers or markers |
| `-A`, `--show-all` | Show tabs `→`, spaces `·`, line ends `␊` and control characters |
| `-r`, `--line-range 10:20` | Only those lines (`10:` to the end, `:20` from the start) |
| `-H`, `--highlight-line 15` | Highlight one line |
| `--language=json` | Color as a specific language |
| `-L`, `--list-languages` | List the language names |
| `--paging=never` | Never page (`always` and `auto` also work) |
| `cat -` | Read standard input, e.g. `pbpaste \| cat -` |

Anything sent to a pipe or a file (`cat a b > c`, `$(cat file)`), `cat` with
no files, and cat's own options (`-n`, `-v`, ...) use the normal `cat`, so
scripts behave exactly as before. `command cat file` always gives the plain one.
Files over 512 KB skip the colors to stay fast (`CAT_HIGHLIGHT_MAX_BYTES`).

**emily, an interactive cheat sheet** (`functions.zsh`, `emily/`)

Named for the guide in *Tower of God*, `emily` works like
[navi](https://github.com/denisidoro/navi). Search your saved commands, and it
guides you through filling in each `<blank>`, offering real values where it
can (your branches, running apps, listening ports...). The finished command
lands on your prompt, ready to review and run. It's laid out like navi: a box
at the top with the current cheat's description, tags and full command, then
columns of tags, descriptions and commands.

```
┌──────────────────────────────────────────────────────────┐
│ Switch to a branch [git]                                 │
│ git switch <branch>                                      │
└──────────────────────────────────────────────────────────┘

> git < 26/53
> git       Switch to a branch                git switch <branch>
  git       Create a branch and switch to it  git switch -c <new_branch>
  dotfiles  Your branches, most recent first  git recent
```

| Use | What it does |
|---|---|
| `emily` / `emily git` | Search all cheats (or start with a search) |
| **Ctrl-G** | The same while typing: what you've typed is the search, and the result replaces it |
| `emily --print` | Print the finished command instead (for scripts) |
| `emily --list` | List every cheat |
| `emily --edit` | Edit your own cheats in `~/.local/share/emily/my.cheat` |

About 210 cheats come with it, in `emily/`:

| File | Covers | Suggests |
|---|---|---|
| `git` | branches, commits, stashes, tags, rebase, reflog, bisect, worktrees, remotes | your branches, recent commits, changed files, stashes |
| `macos` | preferences, apps, Spotlight, screenshots, disks, Time Machine, notifications | preference domains, running and installed apps, disks |
| `files` | sizes, copying, links, unzipping, comparing folders, extensions | files and folders here |
| `text` | sorting, columns, grep, sed, JSON with `jq`, plists | files, JSON files |
| `network` | IP addresses, DNS, ping, ports, HTTP timing, TLS certificates | network interfaces, apps with connections |
| `ssh` | connecting, copying, syncing, tunnels, keys | hosts from `~/.ssh/config`, your keys |
| `processes` | finding, stopping, top CPU and memory, launch agents | running processes, your launch agents |
| `docker` | containers, logs, shells, images, compose | containers, images, compose services |
| `dev` | Python venvs, ISO dates, random hex, URL-encoding, arithmetic, timing | |
| `shell` | ports, finding files, tar archives, search and replace, zmv | listening ports, folders |
| `dotfiles` | this repo's own commands | your `z` folders |
| `toolbox` | the toolbox's tools, ready to fill in | videos, images, documents, apps, JSON keys |

Suggestions only ever read (list branches, hosts, containers...), and a test
runs every one of them to make sure each finishes quickly. Cheat files use
navi's format, so navi cheats work too:

```
% git

# Switch to a branch
git switch <branch>

$ branch: git branch --format='%(refname:short)'
```

`%` sets tags, `#` describes the next command, `$ blank: command` lists
suggested values, `;` is a comment and `@ tag` borrows another group's `$`
lines. A `$` line can end with `--- --column N --delimiter X --header-lines N
--map CODE --multi --expand --prevent-extra --query X --header X`, and can use
earlier choices as `<name>` or `$name`. Blanks without a `$` line are typed in.
Folders in `EMILY_PATH` are searched: this repo's `emily/`, then
`~/.local/share/emily` for your own.

**`pick`, a fuzzy picker** (`functions.zsh`)

emily is built on `pick`, which also works on its own, like
[fzf](https://github.com/junegunn/fzf): `git branch | pick`, `vim $(ls | pick)`.
Type to filter (letters in order, gaps allowed: `fnz` finds `functions.zsh`;
lowercase ignores case), with the typed letters highlighted. Use ↑/↓ or
Ctrl-P/Ctrl-N to move, Enter to choose, and Esc to cancel. The current line
gets a highlight bar, and matches that start earlier rank first. Options:
`--multi` (Tab marks several), `--custom` (accept what you typed), `--query`,
`--header`, `--header-lines N`, `--columns N` (show tab-separated fields as
aligned, colored columns; `--colors cyan,blue,default`), `--detail` (show the
next field for the current line, under the list or in a box above it with
`--preview top`), `--style shell` (color lines as commands, like the command
line) and `--style path` (color lines as paths, like `ll`). Styled lines are
colored as they're drawn, so a long list stays fast.

**Jump to folders with `z`** (`functions.zsh`)

`z` jumps to folders you use often, from anywhere, like
[zoxide](https://github.com/ajeetdsouza/zoxide). Every folder change is
recorded (by `cd`, `..`, `up`, typing a folder name, or `z` itself), and
folders are ranked by *frecency*: how often you visit, weighted by how
recently.

| Command | What it does |
|---|---|
| `z dot` | Jump to the best folder matching `dot`, e.g. `~/Projects/dotfiles` |
| `z proj dot` | Words must appear in that order; the last one should be in the folder's own name |
| `z` | List your top folders with their scores |
| `z -l word` | List the matches |
| `z -` | Back to the previous folder |
| `z -x [folder]` | Forget a folder (default: the current one) |
| `z --import` | Seed it from past `cd /path` commands in your shell history |

Lowercase words ignore case; a capital makes the match case-sensitive. Tab
completes `z` with the ranked matches. A path to a real folder (`z ~/Downloads`)
just goes there. Deleted folders are forgotten automatically, and folders you
stop visiting slowly fade.

`cd` itself is unchanged. Recording a visit only appends one line to
`~/.local/state/zsh/z` (about 0.1 ms per `cd`); the file is tidied up when you
run `z`. It stays on your Mac, outside this repo, readable only by you.

**Keyboard shortcuts** (`zshrc`, `functions.zsh`, `vimrc`)

In the shell, on top of zsh's usual emacs-style keys:

| Key | What it does |
| --- | --- |
| **Ctrl-R** | Search history with `pick`, most recent first, colored like the command line; the chosen command replaces the line, ready to edit or run |
| **Ctrl-T** | Pick files and folders below here (git's file list in a repository; Tab marks several), colored like `ll`; their paths go in at the cursor |
| **Alt-C** | Pick one of your `z` folders and go there |
| **Alt-G** | Pick changed files from `git status`; their paths go in at the cursor (`git add ⌥G`) |
| **Ctrl-X Ctrl-E**, **Alt-E** | Edit the line in Vim; save and quit to put it back |
| **Esc Esc** | Put `sudo` in front of the line, or take it off (on an empty line, the last command) |
| **Ctrl-Z** | On an empty line, `fg`: back to the job you suspended, like Vim. Otherwise it parks what you've typed until the next prompt |
| **Alt-Backspace** | Delete back one path segment (Ctrl-W still deletes the whole word) |
| **Alt-← / Alt-→** | Move by word |
| **Alt-H** | Help for the command you're typing (also builtins and git subcommands) |
| **Shift-Tab** | Go back through the completion menu |
| **Ctrl-G** | emily (above) |

Alt keys need Terminal's **Use Option as Meta key**: the dotfiles profiles
have it on, and `install.sh` turns it on in theme profiles you imported
earlier. Terminal only takes the change while it's closed, so when you install
from Terminal, quit it (⌘Q) and reopen it to finish; a background job makes
the change once it has quit. The trade-off is that Option no longer
types characters such as `–`, `…` or `é` in Terminal. Pressing Esc and then
the key, one after the other, works without it.

In Vim, with Space as the leader: **Space f** opens a file by name from the
folders below (`:find`, Tab completes), **Space /** searches the project
(`git grep` in a repository) into the quickfix list, **Space s** replaces the
word under the cursor, **Space y** / **Space p** copy to and paste from the
macOS clipboard, **Space e** browses the folder and **Space o** opens the file
in its macOS app. **Space w** / **Space q** save and quit.

**eza-style listings: `ll`, `la`** (`functions.zsh`)

`ll` (and `la`, which includes dotfiles) is a long listing in the style of
[eza](https://github.com/eza-community/eza):

```
Permissions Size Modified      Git Name
drwxr-xr-x     - 2 hours ago    -- docs/
.rw-r--r--   14k 5 minutes ago  -M functions.zsh
.rwxr-xr-x  2.1k 12 days ago    -- install.sh
lrwxr-xr-x     - 2 weeks ago    -- vimrc → ~/Projects/dotfiles/vimrc
.rw-r--r--   312 just now       -N notes.md
```

- Folders first, then names ignoring case
- Permissions colored letter by letter: `r` yellow, `w` red, `x` green
- Sizes in readable units (`312`, `2.1k`, `14k`, `1.3M`), colored by magnitude
- Relative dates (`just now`, `5 minutes ago`, `3 days ago`), a plain date
  after six months, colored by age
- A git column (inside a repo): staged then unstaged state, `N` new, `M`
  modified, `D` deleted, `R` renamed, `I` ignored; folders show the state of
  their contents
- Symlinks show their target; folders, links and executables are colored like `ls`
- `-t` newest first, `-S` biggest first, `-r` reverse, `--git-ignore` hides
  ignored files

**A tree-style `lt`** (`functions.zsh`)

`lt` draws a tree like `tree` / `eza --tree`, with folders first, colored
names and git markers. Inside a repo it skips what `.gitignore` excludes;
`.git` is always skipped. Long trees page through `less`.

| Option | What it does |
|---|---|
| `-L 2` | Only two levels deep |
| `-a` | Include dotfiles |
| `-d` | Folders only |
| `-s` | Sizes (`[2.1k]`); folders show the total of their contents |
| `-P '*.sh'` | Only matching files, and the folders that contain them |
| `-I node_modules` | Skip names matching a pattern (repeatable) |
| `--no-ignore` | Include what `.gitignore` excludes |

It ends with a count, like `tree`: `2 directories, 3 files`.

Both take about 20 ms in a typical folder (100 ms for the 900 entries in
`/usr/bin`): file details come from zsh's built-in `zstat`, and git runs at most
twice. Piped output falls back to plain `ls -lh` for `ll`/`la` and an
uncolored tree for `lt`.

**Checking and updating: `dotfiles doctor`, `dotfiles update`** (`functions.zsh`)

`dotfiles doctor` checks the whole setup and says what to run for anything
that's off:

```
Checking the dotfiles in ~/Projects/dotfiles
ok      6 dotfiles linked (~/.gitconfig, ~/.gitignore_global, ~/.hushlogin, ~/.vimrc, ~/.zprofile, ~/.zshrc)
ok      git name and email are set (in ~/.gitconfig.local)
ok      Command Line Tools are installed
ok      zsh is your login shell
ok      theme: Gruvbox
ok      Terminal has the Gruvbox Dark and Gruvbox Light profiles
note    1 of the 38 macOS preferences differ from macos.sh: tilesize
        fine if you changed them on purpose; run ~/Projects/dotfiles/macos.sh to set them back
ok      up to date (checked 2 days ago)
ok      a new shell starts in 35ms

Everything looks good.
```

It reads the links from `install.sh` and the preferences from `macos.sh`, so
it never falls out of step with them. It also mentions old `.backup` files
`install.sh` left behind (naming any settings in them that nothing loads any
more, with secrets cut short), and uncommitted changes in the repo. It changes
nothing, and exits non-zero when something needs fixing.

`dotfiles uninstall` undoes the install; see [Uninstall](#uninstall).

`dotfiles update` gets the latest version. It lists the new commits, moves the
repo forward to them, runs `install.sh` to link any new files, and reloads the
shell. If `macos.sh` changed, it shows how to see what changed rather than
running it. If an installed theme's colors changed, it says how to refresh
that theme's Terminal profiles. It won't touch a repo with uncommitted changes
or commits of its own, and says why.

Once a week a new shell checks for updates in the background (a quiet
`git fetch`). From then on, new shells say `dotfiles: 3 updates available.
Run: dotfiles update` until you do. `dotfiles` on its own goes to the repo.

**A toolbox of everyday Mac tools** (`toolbox/`)

46 small tools for the chores people usually buy separate apps for, built only
from what ships with macOS (`avconvert`, `afconvert`, `sips`, `textutil`,
`say`, `networkQuality`, `ioreg`, JavaScript run by `osascript`, and so on).
Type `toolbox` to browse them in `pick` (Enter puts the tool on your prompt,
ready for its arguments), or run any tool by name. Every tool explains itself
with `-h`.

| | Tools |
|---|---|
| Video | `compress-video`, `convert-video` (MP4/MOV/M4V), `resize-video`, `trim-video` (no re-encoding), `media-info`, `record-screen` |
| Audio | `trim-audio`, `extract-audio`, `convert-audio` (M4A, ALAC, WAV, AIFF, CAF, FLAC) |
| Images | `compress-image`, `resize-image` (pixels or %), `convert-image` (JPG, PNG, HEIC, AVIF, TIFF, GIF, PDF...), `rotate-image`, `screenshot` |
| Documents | `convert-doc` (Word, RTF, HTML, OpenDocument, text) |
| Text | `speak` (read aloud or save as audio), `wordcount` (with reading time), `changecase` (upper, title, sentence, camelCase, snake_case, kebab-case...) |
| Files | `rename-files` (find/replace, numbering, dates, case), `dupes`, `mkzip` (no `.DS_Store` clutter), `extract` (zip, tar, gz, bz2, xz, zst), `tidy-downloads` |
| Mac | `storage` (free space and the usual space hogs), `battery` (health, cycles, charger, AirPods), `speedtest` (with history), `awake`, `present` (presentation mode), `eject-all`, `startup-items`, `appcheck` (who signed an app; `--fix` clears the quarantine behind "app is damaged"), `reset-permissions`, `tweak` (hidden settings as switches) |
| Developer | `json` (pretty-print, check, pick values), `b64`, `checksum`, `uuid`, `jwt`, `epoch`, `compare`, `regex`, `cleanlink` (strips `utm_`, `fbclid`...), `uni` (code points and names), `lorem`, `genpass`, `csvjson` |

Tools that make files write new ones next to the originals (`photo.jpg` →
`photo-small.jpg`) and never overwrite anything. Tools that rename, move or
eject things show what they'll do and ask first (`-y` skips the question), and
`storage` and `dupes` only look. `present` and `tweak` change settings with
`defaults` and can switch them back.

**Aliases** (`aliases.zsh`)
- Navigation: `..`, `...`, `....` (`dotfiles` goes to this repo)
- Files: colored `ls`, `mkdir -p`, human-readable `df`/`du`, and
  `cp`/`mv`/`rm` that ask before overwriting or deleting
- Shell: `v` (vim), `zshrc`, `vimrc`, `reload`, `path` (one entry per line)
- macOS: `o` (open in Finder), `cpwd` (copy path), `flushdns` (hidden files
  in Finder are a `tweak`)
- zsh global aliases that work anywhere in a command: `G` (`| grep -i`),
  `L` (`| less`), `C` (`| pbcopy`), `N` (silence output). For example,
  `history G docker` or `cat notes.txt C`

**Login environment** (`zprofile`)
- `PATH` with `~/bin` first, duplicates removed, and Homebrew set up if installed;
  the repo's own `bin` (for `git rb`) comes last
- Vim as `EDITOR`/`VISUAL`, and as the man page viewer (`MANPAGER`)
- Friendlier `less` defaults: smart-case search, colors, exits on short output
- `ls` colors (`LSCOLORS`): bold blue folders, magenta links, green executables
- Loads `~/.zprofile.local` for machine-specific tool integrations

**git** (`gitconfig`, `gitignore_global`, `bin/`)
- `main` as the default branch, vim as the editor
- Safer defaults: fast-forward-only pulls, auto-pruned remote branches, first
  push of a new branch sets up tracking automatically
- Faster `git status` in big repos (`core.untrackedCache`)
- Easier-to-read diffs and conflicts: histogram diffs, moved lines highlighted,
  `zdiff3` conflict markers, remembered conflict resolutions (`rerere`, staged
  for you to check)
- Easier rebases: local changes are stashed around them, `fixup!` commits fold
  into the commit they fix, and branches stacked on the one you rebase move
  with it
- Aliases: `git st`, `git lg` (graph log), `git last`, `git undo` (undo last
  commit, keep changes), `git amend`, `git unstage`, `git discard`,
  `git branches`, `git aliases`
- `git recent`: your branches, most recently used first, with when and the last
  commit message (the 15 most recent, or `git recent <n>`)
- `git cleanup`: deletes local branches already merged into `main`, including
  ones merged with GitHub's "Squash and merge". It fetches first, lists what it
  found and asks (`-y` to skip asking, `-n` to only list), never touches `main`
  or the branch you're on, and prints each deleted branch's commit so it can be
  restored
- `git rb`: rebase with a plan you can see first. It lists your branch's
  commits on one screen, where you choose for each to keep it, fold it into
  the one above, reword it, stop there to change it, or drop it, and move
  commits up and down (Shift with ↑ or ↓). Before anything runs it tries the
  plan in memory and marks the commits that will stop with a conflict. Enter
  starts a normal `git rebase -i` with that plan, then offers to undo or push.
  - `git rb` rebases onto the latest `main` (it fetches first), `git rb <branch>`
    onto another branch, and `git rb -i` only tidies your own commits
  - `git rb fix` folds your staged changes into one of the branch's commits,
    with no editor: it lists the commits newest first, marks the ones that
    changed the files you've staged (`✎`) and starts on the newest of them,
    and says before you choose whether the fold will stop with a conflict.
    `-a` folds in all your changes; `git rb fix <commit>` skips the list
  - `git rb undo` puts the branch back as it was before its last rebase, and
    won't if the branch has changed since. Branches stacked on it that the
    rebase moved too (`rebase.updateRefs`) go back as well, unless they've
    changed since. After `git rb fix`, your changes are staged again
  - When a rebase stops on a conflict, it opens the conflict screen: the
    steps done and to come, each conflicted file and how many conflicts it has
    left, and the first one side by side (main's version and this commit's,
    and which commit on main changed it). ⏎ opens the file in your editor at
    the conflict, `m` and `y` take one side, `s` skips the commit and `a` gives
    up the rebase (both ask first). `c` adds the files and continues, and
    carries on to the next conflict. It never says "ours" and "theirs",
    which a rebase swaps. Run `git rb` during any paused rebase to come back
    to it, even one started with plain git; with no terminal, it prints where
    things are instead
  - It's also what every `git rebase -i` opens, in place of a text file
    (`sequence.editor`), including `--autosquash` and `git rebase --edit-todo`.
    There, `q` cancels the rebase (or, part-way, leaves the rest as it was),
    and `e` opens the plan so far as text in git's own editor. Git's editor
    opens as before for a list the screen can't show (`--exec`,
    `--rebase-merges`, squash), when there's no terminal, and where `git rb`
    isn't on `PATH`. For the old way once:
    `git -c sequence.editor=vim rebase -i …`
  - Colors follow your theme, and each state also has a symbol or word
    (`⚠ stops`, `↳ fold`, `✘`, `✔`), so `NO_COLOR` loses nothing
- `git resolve`: the same conflict screen for whatever stopped with
  conflicts: a merge, cherry-pick, revert or stash as well as a rebase. The
  sides are named for what they are (`main's version` and `feature's version`
  for a merge, `This commit`, `Undoing it`, `The stash`). `c` commits the
  merge or continues the cherry-pick or revert; for a stash it leaves the
  changes in your files, unstaged, and keeps the stash, as git does
- `git hunks`: stage your changes in parts (`git add -p`, on one screen).
  Every part of every changed file is a row, `✔` staged or `○` not yet, with
  its lines and counts, and the part itself below. Space stages or unstages
  it, `a` the whole file (new files too), `s` splits everything into the
  smallest parts git can, `d` throws a part away (it asks), then `c` commits
  or `f` folds it all into an earlier commit (`git rb fix`).
  `git hunks <path>…` looks at only those files
- `git sw`: switch branches from a list, most recently used first, with how
  far each is ahead (`↑`) or behind (`↓`) origin, `⚠ gone from origin` for
  ones `git cleanup` would delete, and branches only on origin last. Type to
  narrow it; ⏎ switches, or with nothing matching, makes a branch of what you
  typed. `git sw <branch>` and `git sw -` work as `git switch` does
- `git stashes`: your stashes on one screen, with the files each changes.
  `a` applies one (it stays), `p` pops it, `d` drops it (it asks), `v` shows
  the whole diff, and `s` stashes your changes (untracked files too) with a
  message. One that conflicts opens the conflict screen
- These screens share one look (`bin/lib/screen.zsh`): a header, the list with
  the current row barred as in `pick`, details, then the keys. ↑↓ (or Ctrl-P
  and Ctrl-N) move, ⏎ does the main thing, `q` or Esc leaves, and a key that
  throws work away asks first. Colors mean the same everywhere: green done or
  added, red lost or in conflict, yellow coming or a question, dim for context
- A global ignore list for macOS clutter, Vim swap files and `.env` files
- Your name and email stay in `~/.gitconfig.local`, outside the repo

**macOS** (`macos.sh`)
- Preferences applied with `defaults write`, all in one readable script:
  - **Keyboard:** fast key repeat, holding a key repeats it (no accent
    popup), Tab reaches every control in dialogs
  - **Text:** straight quotes and dashes (safe for code), no autocorrect
  - **Finder:** list view, path and status bars, folders first, hidden files
    and `~/Library` visible, no warning when changing extensions
  - **Dock:** auto-hides and appears instantly, no recent apps, Spaces stay
    in a fixed order
  - **Also:** tap to click and three-finger drag, expanded Save/Print
    dialogs, screenshots saved to `~/Pictures/Screenshots` without shadows,
    plain-text TextEdit

## Requirements

- macOS with zsh (the default shell)
- Vim 9.1 or later (the version bundled with current macOS)
- Apple's Command Line Tools for `git` (and `python3`, used by `serve`).
  macOS offers to install them the first time you run either, and
  `bootstrap.sh` installs them for you

## Install

On a new Mac, one command does everything:

```bash
curl -fsSL https://raw.githubusercontent.com/cvwilliams/dotfiles/main/bootstrap.sh | bash
```

[`bootstrap.sh`](bootstrap.sh) installs Apple's Command Line Tools if they're
missing (they provide git), clones this repo to `~/Projects/dotfiles` (or
updates it), runs `install.sh`, and offers to run `macos.sh`. Nothing else is
downloaded. Set `DOTFILES_DIR` to clone somewhere else.

Or step by step:

```bash
git clone https://github.com/cvwilliams/dotfiles.git ~/Projects/dotfiles
~/Projects/dotfiles/install.sh
```

`install.sh` symlinks `gitconfig`, `gitignore_global`, `hushlogin`, `vimrc`,
`zprofile` and `zshrc` into your home folder as dotfiles (`~/.gitconfig` and so on). Anything
already there is renamed to `<name>.backup-<timestamp>`, never deleted. It is
safe to run again.

**What's already on the Mac is kept**, so the dotfiles can go on top of an
existing setup, such as a work laptop's:

- Every setting in your own `~/.gitconfig` (name, email, signing key,
  credential helpers, aliases, `includeIf` work configs...) is copied into
  `~/.gitconfig.local`, which is loaded after the repo's `gitconfig`. Where the
  repo sets something too, the repo's setting is used. Any of yours that
  differ are listed, so you can put them back in `~/.gitconfig.local`.
- Your own `~/.zshrc` and `~/.zprofile` go into `~/.zshrc.local` and
  `~/.zprofile.local`, which load after the repo's files, so your aliases,
  `PATH`, tool setup and secrets keep working. If a `.local` file exists
  already, they're added at its end. A line that loaded the `.local` file
  becomes a comment, since it would now load the file inside itself.
- Running it again, or after uninstalling, adds nothing twice, and the old
  files are still kept as `.backup` files. `dotfiles doctor` points out any
  backup that still has settings nothing loads.

On a new machine, set your name and email in `~/.gitconfig.local`:

```bash
git config --file ~/.gitconfig.local user.name "Your Name"
git config --file ~/.gitconfig.local user.email "you@example.com"
```

Because the files are symlinked, editing `~/.zshrc` and the others edits the
copy in the repo, ready to commit. Installers that append lines to these files
(many do) also edit the repo, so check `git diff` and move machine-specific
lines into the `.local` files.

### Terminal profiles

Run `install.sh` from Terminal.app and it imports the current theme's two
profiles too (Oceanic Next to start with). Terminal imports a profile by
opening a window with it; the installer closes those windows again. From any
other app, import them later with:

```bash
~/Projects/dotfiles/terminal/install-profiles.sh
```

Until the profiles are installed, the light/dark switcher uses Apple's
built-in Clear Dark and Clear Light. Picking a theme with `theme` in
Terminal.app imports that theme's profiles for you.

### macOS preferences

`macos.sh` changes system preferences, so read through it before running it.
It asks for confirmation (skip that with `-y`) and restarts Finder and the Dock:

```bash
~/Projects/dotfiles/macos.sh
```

Keyboard and trackpad changes may need a log out to take effect.

Afterwards, `dotfiles doctor` checks that everything is in place.

## Customizing

| To change | Edit |
|---|---|
| The theme | `theme`, `theme <name>` or `theme random`. The choice is saved in `~/.config/dotfiles/theme`; with random, each session's pick is in `$DOTFILES_THEME`. |
| A theme's colors | Its file in `themes/` (the colors are explained at the top of each). Vim and new shells pick changes up straight away; for Terminal, delete the theme's two profiles in Terminal > Settings > Profiles and pick the theme again. |
| A new theme | Copy a file in `themes/` to `themes/<name>.theme` and change its name and colors. `theme --list` shows it at once. |
| Aliases and functions | `aliases.zsh` and `functions.zsh`, loaded automatically by `zshrc` |
| macOS preferences | `macos.sh`: change or remove lines in part 1, or uncomment the extras in part 2 |
| Git identity, signing keys, work-only settings | `~/.gitconfig.local`, which is not tracked |
| The weekly update check | Put `DOTFILES_NO_UPDATE_CHECK=1` in `~/.zshrc.local` to turn it off |
| Anything else for one machine only | Create `~/.zprofile.local` (environment, tool setup) or `~/.zshrc.local` (aliases, secrets). Neither is tracked. |

## Uninstall

```bash
dotfiles uninstall      # or: ~/Projects/dotfiles/uninstall.sh
```

It lists what it will do and asks first (`-n` only lists, `-y` doesn't ask):

- Removes the links `install.sh` made, and puts back the files they replaced
  (the newest `.backup-<timestamp>` of each). Anything that isn't a link into
  the repo is left alone.
- Takes back out what `install.sh` copied into the `.local` files from the
  files it puts back, so nothing is set twice: the block it moved from your
  old `~/.zshrc` or `~/.zprofile` (unless you've changed it since; then it
  says so), and the git settings with the same value as in your old
  `~/.gitconfig`. A `.local` file left with nothing else in it is deleted.
- Keeps the settings you added since working: if the old `~/.gitconfig`
  doesn't read `~/.gitconfig.local`, it adds an include of it, and if the
  old `~/.zshrc` doesn't load `~/.zshrc.local`, it says which line to add.
- If there was no `~/.gitconfig` to put back, it writes one that just
  includes `~/.gitconfig.local`, so git keeps your name and email.
- Deletes the caches and saved state the dotfiles made: `~/.cache/dotfiles`,
  the saved theme in `~/.config/dotfiles`, the completion cache
  (`~/.zcompdump`, `~/.zsh/cache`), `z`'s folder list, the toolbox's state
  (such as `speedtest` history), Vim's undo files (`~/.vim/undo`), and the
  compiled `.zwc` files in the repo.
- Keeps what's yours: your shell history, your own settings in
  `~/.gitconfig.local`, `~/.zshrc.local` and `~/.zprofile.local`, your own cheat sheets in
  `~/.local/share/emily`, and the repo itself.

It doesn't undo `macos.sh` (change those back in System Settings) or remove the
themes' Terminal profiles (Terminal > Settings > Profiles). If presentation mode
is on, it asks you to run `present off` first, so your settings come back.

## Speed

Everything here is built to feel instant. Measured on the Mac it was built on:

| | |
|---|---|
| A new shell | about 18 ms (a bare `zsh -f` takes 2 ms) |
| The prompt, before it shows | about 1 ms; git status follows in the background |
| Coloring a line as you type | about 0.3 ms per keystroke |
| Vim, start to quit | about 17 ms |
| `cat` of a 550-line file, colored | about 57 ms |

Some of how: new shells read compiled copies of the zsh files (`zcompile`,
made automatically in the background), and the light/dark setting is read from
macOS only when its preferences file changes; the answer is shared with new
shells and Vim through `~/.cache/dotfiles/appearance`. To measure on your Mac:

```bash
zsh -i ~/Projects/dotfiles/tests/bench.zsh
```

## Testing

```bash
tests/smoke.sh
```

The smoke tests install everything into a throwaway home folder (your real one
is untouched), then check that zsh starts with no output and a clean exit
status, the as-you-type highlighter colors 20 sample command lines correctly,
every part of the prompt shows the right thing (git states, stashes, rebase
progress, repo-relative folders, signal names, shell level, notifications, and
the transient prompt in a real interactive shell), a mistyped command is offered its fix in plain words and never an internal `_` function, `git cleanup` removes normally merged
and squash-merged branches but keeps unmerged ones, `git rb` follows a plan of
folds, drops, rewords, moves and stops (keeping stacked branches with their
commits), folds staged changes into an earlier commit (`git rb fix`), predicts conflicts, settles them on the conflict screen (taking
a side, fixing in the editor, skipping, giving up), and undoes, and plain
`git rebase -i` opens it (or git's own editor, when it can't show the list),
`git resolve` settles merge, cherry-pick, revert and stash conflicts,
`git hunks` stages, unstages, splits and throws away parts and commits,
`git sw` orders, narrows, switches and makes branches (and ones only on
origin), `git stashes` stashes, applies, pops and drops (asking first), `pick` and `emily` choose
and fill in commands correctly when keys are typed into a real terminal, every
toolbox tool does its job on generated sample files (movies with and without
sound, a tone, images, documents and a disk image to eject), checking what it
made and not just that it ran; tools that change settings, capture the screen
or test the network run against stand-ins, so the Mac running the tests isn't
changed, every theme has all its colors and builds valid Terminal profiles,
switching themes recolors Vim, `pick` and `cat` and asks Terminal for the
right profile (against a stand-in, so your Terminal isn't touched), `z` ranks, matches, ages and
forgets folders correctly, `ll` shows the right order,
git states, sizes and dates and `lt` the right tree for every option, the bat-style `cat` draws
the right layout, colors, options and git markers while leaving pipes and
cat's own options untouched, `uninstall.sh` puts back the files `install.sh` replaced, deletes
every cache and leaves your own files and anything that isn't its link alone (on a copy of the repo), `dotfiles doctor` finds each kind of problem (a missing or
misdirected link, a missing git email, another login shell, missing Terminal profiles, `macos.sh`
not applied or changed since) and `dotfiles update` pulls, relinks and refuses to run over local
changes, all against a stand-in for GitHub, with the weekly check starting only when it's due, Vim starts with no errors, `macos.sh` changes nothing without confirmation, and
`bootstrap.sh` can clone and set up a fresh home folder.

GitHub Actions runs these tests on macOS for every push and pull request, along
with [ShellCheck](https://www.shellcheck.net) on the shell scripts and a full
run of `macos.sh` on the throwaway runner.

## Credits

The themes use the published palettes of [Oceanic Next](https://github.com/voronianski/oceanic-next-color-scheme)
by Dmitri Voronianski, [Catppuccin](https://github.com/catppuccin/catppuccin),
[Solarized](https://ethanschoonover.com/solarized) by Ethan Schoonover,
[Gruvbox](https://github.com/morhetz/gruvbox) by Pavel Pertsev,
[Rosé Pine](https://rosepinetheme.com),
[Tokyo Night](https://github.com/enkia/tokyo-night-vscode-theme) by enkia,
[Everforest](https://github.com/sainnhe/everforest) by Sainnhe Park, GitHub's
[Primer](https://primer.style/primitives) colors, and Atom's One Dark and One
Light, all MIT licensed; [Bluloco](https://github.com/uloco/bluloco.nvim) by
uloco (LGPL-3.0); and the classic [Monokai](https://monokai.nl) colors by Wimer
Hazenberg, whose light palette is this repo's own adaptation. The Vim colorscheme and Terminal profiles here are
independent implementations of those palettes, not copies of the themes
themselves; a few colors the originals don't define (such as some selection
and search backgrounds) are this repo's own.

## License

[MIT](LICENSE). Copy anything you find useful.
