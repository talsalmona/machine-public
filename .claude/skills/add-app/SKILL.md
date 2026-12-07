---
name: add-app
description: Install an app or CLI tool on this Mac the reproducible way (Brewfile, install-apps.sh, or toolchains.sh), then the README and the changelog. Use whenever the user asks to install something.
---
# Add an app or tool

1. **Find the source**, in this order of preference:
   - Homebrew formula or cask: `brew info <name>` / `brew info --cask <name>` (or `brew search`).
   - A GitHub release or vendor install script: read the script fully before running it; then add it to `scripts/install-apps.sh`.
   - Language package (cargo/npm/uv tool): add to `scripts/toolchains.sh`.
   - Mac App Store: `mas search` → `mas "<Name>", id: <id>` in the Brewfile.
2. **Add it to the right file** (Brewfile sections: CLI essentials / Languages / Apps). Don't install anything that isn't recorded.
   An app or LaunchAgent that doesn't come from a Brewfile cask (install-apps.sh, a vendor installer) also goes into
   `EXTRA_APPS` / `KNOWN_AGENTS_EXTRA` in `machine.local`, or `mac doctor` reports it as installed outside ~/machine.
3. **Install**: `brew bundle --file ~/machine/Brewfile` (or run the script).
4. **GUI app?**
   - Get its bundle id: `mdls -raw -name kMDItemCFBundleIdentifier "/Applications/<App>.app"`.
   - Don't add it to the Dock (it holds only DOCK_APPS from machine.local) unless asked.
   - Open it with `open "/Applications/<App>.app"` (a name may not resolve right after install). If it needs a sign-in, tell the user.
5. **Record it**: a `CHANGELOG.md` entry (date, what, why), and an update to the README "What's installed" list.
6. **Commit and push** with a clear message.
