#!/bin/zsh
# Run by the LaunchAgent local.machine.doctor (daily at 10:00, or on wake if asleep then).
# Records installed versions (versions.txt), runs mac doctor --full. Saves the report to ~/Library/Logs/mac-doctor.log; posts a macOS notification only if a check failed.
LOG=~/Library/Logs/mac-doctor.log
~/machine/scripts/versions.sh --commit >/dev/null 2>&1   # record versions first: apps update themselves
{ print "== $(date '+%F %T')"; ~/machine/scripts/doctor.sh --full; } 2>&1 | sed $'s/\e\\[[0-9;]*m//g' > $LOG
st=${pipestatus[1]}
grep -q 'FAIL ' $LOG || exit 0
n=$(grep -c 'FAIL ' $LOG); first=$(grep -m1 'FAIL ' $LOG | sed 's/^ *FAIL *//' | cut -c1-120)
osascript -e "display notification \"${first//\"/'}\" with title \"mac doctor: $n check(s) failed\" subtitle \"Run mac doctor\" sound name \"Basso\""
exit $st
