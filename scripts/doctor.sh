#!/bin/zsh
# mac doctor: check that this Mac matches ~/machine. Read-only. Exit 1 if anything FAILs.
#   mac doctor          everything except the slow macOS update check
#   mac doctor --full   also ask Apple for pending updates, and check Homebrew packages for known vulnerabilities
set -u
M=~/machine
[ -z "${HOMEBREW_PREFIX:-}" ] && eval "$(/opt/homebrew/bin/brew shellenv)"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:$PATH"
command -v fnm >/dev/null && eval "$(fnm env 2>/dev/null)"

# This Mac's own values (git-ignored); see machine.local.example
PROJECTS=(); EXTRA_APPS=(); KNOWN_AGENTS_EXTRA=''; DOCK_APPS=(); CHROME_ACCOUNTS=(); GCLOUD_PROJECT=''; AWS_PROFILE_CHECK=''
[ -f $M/machine.local ] && source $M/machine.local

fails=0; warns=0
# ${1//\%/%%}: print -P would otherwise swallow a literal % in the message
ok()   { print -P "  %F{green}ok%f    ${1//\%/%%}"; }
warn() { print -P "  %F{yellow}warn%f  ${1//\%/%%}"; [ -n "${2:-}" ] && print -r -- "        → $2"; warns=$((warns+1)); }
fail() { print -P "  %F{red}FAIL%f  ${1//\%/%%}"; [ -n "${2:-}" ] && print -r -- "        → $2"; fails=$((fails+1)); }
sec()  { print -P "%B$1%b"; }
# check <fail|warn> "label" "fix hint" command...
check() { local lvl=$1 label=$2 hint=$3; shift 3; if "$@" >/dev/null 2>&1; then ok "$label"; else $lvl "$label" "$hint"; fi; }

sec "Repo"
check fail "~/machine has no uncommitted changes" "commit and push (rule: every change is recorded)" \
  zsh -c "[ -z \"\$(git -C $M status --porcelain)\" ]"
git -C $M fetch -q 2>/dev/null
check warn "~/machine is in sync with GitHub" "git -C ~/machine pull / push" \
  zsh -c "[ \"\$(git -C $M rev-parse HEAD)\" = \"\$(git -C $M rev-parse @{u})\" ]"
check fail "secret-scan hook is active (gitleaks)" "mac link; brew bundle --file ~/machine/Brewfile" \
  zsh -c "[ \"\$(git -C $M config core.hooksPath)\" = hooks ] && [ -x $M/hooks/pre-commit ] && command -v gitleaks"

sec "Packages and apps"
check fail "Brewfile is satisfied" "brew bundle --file ~/machine/Brewfile" brew bundle check --file $M/Brewfile
for app in $EXTRA_APPS; do
  check fail "$app.app installed" "~/machine/scripts/install-apps.sh" test -d "/Applications/$app.app"
done
check warn "Mac.app Spotlight launcher" "~/machine/scripts/make-launchers.sh" test -d ~/Applications/Mac.app

# Anything installed that no file in this repo accounts for (rule: every install is recorded).
# Known extras and who puts them there: EXTRA_APPS (install-apps.sh), Safari (macOS), Mac (make-launchers.sh),
# Chrome Apps (Chrome), Claude Code URL Handler (Claude Code); launchd: local.machine.* (this repo), com.google.* (Chrome's updater)
KNOWN_APPS=($EXTRA_APPS Safari Mac "Chrome Apps" "Claude Code URL Handler")
KNOWN_AGENTS='^(local\.machine\.|com\.google\.)'
unrecorded() {
  local f n cask_apps
  comm -23 <(brew leaves --installed-on-request | sort) <(brew bundle list --file $M/Brewfile --formula | sort) | sed 's/^/brew /'
  comm -23 <(brew list --cask -1 | sort) <(brew bundle list --file $M/Brewfile --cask | sort) | sed 's/^/cask /'
  cask_apps=$(brew info --json=v2 --installed --cask | jq -r '.casks[].artifacts[] | objects | .app? // empty | .[] | strings')
  for f in /Applications/*.app ~/Applications/*.app ~/Applications/*.localized(N); do
    n=${${f:t}%.*}
    (( ${KNOWN_APPS[(Ie)$n]} )) || print -r -- "$cask_apps" | grep -qxF "${f:t}" || print -r -- "app $n"
  done
  for f in ~/Library/LaunchAgents/*.plist(N) /Library/LaunchAgents/*.plist(N) /Library/LaunchDaemons/*.plist(N); do
    [[ ${f:t:r} =~ $KNOWN_AGENTS ]] || { [ -n "$KNOWN_AGENTS_EXTRA" ] && [[ ${f:t:r} =~ $KNOWN_AGENTS_EXTRA ]]; } || print -r -- "launchd ${f:t:r}"
  done
}
extra=$(unrecorded 2>/dev/null)
if [ -z "$extra" ]; then ok "nothing installed outside ~/machine"
else fail "installed outside ~/machine: ${extra//$'\n'/, }" "record it (add-app skill) or remove it (remove-app skill)"; fi

sec "System settings"
drift=$(python3 $M/scripts/settings_check.py 2>&1)
if [ $? -eq 0 ]; then ok "macos.sh settings are in effect"
else fail "settings differ from macos.sh: ${drift//$'\n'/; }" "mac settings  (or record the new value in macos.sh)"; fi
check warn "Dock holds only DOCK_APPS (${(j:, :)DOCK_APPS})" "mac settings" \
  zsh -c "[ \"\$(dockutil --list | cut -f1 | paste -sd, -)\" = '${(j:,:)DOCK_APPS}' ]"

sec "Dotfiles"
grep '^link ' $M/scripts/link.sh | while read -r _ src dst; do
  src=${src/\$D/$M/dotfiles}; dst=${dst/#\~/$HOME}
  check fail "${dst/#$HOME/~} is linked" "mac link" zsh -c "[ \"\$(readlink '$dst')\" = '$src' ] && [ -e '$dst' ]"
done
# merged, not linked (see link.sh): the repo's keys must be there; extra keys should be recorded
check fail "~/.claude/settings.json has the repo's settings" "mac link" zsh -c \
  "jq -e --slurpfile want $M/dotfiles/claude/settings.json '(. * \$want[0]) == .' ~/.claude/settings.json"
extra=$(jq -r --slurpfile want $M/dotfiles/claude/settings.json \
  '[paths(scalars)|map(tostring)|join(".")] - [$want[0]|paths(scalars)|map(tostring)|join(".")] | .[]' ~/.claude/settings.json 2>/dev/null)
if [ -z "$extra" ]; then ok "~/.claude/settings.json has nothing the repo lacks"
else warn "~/.claude/settings.json has settings not in the repo: ${extra//$'\n'/, }" "copy them into dotfiles/claude/settings.json, or remove them"; fi
for src in $M/dotfiles/launchd/*.plist; do
  check fail "LaunchAgent ${src:t:r} is installed and loaded" "mac link" \
    zsh -c "cmp -s '$src' ~/Library/LaunchAgents/${src:t} && launchctl print gui/\$(id -u)/${src:t:r}"
done
check warn "a theme is set" "mac theme tokyo-night" test -s ~/.config/mac/current-theme

sec "Toolchains"
check fail "node (fnm)"   "~/machine/scripts/toolchains.sh" node -v
check fail "default python3 is uv's" "uv python install --default" zsh -c '[ "$(command -v python3)" = "$HOME/.local/bin/python3" ] && python3 -V'
check fail "rust stable"  "~/machine/scripts/toolchains.sh" rustc -V
check fail "claude"       "install Claude Code" zsh -c 'command -v claude'

sec "Projects"
for r in $PROJECTS; do
  check fail "~/projects/${r:t}" "gh repo clone $r ~/projects/${r:t}" test -d ~/projects/${r:t}/.git
done

sec "Sign-ins"
check fail "GitHub (gh)" "gh auth login --web --git-protocol https" gh auth status
check warn "GitHub repos commit as the no-reply email" "put user.email in ~/.gitconfig-github.local (see dotfiles/git/gitconfig)" \
  zsh -c 't=$(mktemp -d); git -C $t init -q; git -C $t remote add origin https://github.com/x/y.git; e=$(git -C $t config user.email); rm -rf $t; [[ $e == *@users.noreply.github.com ]]'
[ -n "$AWS_PROFILE_CHECK" ] && check warn "AWS SSO (profile $AWS_PROFILE_CHECK)" "aws sso login --profile $AWS_PROFILE_CHECK" \
  aws sts get-caller-identity --profile $AWS_PROFILE_CHECK
[ -n "$GCLOUD_PROJECT" ] && check warn "gcloud default project is $GCLOUD_PROJECT" "gcloud config set project $GCLOUD_PROJECT" \
  zsh -c "[ \"\$(gcloud config get-value project 2>/dev/null)\" = $GCLOUD_PROJECT ]"
check warn "Chrome is the default browser" "System Settings › Desktop & Dock › Default web browser" \
  zsh -c "plutil -convert json -o - ~/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist | jq -e '.LSHandlers[]|select(.LSHandlerURLScheme==\"https\")|.LSHandlerRoleAll==\"com.google.chrome\"'"

for a in $CHROME_ACCOUNTS; do
  check warn "Chrome profile signed in: $a" "Chrome › profile icon › Add profile › Sign in" \
    jq -e --arg a "$a" '.profile.info_cache | to_entries | any(.value.user_name==$a)' "$HOME/Library/Application Support/Google/Chrome/Local State"
done

sec "Security and system"
FW=/usr/libexec/ApplicationFirewall/socketfilterfw
R="sudo ~/machine/scripts/sudo-setup.sh  (from your terminal)"
check fail "FileVault is on" "System Settings › Privacy & Security › FileVault" zsh -c 'fdesetup status | grep -q "is On"'
check fail "firewall is on" "$R" zsh -c "$FW --getglobalstate | grep -q enabled"
check fail "firewall stealth mode is on" "$R" zsh -c "$FW --getstealthmode | grep -q 'is on'"
check fail "Touch ID for sudo" "$R" grep -q '^auth.*pam_tid\.so' /etc/pam.d/sudo_local
check warn "Spotlight skips ~/projects" "System Settings › Spotlight › Search Privacy › + ~/projects" \
  zsh -c '[ "$(mdfind -onlyin ~/projects -count "kMDItemFSName == \"package.json\"")" = 0 ]'

sec "Load right now (mac load for details)"
# Load is a passing state, not drift from the repo, so it only ever warns.
python3 $M/scripts/load.py --brief 2>/dev/null | while IFS=$'\t' read -r lvl area text hint; do
  if [ "$lvl" = ok ]; then ok "$area: $text"; else warn "$area: $text" "${hint:-mac load}"; fi
done
[ ${pipestatus[1]} -eq 0 ] || warn "load check did not run" "python3 ~/machine/scripts/load.py"

# Personal checks (git-ignored): see scripts/doctor.local.sh.example
[ -f $M/scripts/doctor.local.sh ] && source $M/scripts/doctor.local.sh

if [ "${1:-}" = "--full" ]; then
  up=$(softwareupdate -l 2>&1 | grep -E '^\s*\* Label' | sed 's/.*Label: //')
  # a newer major macOS is offered permanently; only minor/Safari updates count as pending
  cur=$(sw_vers -productVersion | cut -d. -f1)
  pend=$(print -r -- "$up" | grep -v -E "^macOS [^0-9]*$((cur+1))\.|^macOS $((cur+1))\." | grep . )
  if [ -z "$pend" ]; then ok "no pending macOS updates"; else warn "pending updates: ${pend//$'\n'/, }" "softwareupdate -i <label> (restart needed for macOS)"; fi

  # Known vulnerabilities (OSV.dev, through Homebrew's built-in `brew vulns`; sends package names and versions to OSV).
  # Only ones with a released fix count: those an update can solve. Apps (casks) aren't covered; they update themselves.
  # versions.txt's git history answers "did this Mac ever have version X, and when".
  # brew vulns exits 1 when it finds something, so "did it run" comes from its JSON, not its exit code
  vj=$(brew vulns --deps --brewfile=$M/Brewfile --fix-available --json 2>/dev/null)
  if print -r -- "$vj" | jq -e '.checked' >/dev/null 2>&1; then
    vl=$(print -r -- "$vj" | jq -r '[.findings[] | "\(.formula) \(.version)"] | join(", ")' 2>/dev/null)
    vn=$(print -r -- "$vj" | jq '[.findings[].vulnerabilities[]] | length' 2>/dev/null)
    if [ "${vn:-0}" = 0 ]; then ok "no known vulnerabilities with a released fix ($(print -r -- "$vj" | jq .checked) Homebrew packages)"
    else warn "known vulnerabilities with a released fix: $vn in $vl" "mac update  (details: brew vulns --deps --brewfile=~/machine/Brewfile --fix-available)"; fi
  else warn "vulnerability check did not run (offline?)" "brew vulns --deps --brewfile=~/machine/Brewfile"; fi
fi

print
if [ $fails -gt 0 ]; then print -P "%F{red}$fails failed%f, $warns warning(s)"; exit 1
else print -P "%F{green}all required checks passed%f, $warns warning(s)"; fi
