#!/usr/bin/env bash
# Import a theme's light and dark profiles into Terminal.app:
#
#   terminal/install-profiles.sh [theme]
#
# The theme is a name from themes/ (gruvbox, tokyo-night, ...); without one,
# the theme chosen with the `theme` command, or Oceanic Next. The profiles are
# built from the theme file, and ones already installed are skipped, so this is
# safe to re-run. Terminal imports a profile by opening a window with it; those
# windows are closed again. To pick up color changes to an installed profile,
# delete it in Terminal > Settings > Profiles and run this again.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$DIR")"
CHOICE="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/theme"
# Terminal reads an imported file after `open` returns, so the files are built
# somewhere they stay, not in a temporary folder that's gone by then
BUILT="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/terminal"

if [[ $# -gt 0 ]]; then
  theme=$1
  if [[ ! "$theme" =~ ^[a-z0-9-]+$ || ! -f "$REPO/themes/$theme.theme" ]]; then
    echo "install-profiles: no theme called $theme (see themes/)" >&2
    exit 1
  fi
else
  theme=$(head -n 1 "$CHOICE" 2>/dev/null || true)
  [[ "$theme" =~ ^[a-z0-9-]+$ && -f "$REPO/themes/$theme.theme" ]] || theme=oceanic-next
fi
name=$(awk '$1 == "name" { sub(/^name[ \t]+/, ""); print; exit }' "$REPO/themes/$theme.theme")

profile_installed() {
  [[ $(osascript -e 'on run argv' -e 'tell application "Terminal" to return exists settings set (item 1 of argv)' \
       -e 'end run' "$1" 2>/dev/null) == true ]]
}

mkdir -p "$BUILT"
osascript -l JavaScript "$DIR/generate-profiles.js" "$REPO/themes/$theme.theme" "$BUILT" >/dev/null

for side in Dark Light; do
  profile="$name $side"
  if profile_installed "$profile"; then
    echo "ok      Terminal profile: $profile"
    continue
  fi
  # One at a time: open the file, wait until Terminal has the profile, then
  # close the window the import opened
  osascript - "$BUILT/$profile.terminal" "$profile" >/dev/null 2>&1 <<'APPLESCRIPT' || true
on run argv
  set profileFile to item 1 of argv
  set profileName to item 2 of argv
  tell application "Terminal" to set known to id of every window
  do shell script "open -a Terminal " & quoted form of profileFile
  tell application "Terminal"
    repeat 100 times -- up to 10 seconds
      if exists settings set profileName then exit repeat
      delay 0.1
    end repeat
    set newIds to {}
    repeat 30 times -- the window can appear just after the profile does
      repeat with w in windows
        if known does not contain (id of w) and newIds does not contain (id of w) then set end of newIds to (id of w)
      end repeat
      if (count of newIds) > 0 then exit repeat
      delay 0.1
    end repeat
    repeat with i in newIds
      close window id i
    end repeat
  end tell
end run
APPLESCRIPT
  if profile_installed "$profile"; then
    echo "import  Terminal profile: $profile"
  else
    echo "install-profiles: Terminal didn't import $profile ($BUILT/$profile.terminal)" >&2
    exit 1
  fi
done

# Profiles imported before Option as Meta was added don't have it yet
"$DIR/option-as-meta.sh" "$name Dark" "$name Light" || true
