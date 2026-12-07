#!/bin/zsh
# System settings that need root. Run: sudo ~/machine/scripts/sudo-setup.sh  (safe to re-run)
# Each section checks its own result; the script exits 1 if any section failed.
set -u
[ "$EUID" -eq 0 ] || { echo "run with sudo"; exit 1; }
U=${SUDO_USER:?run with sudo from your own account}; H=$(eval echo ~$U)
rc=0

echo "== Touch ID for sudo"
# sudo_local is included by /etc/pam.d/sudo and survives macOS updates.
# macOS 26 refuses writes to /etc/pam.d from an osascript admin prompt ("operation not permitted"): run this from a terminal.
# Note: inside tmux Touch ID is not offered (sudo falls back to the password) unless pam-reattach is added.
SL=/etc/pam.d/sudo_local
if grep -q '^auth.*pam_tid\.so' $SL 2>/dev/null; then
  echo "already on"
else
  { [ -e $SL ] || printf '# sudo_local: local config file which survives system update and is included for sudo\n' > $SL
    printf 'auth       sufficient     pam_tid.so\n' >> $SL
    chown root:wheel $SL; chmod 444 $SL; } 2>/dev/null
  grep -q '^auth.*pam_tid\.so' $SL && echo "enabled" || { echo "FAILED to write $SL (run from Ghostty; if it still fails, give Ghostty Full Disk Access)"; rc=1; }
fi

echo "== Firewall on, stealth mode on"
# Signed apps keep being allowed automatically; loopback (localhost dev servers) is never filtered.
FW=/usr/libexec/ApplicationFirewall/socketfilterfw
$FW --setglobalstate on >/dev/null; $FW --setstealthmode on >/dev/null
$FW --getglobalstate | grep -q "enabled" && echo "firewall on" || { echo "FAILED to enable the firewall"; rc=1; }
$FW --getstealthmode | grep -q "is on"   && echo "stealth on"  || { echo "FAILED to enable stealth mode"; rc=1; }

echo "== Spotlight: don't index code (node_modules, target/, .venv churn)"
VC=/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist
PB=/usr/libexec/PlistBuddy
# macOS 26 protects .Spotlight-V100 (TCC): even root can't read it unless the calling app has Full Disk Access.
if ! head -c1 "$VC" >/dev/null 2>&1; then
  echo "FAILED: can't read $VC (Operation not permitted)."
  echo "Either give your terminal Full Disk Access (System Settings › Privacy & Security) and re-run,"
  echo "or add ~/projects by hand: System Settings › Spotlight › Search Privacy › +"
  rc=1
else
  for dir in "$H/projects"; do
    if $PB -c "Print :Exclusions" "$VC" 2>/dev/null | grep -qx "    $dir"; then
      echo "already excluded: $dir"; continue
    fi
    $PB -c "Add :Exclusions array" "$VC" 2>/dev/null
    $PB -c "Add :Exclusions: string $dir" "$VC" 2>/dev/null
    if $PB -c "Print :Exclusions" "$VC" 2>/dev/null | grep -qx "    $dir"; then echo "excluded $dir"
    else echo "FAILED to exclude $dir"; rc=1; fi
  done
  # SIP blocks restarting mds on macOS 26; the exclusion applies after the next restart.
  launchctl kickstart -k system/com.apple.metadata.mds 2>/dev/null && echo "restarted Spotlight indexer" \
    || echo "couldn't restart the indexer (SIP); restart the Mac to apply"
fi

exit $rc
