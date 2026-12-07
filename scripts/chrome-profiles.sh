#!/bin/zsh
# Chrome profiles, one per Google account (CHROME_ACCOUNTS in machine.local). Reports which have no signed-in profile yet.
# Adding a profile is manual: Chrome › profile icon › Add profile › Sign in.
set -u
CHROME_ACCOUNTS=(); [ -f ~/machine/machine.local ] && source ~/machine/machine.local
LS="$HOME/Library/Application Support/Google/Chrome/Local State"
missing=0
for a in $CHROME_ACCOUNTS; do
  if jq -e --arg a "$a" '.profile.info_cache // {} | to_entries | any(.value.user_name==$a)' "$LS" >/dev/null 2>&1
  then echo "signed in: $a"; else echo "MISSING:   $a  → Chrome › profile icon › Add profile › Sign in"; missing=1; fi
done
exit $missing
