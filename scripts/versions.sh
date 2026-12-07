#!/bin/zsh
# Record what's installed, with versions, in ~/machine/versions.txt. Its git history shows when each version arrived,
# so after a security announcement you can tell whether this Mac ever had the bad version, and from when to when.
#   versions.sh            print the snapshot
#   versions.sh --commit   write versions.txt; commit and push it if it changed (run by mac update and the daily doctor job)
set -u
M=~/machine
[ -z "${HOMEBREW_PREFIX:-}" ] && eval "$(/opt/homebrew/bin/brew shellenv)"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:$PATH"
command -v fnm >/dev/null && eval "$(fnm env 2>/dev/null)"

snapshot() {
  print "# Installed versions. Written by scripts/versions.sh; don't edit. \`git log -p versions.txt\` shows when each changed."
  print "\n[formulae]  (Homebrew, dependencies included)"
  brew list --formula --versions
  print "\n[casks]  (Homebrew's number; apps that update themselves can be ahead, see [apps])"
  brew list --cask --versions
  print "\n[apps]  (the version each app reports)"
  local app v
  for app in /Applications/*.app(N) ~/Applications/*.app(N); do
    [ -L "$app" ] && continue   # Safari: part of macOS
    v=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2>/dev/null) || v="?"
    print -r -- "${app:t:r} $v"
  done
  print "\n[toolchains]"
  print "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion))"
  command -v node   >/dev/null && print "node $(node -v)"
  command -v python3 >/dev/null && print "$(python3 -V)"
  command -v rustc  >/dev/null && print "$(rustc -V | cut -d' ' -f1,2)"
  command -v claude >/dev/null && print "claude $(claude --version 2>/dev/null | cut -d' ' -f1)"
  command -v cargo  >/dev/null && cargo install --list | grep -v '^ ' | sed 's/:$//; s/ v/ /'
}

if [ "${1:-}" = "--commit" ]; then
  snapshot > $M/versions.txt
  if [ -n "$(git -C $M status --porcelain -- versions.txt)" ]; then
    git -C $M add versions.txt && git -C $M commit -q -m "versions: $(date +%F) snapshot" -- versions.txt \
      || { echo "could not commit versions.txt"; exit 1; }
    git -C $M push -q 2>/dev/null || echo "versions.txt committed; push it later (git -C ~/machine push)"
  fi
else
  snapshot
fi
