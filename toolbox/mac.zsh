# toolbox/mac.zsh -- Mac tools: storage, battery, power, disks, apps and settings
# Loaded by toolbox/toolbox.zsh, which has the shared _tb_* helpers.

_tb Mac speedtest "Internet speed and responsiveness, with Apple's own test"
speedtest() {
  local log=${XDG_STATE_HOME:-$HOME/.local/state}/toolbox/speedtest.log
  case $1 in
    -h|--help) print -r -- "usage: speedtest [--history]
  Runs networkQuality (built into macOS, about 20 seconds) and keeps a
  history so you can compare rooms or times of day."; return 0 ;;
    --history) [[ -s $log ]] && { _tb_head "$(printf '%-18s %10s %10s  %11s' When Download Upload Responsiveness)"; command cat $log; } || print -r -- "No tests yet."; return 0 ;;
  esac
  print -r -- "Testing (about 20 seconds)..."
  local json
  json=$(networkQuality -c 2>/dev/null) || { print -ru2 -- "speedtest: the test couldn't run (offline?)"; return 1; }
  local -F dl ul rpm
  dl=$(print -r -- $json | plutil -extract dl_throughput raw -o - - 2>/dev/null)
  ul=$(print -r -- $json | plutil -extract ul_throughput raw -o - - 2>/dev/null)
  rpm=$(print -r -- $json | plutil -extract responsiveness raw -o - - 2>/dev/null)
  local line
  printf -v line '%-18s %5.0f Mbps %5.0f Mbps  %10.0f RPM' "$(strftime '%Y-%m-%d %H:%M' $EPOCHSECONDS)" $(( dl / 1e6 )) $(( ul / 1e6 )) $rpm
  printf '%-16s %.0f Mbps\n%-16s %.0f Mbps\n%-16s %.0f RPM\n' Download $(( dl / 1e6 )) Upload $(( ul / 1e6 )) Responsiveness $rpm
  print -r -- "(Responsiveness is round trips a minute while the line is busy: how snappy"
  print -r -- " calls and games feel. Higher is better.)"
  mkdir -p ${log:h} && print -r -- $line >> $log
}

_tb Mac storage "What's filling your disk: free space, the usual space hogs, biggest folders"
storage() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: storage [folder]
  With no folder: free space plus the usual space hogs (caches, Xcode,
  simulators, iPhone backups, Trash, Downloads...). With a folder: the
  biggest things in it. Only looks; deletes nothing."; return 0; }
  local -a lines
  local p label kb
  if [[ -n $1 ]]; then
    [[ -d $1 ]] || { print -ru2 -- "storage: no folder $1"; return 1; }
    _tb_head "Biggest in ${1/#$HOME/~}"
    command du -sk -- ${1%/}/*(ND) 2>/dev/null | sort -rn | head -15 | while read -r kb p; do
      _tb_size $(( kb * 1024 )); printf '  %10s  %s\n' $REPLY "${p#${1%/}/}"
    done
    return 0
  fi
  local -a df=(${=$(command df -k / | tail -1)})
  _tb_size $(( df[4] * 1024 )); local free=$REPLY
  _tb_size $(( df[2] * 1024 ))
  print -r -- "Free: $free of $REPLY"
  print
  _tb_head "Space hogs"
  local -a hogs=(
    "Trash|$HOME/.Trash"
    "Downloads|$HOME/Downloads"
    "App caches|$HOME/Library/Caches"
    "Logs|$HOME/Library/Logs"
    "Xcode build files|$HOME/Library/Developer/Xcode/DerivedData"
    "Xcode archives|$HOME/Library/Developer/Xcode/Archives"
    "iOS device support|$HOME/Library/Developer/Xcode/iOS DeviceSupport"
    "Simulators|$HOME/Library/Developer/CoreSimulator/Devices"
    "iPhone backups|$HOME/Library/Application Support/MobileSync/Backup"
    "Docker|$HOME/Library/Containers/com.docker.docker"
    "OrbStack|$HOME/.orbstack"
    "npm cache|$HOME/.npm"
    "Other caches|$HOME/.cache"
    "Mail downloads|$HOME/Library/Containers/com.apple.mail/Data/Library/Mail Downloads"
  )
  local -i found=0
  for p in $hogs; do
    label=${p%%|*} p=${p#*|}
    [[ -d $p ]] || continue
    kb=${"$(command du -sk -- "$p" 2>/dev/null)"%%[[:space:]]*}
    (( kb > 1024 )) || continue
    lines+=("$kb"$'\t'"$label"$'\t'"${p/#$HOME/~}")
    found=1
  done
  for p in ${(On)lines}; do
    kb=${p%%$'\t'*} p=${p#*$'\t'}
    _tb_size $(( kb * 1024 )); printf '  %10s  %-20s %s\n' $REPLY "${p%%$'\t'*}" "${p#*$'\t'}"
  done
  (( found )) || print -r -- "  (nothing big)"
  print
  print -r -- "storage <folder> shows what's biggest inside one. Clear things out in Finder"
  print -r -- "(open <folder>) so they go to the Trash first."
}

_tb Mac battery "Battery health, cycle count, charger, and AirPods/keyboard levels"
battery() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: battery"; return 0; }
  local io=$(ioreg -rn AppleSmartBattery 2>/dev/null)
  local -A b
  local k
  for k in CurrentCapacity MaxCapacity CycleCount DesignCycleCount9C AppleRawMaxCapacity DesignCapacity \
           IsCharging ExternalConnected FullyCharged Temperature; do
    [[ $io =~ "\"$k\" ?= ?([A-Za-z0-9]+)" ]] && b[$k]=$match[1]
  done
  if [[ -n ${b[CurrentCapacity]} ]]; then
    local state=discharging
    if [[ ${b[FullyCharged]} == Yes ]]; then state="fully charged"
    elif [[ ${b[IsCharging]} == Yes ]]; then state=charging
    elif [[ ${b[ExternalConnected]} == Yes ]]; then state="plugged in, not charging"; fi
    # macOS's own estimate, as in the menu bar: "4:56 remaining"
    local left=""
    [[ $(pmset -g batt 2>/dev/null) =~ '([0-9]+:[0-9]+) remaining' ]] && left=$match[1]
    if [[ -n $left && $left != 0:00 && $state == discharging ]]; then state+=", $left left"
    elif [[ -n $left && $left != 0:00 && $state == charging ]]; then state+=", $left until full"; fi
    local -i pct=${b[CurrentCapacity]} healthpct=${b[MaxCapacity]}
    if (( ${b[MaxCapacity]} > 100 )); then   # Intel Macs report mAh here
      pct=$(( b[CurrentCapacity] * 100 / b[MaxCapacity] ))
      healthpct=$(( b[MaxCapacity] * 100 / ${b[DesignCapacity]:-${b[MaxCapacity]}} ))
      b[AppleRawMaxCapacity]=${b[MaxCapacity]}
    fi
    printf '%-16s %s%% (%s)\n' Charge $pct $state
    local health="$healthpct%"
    (( ${b[DesignCapacity]:-0} > 0 && ${b[AppleRawMaxCapacity]:-0} > 0 )) && \
      health+=" (holds ${b[AppleRawMaxCapacity]} mAh; ${b[DesignCapacity]} when new)"
    printf '%-16s %s\n' Health $health
    printf '%-16s %s%s\n' Cycles ${b[CycleCount]} "${b[DesignCycleCount9C]:+ of ${b[DesignCycleCount9C]} it's rated for}"
    local cond=$(system_profiler SPPowerDataType 2>/dev/null | awk -F': ' '/Condition/ {print $2; exit}')
    [[ -n $cond ]] && printf '%-16s %s\n' Condition $cond
    (( ${b[Temperature]:-0} > 0 )) && printf '%-16s %.1f °C\n' Temperature $(( ${b[Temperature]} / 100.0 ))
  else
    print -r -- "This Mac has no battery."
  fi
  local watts=$(pmset -g ac 2>/dev/null | awk -F' = ' '/Wattage/ {print $2}')
  [[ -n $watts ]] && printf '%-16s %s\n' Charger $watts
  # Bluetooth accessories: AirPods list Left/Right/Case levels under their name
  local line name="" level shown=""
  system_profiler SPBluetoothDataType 2>/dev/null | while IFS= read -r line; do
    if [[ $line =~ '^ {10}([^ :][^:]*):$' ]]; then name=$match[1]
    elif [[ -n $name && $line =~ '^ +(([A-Za-z]+) )?Battery Level: ([0-9]+%)' ]]; then
      [[ -z $shown ]] && { print; _tb_head Accessories; }
      shown=1
      printf '  %-28s %s\n' "$name${match[2]:+ ($match[2])}" $match[3]
    fi
  done
}

_tb Mac awake "Keep the Mac awake for a while, or until a command finishes"
awake() {
  local usage="usage: awake [time | command...]
  awake               until you press Ctrl-C
  awake 45m / 2h      for a while (minutes without a unit)
  awake make build    while a command runs"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  if [[ -z $1 ]]; then
    print -r -- "Keeping the Mac awake until you press Ctrl-C"
    caffeinate -dims
  elif [[ $1 == <1->(|m|h) ]]; then
    local -i secs=${1%[mh]}
    [[ $1 == *h ]] && secs=secs*3600 || secs=secs*60
    print -r -- "Keeping the Mac awake until $(strftime '%H:%M' $(( EPOCHSECONDS + secs ))) (Ctrl-C to stop early)"
    caffeinate -dims -t $secs
  else
    # Stay awake until this shell says otherwise, so the command can be a
    # function or alias too
    caffeinate -dims -w $$ &!
    local -i cpid=$! rc
    "$@"; rc=$?
    kill $cpid 2>/dev/null
    return rc
  fi
}

_tb Mac present "Presentation mode: hide desktop icons and the Dock, stay awake"
present() {
  local state=${XDG_STATE_HOME:-$HOME/.local/state}/toolbox/present
  case $1 in
    -h|--help) print -r -- "usage: present [on | off]
  on hides the desktop icons and the Dock and keeps the Mac awake; off puts
  everything back the way it was. With no argument, says which it is."; return 0 ;;
    on)
      [[ -s $state ]] && { print -r -- "Presentation mode is already on (present off ends it)."; return 0; }
      mkdir -p ${state:h}
      local icons=$(defaults read com.apple.finder CreateDesktop 2>/dev/null)
      local dock=$(defaults read com.apple.dock autohide 2>/dev/null)
      caffeinate -dis &!
      print -r -- "icons=${icons:--}"$'\n'"dock=${dock:--}"$'\n'"pid=$!" > $state
      defaults write com.apple.finder CreateDesktop -bool false
      defaults write com.apple.dock autohide -bool true
      killall Finder Dock 2>/dev/null
      print -r -- "Presentation mode on: desktop icons and the Dock are hidden and the Mac stays awake."
      print -r -- "Also turn on Do Not Disturb from Control Center. present off ends it." ;;
    off)
      [[ -s $state ]] || { print -r -- "Presentation mode isn't on."; return 0; }
      local -A saved=(${(@s:=:)${(f)"$(<$state)"}})
      if [[ ${saved[icons]} == - ]]; then defaults delete com.apple.finder CreateDesktop 2>/dev/null
      else defaults write com.apple.finder CreateDesktop -bool ${saved[icons]}; fi
      if [[ ${saved[dock]} == - ]]; then defaults delete com.apple.dock autohide 2>/dev/null
      else defaults write com.apple.dock autohide -bool ${saved[dock]}; fi
      kill ${saved[pid]} 2>/dev/null
      command rm -f -- $state
      killall Finder Dock 2>/dev/null
      print -r -- "Presentation mode off: everything is back as it was." ;;
    "") [[ -s $state ]] && print -r -- "Presentation mode is on (present off ends it)." || print -r -- "Presentation mode is off (present on starts it)." ;;
    *) print -ru2 -- "usage: present [on | off]"; return 1 ;;
  esac
}

_tb Mac eject-all "Safely eject every external disk, memory card and disk image"
eject-all() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: eject-all
  Ejects everything in Finder's sidebar under Locations that can be ejected.
  If something is still in use, it says which disk and leaves it."; return 0; }
  local vol info dev
  local -i n=0 failed=0
  local -a done_disks
  for vol in ${TOOLBOX_VOLUMES:-/Volumes}/*(N/); do
    info=$(diskutil info -plist "$vol" 2>/dev/null) || continue
    [[ $(plutil -extract MountPoint raw -o - - <<< $info 2>/dev/null) == ${vol:A} ]] || continue   # a mounted disk, not a plain folder
    [[ $(plutil -extract Ejectable raw -o - - <<< $info 2>/dev/null) == true ]] || continue
    dev=$(plutil -extract ParentWholeDisk raw -o - - <<< $info 2>/dev/null)
    (( ${done_disks[(Ie)$dev]} )) && continue
    done_disks+=($dev)
    if diskutil eject $dev >/dev/null 2>&1; then print -r -- "Ejected ${vol:t}"; (( n++ ))
    else print -ru2 -- "Couldn't eject ${vol:t}: something is using it (lsof +D \"$vol\" shows what)"; (( failed++ )); fi
  done
  (( n || failed )) || print -r -- "Nothing to eject."
  (( failed == 0 ))
}

_tb Mac startup-items "Apps and helpers that start when you log in or start up"
startup-items() {
  [[ $1 == (-h|--help) ]] && { print -r -- "usage: startup-items [--open]
  Lists launch agents (start at login) and daemons (start with the Mac),
  and whether each is running. --open shows Login Items in System Settings,
  where apps that open at login are switched off."; return 0; }
  if [[ $1 == --open ]]; then open "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"; return; fi
  local -A running
  local pid st label rest dir f prog
  launchctl list 2>/dev/null | while read -r pid st label; do [[ $pid == <-> ]] && running[$label]=1; done
  for dir in "$HOME/Library/LaunchAgents" /Library/LaunchAgents /Library/LaunchDaemons; do
    local -a plists=($dir/*.plist(N))
    _tb_head "${dir/#$HOME/~}  (${#plists})"
    (( ${#plists} )) || { print -r -- "  (none)"; continue; }
    for f in $plists; do
      label=$(plutil -extract Label raw -o - "$f" 2>/dev/null) || label=${f:t:r}
      prog=$(plutil -extract Program raw -o - "$f" 2>/dev/null) || prog=$(plutil -extract ProgramArguments.0 raw -o - "$f" 2>/dev/null)
      if [[ $dir == /Library/LaunchDaemons ]]; then st="       "
      elif (( ${+running[$label]} )); then st=running
      else st="  -    "; fi
      printf '  %s  %-44s %s\n' $st $label ${prog:t}
    done
  done
  print
  print -r -- "Apps that open at login: startup-items --open"
}

_tb Mac appcheck "Who made an app, is it notarized, and fix \"app is damaged\""
appcheck() {
  _tb_usage $# 1 "$1" "usage: appcheck [--fix] <app>
  Shows who signed an app, whether Apple notarized it, and whether macOS has
  quarantined it as a download. --fix clears the quarantine (after asking),
  which is what stops \"is damaged and can't be opened\" for apps you trust." || return $(( $? - 1 ))
  local fix=0
  [[ $1 == --fix ]] && { fix=1; shift; }
  local app=${1%/}
  if [[ ! -d $app ]]; then
    local d
    for d in /Applications ~/Applications /System/Applications /System/Applications/Utilities; do
      [[ -d $d/${app%.app}.app ]] && { app=$d/${app%.app}.app; break; }
    done
  fi
  [[ -d $app ]] || { print -ru2 -- "appcheck: can't find $1"; return 1; }
  local sig=$(codesign -dv --verbose=2 -- "$app" 2>&1)
  local who=${${(M)${(f)sig}:#Authority=*}[1]#Authority=}
  local team=${${(M)${(f)sig}:#TeamIdentifier=*}[1]#TeamIdentifier=}
  local gk=$(spctl -a -vv -t exec -- "$app" 2>&1)
  local q=$(xattr -p com.apple.quarantine -- "$app" 2>/dev/null)
  local signed verdict
  if [[ $sig == *"not signed"* ]]; then signed="not signed"
  elif [[ $sig == *"Signature=adhoc"* ]]; then signed="signed by nobody in particular (ad hoc)"
  else signed="${who:-yes}${${team:#not set}:+ (team $team)}"; fi
  if [[ $gk == *"source=Notarized Developer ID"* ]]; then verdict="yes, notarized by Apple"
  elif [[ $gk == *"source=Apple System"* || $gk == *"source=Mac App Store"* ]]; then verdict="yes (${${gk#*source=}%%$'\n'*})"
  elif [[ $gk == *accepted* ]]; then verdict="yes (${${gk#*source=}%%$'\n'*})"
  else verdict="no: ${${${(f)gk}[1]#*: }}"; fi
  printf '%-14s %s\n' App "${app:t}" Signed "$signed" "Gatekeeper" "$verdict" Quarantined "${q:+yes (downloaded)}${q:-no}"
  (( fix )) || { [[ -n $q ]] && print -r -- $'\n'"If macOS says it's damaged and you trust where it came from: appcheck --fix ${(q)app:t:r}"; return 0; }
  [[ -n $q ]] || { print -r -- "Nothing to fix: it isn't quarantined."; return 0; }
  [[ $signed == "not signed" ]] && print -r -- "Careful: nobody signed this app, so there's no telling who made it."
  _tb_confirm "Clear the quarantine on ${app:t}?" || return 1
  xattr -dr com.apple.quarantine -- "$app" && print -r -- "Cleared. Open it as usual."
}

_tb Mac reset-permissions "Make an app ask again for camera, microphone, screen, files..."
reset-permissions() {
  _tb_usage $# 1 "$1" "usage: reset-permissions <app> [camera|microphone|screen|accessibility|files|automation|photos|contacts|calendar|reminders|all]
  Forgets what you allowed or denied, so the app asks next time. Default: all." || return $(( $? - 1 ))
  local app=${1%/} what=${2:-all} service id d
  case ${what:l} in
    all) service=All ;;  camera) service=Camera ;;  microphone|mic) service=Microphone ;;
    screen|screen-recording) service=ScreenCapture ;;  accessibility) service=Accessibility ;;
    files|disk|full-disk) service=SystemPolicyAllFiles ;;  automation) service=AppleEvents ;;
    photos) service=Photos ;;  contacts) service=AddressBook ;;  calendar) service=Calendar ;;
    reminders) service=Reminders ;;
    *) print -ru2 -- "reset-permissions: unknown permission $what"; return 1 ;;
  esac
  if [[ $app == *.*.* && ! -e $app ]]; then id=$app   # already a bundle id
  else
    if [[ ! -d $app ]]; then
      for d in /Applications ~/Applications /System/Applications /System/Applications/Utilities; do
        [[ -d $d/${app%.app}.app ]] && { app=$d/${app%.app}.app; break; }
      done
    fi
    id=$(plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist" 2>/dev/null) \
      || { print -ru2 -- "reset-permissions: can't find the app $1"; return 1; }
  fi
  tccutil reset $service $id >/dev/null && print -r -- "Reset ${(L)service} permissions for $id; it will ask again."
}

# Settings that are on/off switches. name|domain|key|value when on|value when
# off ("-" = macOS's default, by deleting the key)|app to restart|description
typeset -ga _tb_tweaks=(
  "hidden-files|com.apple.finder|AppleShowAllFiles|bool true|bool false|Finder|Show hidden files in Finder"
  "extensions|NSGlobalDomain|AppleShowAllExtensions|bool true|bool false|Finder|Show every file extension"
  "path-bar|com.apple.finder|ShowPathbar|bool true|bool false|Finder|Path bar at the bottom of Finder windows"
  "status-bar|com.apple.finder|ShowStatusBar|bool true|bool false|Finder|Status bar (item count, free space) in Finder"
  "folders-first|com.apple.finder|_FXSortFoldersFirst|bool true|bool false|Finder|Folders before files when sorting by name"
  "desktop-icons|com.apple.finder|CreateDesktop|-|bool false|Finder|Icons on the desktop"
  "quit-finder|com.apple.finder|QuitMenuItem|bool true|-|Finder|A Quit item in Finder's menu"
  "dock-autohide|com.apple.dock|autohide|bool true|bool false|Dock|Hide the Dock until you point at it"
  "dock-instant|com.apple.dock|autohide-delay|float 0|-|Dock|Hidden Dock appears instantly"
  "dock-recents|com.apple.dock|show-recents|-|bool false|Dock|Recent apps in the Dock"
  "screenshot-shadow|com.apple.screencapture|disable-shadow|-|bool true|SystemUIServer|Shadow around window screenshots"
  "key-repeat|NSGlobalDomain|ApplePressAndHoldEnabled|bool false|-||Holding a key repeats it (instead of accents)"
  "network-dsstore|com.apple.desktopservices|DSDontWriteNetworkStores|bool true|-||No .DS_Store files on network drives"
  "usb-dsstore|com.apple.desktopservices|DSDontWriteUSBStores|bool true|-||No .DS_Store files on USB drives"
)

_tb Mac tweak "Switch hidden macOS settings on and off (hidden files, Dock, ...)"
tweak() {
  local usage="usage: tweak [name [on | off]]
  tweak              list the settings and whether each is on (pick one to switch it in a terminal)
  tweak name on|off  switch one; tweak name switches it the other way"
  [[ $1 == (-h|--help) ]] && { print -r -- $usage; return 0; }
  local t name domain key on off app desc cur state choice
  local -a f rows
  _tb_tweak_state() {   # sets state=on/off for the tweak in f
    cur=$(defaults read ${f[2]} ${f[3]} 2>/dev/null)
    local want=${f[4]#* }
    [[ $want == true ]] && want=1
    [[ $want == false ]] && want=0
    if [[ ${f[4]} == - ]]; then
      local offv=${f[5]#* }; [[ $offv == true ]] && offv=1; [[ $offv == false ]] && offv=0
      [[ -n $cur && $cur == $offv ]] && state=off || state=on
    else
      [[ -n $cur && $cur == $want ]] && state=on || state=off
    fi
  }
  if [[ -z $1 ]]; then
    for t in $_tb_tweaks; do
      f=("${(@s:|:)t}"); _tb_tweak_state
      rows+=("${f[1]}"$'\t'"$state"$'\t'"${f[7]}")
    done
    if [[ -t 0 && -t 1 ]]; then
      choice=$(print -l -- $rows | pick --columns 3 --prompt "tweak> " --header "Enter switches the setting") || { unfunction _tb_tweak_state; return 0; }
      unfunction _tb_tweak_state
      tweak ${choice%%$'\t'*}
      return
    fi
    for t in $rows; do printf '  %-18s %-4s %s\n' "${(@ps:\t:)t}"; done
    unfunction _tb_tweak_state
    return 0
  fi
  t=${(M)_tb_tweaks:#$1\|*}
  [[ -n $t ]] || { unfunction _tb_tweak_state; print -ru2 -- "tweak: no setting called $1 (tweak lists them)"; return 1; }
  f=("${(@s:|:)t}"); _tb_tweak_state
  local to=${2:-${${state:#on}:+on}}
  to=${to:-off}
  [[ $to == (on|off) ]] || { unfunction _tb_tweak_state; print -ru2 -- $usage; return 1; }
  local v=${f[4]}; [[ $to == off ]] && v=${f[5]}
  if [[ $v == - ]]; then defaults delete ${f[2]} ${f[3]} 2>/dev/null
  else defaults write ${f[2]} ${f[3]} -${v%% *} ${v#* }; fi
  if [[ -n ${f[6]} ]]; then
    killall ${f[6]} 2>/dev/null
    print -r -- "${f[7]}: $to (${f[6]} restarted)"
  else
    print -r -- "${f[7]}: $to (apps pick this up when reopened)"
  fi
  unfunction _tb_tweak_state
}
