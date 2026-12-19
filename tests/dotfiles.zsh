# tests/dotfiles.zsh -- checks dotfiles doctor and dotfiles update
#
# Runs inside an interactive zsh that has loaded zshrc, with HOME set to a
# throwaway folder that install.sh has linked (tests/smoke.sh does this).
# Updates are tried on clones in that folder, with a bare repo standing in
# for GitHub, so neither this repo nor the network is touched. Exits non-zero
# on failure.

setopt extended_glob
typeset -i failures=0
fail() { print -r -- "dotfiles ($1):"; shift; print -r -- "  $*"; (( failures++ )); }
expect() { [[ $3 == "$2" ]] || fail "$1" "expected ${(q+)2}, got ${(q+)3}"; }
has() { [[ $3 == *"$2"* ]] || fail "$1" "expected to see ${(q+)2} in:"$'\n'"$3"; }
lacks() { [[ $3 != *"$2"* ]] || fail "$1" "didn't expect ${(q+)2} in:"$'\n'"$3"; }

# The repo as install.sh linked it (the same path, so re-running it changes nothing)
REPO=${$(readlink ~/.zshrc):h}
T=~/dotfiles-test
mkdir -p $T && cd $T || return 1
command rm -f ~/.*.backup-*(N)   # install.sh's, from setting up this folder

# --- dotfiles ------------------------------------------------------------------------------
dotfiles && [[ $PWD -ef $REPO ]] || fail "dotfiles goes to the repo" "went to $PWD"
cd $T
has "dotfiles help" "dotfiles doctor" "$(dotfiles help)"
dotfiles nonsense 2>/dev/null && fail "dotfiles nonsense" "should fail"

# --- doctor --------------------------------------------------------------------------------
# Stand-ins for what depends on the Mac running the tests
_dotfiles_login_shell() { REPLY=/bin/zsh; }
# macos.sh's settings, as macOS would report them once it has been run
typeset -A applied
for line in "${(@f)$(<$REPO/macos.sh)}"; do
  [[ $line == [[:space:]]#defaults\ * ]] || continue
  w=("${(@Q)${(Z+C+)line}}"); [[ $w[2] == -currentHost ]] && w[2]=()
  [[ ${#w} == 6 ]] || continue
  case $w[5] in -bool) v=${${w[6]:#false}:+1}; v=${v:-0} ;; *) v=${w[6]//\$HOME/$HOME} ;; esac
  applied+=("$w[3] $w[4]" $v)
done
(( ${#applied} >= 30 )) || fail "reading macos.sh" "found only ${#applied} settings"
_dotfiles_domain() { reply=(); local k; for k in ${(k)applied}; do [[ ${k%% *} == $2 ]] && reply+=("${k#* }" "$applied[$k]"); done; }

out=$(dotfiles doctor 2>&1); st=$?
expect "doctor passes on a good setup" 0 $st
has "doctor checks the links" "ok      6 dotfiles linked" "$out"
has "doctor checks git" "ok      git name and email are set" "$out"
has "doctor checks the login shell" "ok      zsh is your login shell" "$out"
has "doctor checks macos.sh" "ok      macOS preferences from macos.sh are applied" "$out"
has "doctor skips Terminal outside it" "skip    Terminal profiles" "$out"
has "doctor times the shell" "a new shell starts in" "$out"
has "doctor sums up" "Everything looks good." "$out"

# Each problem is found, with what to run
command rm -f ~/.vimrc
[[ -e ~/.vimrc || -L ~/.vimrc ]] && { fail "setup" "couldn't remove ~/.vimrc"; return 1; }   # never write through the link
out=$(dotfiles doctor 2>&1) && fail "doctor with a missing link" "should fail"
has "doctor finds a missing link" "fix     not linked into the repo: ~/.vimrc" "$out"
has "doctor says how to relink" "/install.sh" "$out"
has "doctor counts problems" "1 thing to fix." "$out"
print > ~/.vimrc   # a real file in the way (not the link, removed above): still not linked
has "doctor finds a file instead of a link" "not linked into the repo: ~/.vimrc" "$(dotfiles doctor 2>&1)"
command rm -f ~/.vimrc && ln -s /etc/hosts ~/.vimrc
has "doctor finds a link that points elsewhere" "not linked into the repo: ~/.vimrc" "$(dotfiles doctor 2>&1)"
command rm -f ~/.vimrc
"$REPO/install.sh" >/dev/null
command rm -f ~/.vimrc.backup-*(N)

email=$(git config --file ~/.gitconfig.local user.email)
git config --file ~/.gitconfig.local --unset user.email
out=$(dotfiles doctor 2>&1)
has "doctor finds a missing git email" "fix     git doesn't know your email" "$out"
has "doctor says how to set it" "git config --file ~/.gitconfig.local user.email" "$out"
lacks "doctor only asks for what's missing" "user.name" "$out"
git config --file ~/.gitconfig.local user.email $email

_dotfiles_login_shell() { REPLY=/bin/bash; }
has "doctor finds another login shell" "fix     your login shell is /bin/bash, not zsh" "$(dotfiles doctor 2>&1)"
_dotfiles_login_shell() { REPLY=/bin/zsh; }

# macos.sh: never run, or run and then a setting or two changed
_dotfiles_domain() { reply=(); }
out=$(dotfiles doctor 2>&1) && fail "doctor before macos.sh" "should fail"
has "doctor finds macos.sh not applied" "fix     macOS preferences from macos.sh aren't applied" "$out"
applied+=("com.apple.dock tilesize" 64 "com.apple.finder FXPreferredViewStyle" icnv "com.apple.dock show-recents" 1)
_dotfiles_domain() { reply=(); local k; for k in ${(k)applied}; do [[ ${k%% *} == $2 ]] && reply+=("${k#* }" "$applied[$k]"); done; }
out=$(dotfiles doctor 2>&1)
expect "a changed preference isn't a failure" 0 $?
has "doctor counts changed preferences" "note    3 of the " "$out"
has "doctor names changed preferences" "differ from macos.sh: FXPreferredViewStyle, tilesize, show-recents" "$out"

# Terminal profiles, read from Terminal's settings file
_theme_current; _theme_read $REPLY
out=$(TERM_PROGRAM=Apple_Terminal dotfiles doctor 2>&1) && fail "doctor without profiles" "should fail"
has "doctor finds missing Terminal profiles" "fix     Terminal is missing the profiles $_theme[name] Dark and $_theme[name] Light" "$out"
mkdir -p ~/Library/Preferences
plist=~/Library/Preferences/com.apple.Terminal.plist
/usr/libexec/PlistBuddy -c "Add ':Window Settings' dict" $plist >/dev/null
for side in Dark Light; do
  /usr/libexec/PlistBuddy -c "Add ':Window Settings:$_theme[name] $side' dict" \
    -c "Add ':Window Settings:$_theme[name] $side:name' string '$_theme[name] $side'" $plist >/dev/null
done
has "doctor sees the profiles" "ok      Terminal has the $_theme[name] Dark and $_theme[name] Light profiles" \
  "$(TERM_PROGRAM=Apple_Terminal dotfiles doctor 2>&1)"

touch ~/.zshrc.backup-20240101-120000
has "doctor mentions install.sh's backups" "install.sh kept 1 old file: ~/.zshrc.backup-20240101-120000" "$(dotfiles doctor 2>&1)"
# One with settings nothing loads gets a note of its own, with secrets cut short
print -l '# mine' 'export SECRET_TOKEN=hunter2' 'alias gs="git status"' > ~/.zshrc.backup-20240101-120000
out=$(dotfiles doctor 2>&1)
has "doctor names backups nothing loads" "~/.zshrc.backup-20240101-120000 has 2 settings nothing loads: export SECRET_TOKEN=…, alias gs=…" "$out"
[[ $out == *hunter2* ]] && fail "doctor shows a backup's secret" "$out"
[[ -e ~/.zshrc.local ]] && command cp ~/.zshrc.local ~/zshrc.local.saved
print 'export SECRET_TOKEN=hunter2\nalias gs="git status"' >> ~/.zshrc.local
has "doctor is quiet once they're in the .local file" "install.sh kept 1 old file: ~/.zshrc.backup-20240101-120000" "$(dotfiles doctor 2>&1)"
if [[ -e ~/zshrc.local.saved ]]; then command mv ~/zshrc.local.saved ~/.zshrc.local; else command rm ~/.zshrc.local; fi
command rm ~/.zshrc.backup-20240101-120000
print -l '[core]' '	autocrlf = input' > ~/.gitconfig.backup-20240101-120000
has "doctor names git settings nothing loads" "~/.gitconfig.backup-20240101-120000 has 1 setting nothing loads: core.autocrlf" "$(dotfiles doctor 2>&1)"
command rm ~/.gitconfig.backup-20240101-120000

# --- update --------------------------------------------------------------------------------
# A bare repo stands in for GitHub; "mine" is the dotfiles on this Mac, and
# "theirs" is where new commits come from.
git clone -q --bare $REPO $T/github.git
# CI checks out a detached commit; give the stand-in a main branch to track
git -C $T/github.git update-ref refs/heads/main "$(git -C $REPO rev-parse HEAD)"
git -C $T/github.git symbolic-ref HEAD refs/heads/main
git clone -q $T/github.git $T/mine
git clone -q $T/github.git $T/theirs
_DOTFILES_DIR=$T/mine
_theme_dir=$T/mine/themes
check=$_dotfiles_check_file
command rm -f $check

expect "nothing pending before a check" 1 "$(_dotfiles_pending; print $?)"
has "doctor before any check" "updates haven't been checked yet" "$(dotfiles doctor 2>&1)"
has "update when there's nothing new" "Already up to date." "$(dotfiles update 2>&1)"
has "doctor after a check" "ok      up to date (checked today)" "$(dotfiles doctor 2>&1)"

(
  cd $T/theirs
  print '# a new line' >> README.md && git commit -qam "Explain more in the README"
  print '# another' >> macos.sh && git commit -qam "Add a macOS preference"
  git push -q
) || fail "making new commits" "couldn't push to the stand-in"

# The weekly check: due when the last one was over a week ago, and only then
_dotfiles_save_check 0 $(( EPOCHSECONDS - 3 * 86400 ))
_dotfiles_startup
sleep 1
expect "no check before a week has passed" 1 "$(_dotfiles_pending; print $?)"
_dotfiles_save_check 0 $(( EPOCHSECONDS - 8 * 86400 ))
DOTFILES_NO_UPDATE_CHECK=1 _dotfiles_startup
sleep 1
expect "DOTFILES_NO_UPDATE_CHECK turns the check off" 1 "$(_dotfiles_pending; print $?)"
_dotfiles_startup                     # starts the check in the background
for i in {1..50}; do _dotfiles_pending && break; sleep 0.2; done
expect "the weekly check finds the updates" 2 "$(_dotfiles_pending; print -r -- $REPLY)"
has "new shells mention them" "dotfiles: 2 updates available. Run: dotfiles update" "$(_dotfiles_startup)"
has "doctor mentions them" "note    2 updates available" "$(dotfiles doctor 2>&1)"
# Pulled some other way: no longer mentioned
git -C $T/mine merge -q --ff-only '@{u}'
expect "updates pulled with git don't count" 1 "$(_dotfiles_pending; print $?)"
git -C $T/mine reset -q --hard HEAD~2

# Uncommitted changes stop an update
print '# mine' >> $T/mine/zshrc
out=$(dotfiles update 2>&1) && fail "update with local changes" "should fail"
has "update refuses with local changes" "the repo has changes that aren't committed" "$out"
has "update shows the changes" "M zshrc" "$out"
git -C $T/mine checkout -q zshrc

out=$(dotfiles update 2>&1); st=$?
expect "update succeeds" 0 $st
has "update shows what's new" "Explain more in the README" "$out"
has "update shows what's new, in order" $'What\'s new:\n  Explain more in the README' "$out"
has "update says macos.sh changed" "note    macos.sh changed" "$out"
has "update relinks from the repo" "linked  ~/.zshrc -> $T/mine/zshrc" "$out"
has "update says how to load it" "Run reload in open tabs" "$out"
expect "update moves to the new version" "$(git -C $T/github.git rev-parse HEAD)" "$(git -C $T/mine rev-parse HEAD)"
expect "nothing pending after updating" 1 "$(_dotfiles_pending; print $?)"
lacks "new shells stop mentioning it" "available" "$(_dotfiles_startup)"
has "update again" "Already up to date." "$(dotfiles update 2>&1)"

# Commits of its own: it can't just move forward
( cd $T/theirs && print '# more' >> README.md && git commit -qam "More" && git push -q )
( cd $T/mine && print '# own' >> vimrc && git commit -qam "Mine" )
out=$(dotfiles update 2>&1) && fail "update with commits of its own" "should fail"
has "update explains a diverged repo" "1 commit of its own" "$out"

# Back to this repo's own links for the tests after this one
_DOTFILES_DIR=$REPO _theme_dir=$REPO/themes
"$REPO/install.sh" >/dev/null && command rm -f ~/.*.backup-*(N)
cd ~ && command rm -rf $T

(( failures == 0 ))
