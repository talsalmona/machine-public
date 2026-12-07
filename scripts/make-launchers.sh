#!/bin/zsh
# Build the Spotlight-searchable launcher app in ~/Applications for the `mac` command.
#   "Mac"       → Ghostty running `mac` (Claude Code session in ~/machine)
# They are AppleScript applets (osacompile), because macOS 26 won't launch a bundle whose
# executable is a shell script (LaunchServices error -10669). Safe to re-run (rebuilds them).
set -e
DEST=~/Applications
ICON=/Applications/Ghostty.app/Contents/Resources/Ghostty.icns
PB=/usr/libexec/PlistBuddy

make_app() {  # name bundle-id shell-command
  local name=$1 id=$2 cmd=$3
  local app="$DEST/$name.app"
  rm -rf "$app"
  osacompile -o "$app" -e "do shell script \"$cmd > /dev/null 2>&1 &\""
  $PB -c "Set :CFBundleIdentifier $id" "$app/Contents/Info.plist" 2>/dev/null \
    || $PB -c "Add :CFBundleIdentifier string $id" "$app/Contents/Info.plist"
  $PB -c "Add :LSUIElement bool true" "$app/Contents/Info.plist" 2>/dev/null || true
  [ -f "$ICON" ] && cp -X "$ICON" "$app/Contents/Resources/applet.icns"
  xattr -cr "$app"
  codesign --force --deep --sign - "$app" 2>/dev/null
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"
  mdimport "$app" 2>/dev/null || true
  echo "built $app"
}

make_app "Mac"      local.machine.mac      'open -na Ghostty --args --title=mac -e /bin/zsh -lic mac'
