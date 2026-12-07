---
name: remove-app
description: Uninstall an app or tool from this Mac and remove every trace of it from the ~/machine repo. Use whenever the user asks to remove or uninstall something.
---
# Remove an app or tool

1. Find where it came from: `grep -rn <name> ~/machine` (Brewfile, scripts/, dotfiles/, macos.sh).
2. Quit it if it's running (`osascript -e 'quit app "<App>"'`). Ask first if it might be in use, e.g. a server or Postgres.
3. Uninstall it: `brew uninstall [--cask] [--zap] <name>`. Use `--zap` only if the user wants its data and settings gone too; say so.
   Things not from brew: delete the .app, and look for LaunchAgents/LaunchDaemons, login items (`sfltool dumpbtm`) and helper files.
4. Remove its lines from Brewfile, scripts, the README, and `EXTRA_APPS` / `KNOWN_AGENTS_EXTRA` in `machine.local`.
5. Add a CHANGELOG entry, then commit and push.
6. Built-in macOS apps are on the sealed system volume: explain that they can't be removed without turning off SIP, and offer to hide them instead.
