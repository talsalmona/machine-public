---
name: change-setting
description: Change a macOS system setting or an app's config on this Mac reproducibly (macos.sh defaults or dotfiles). Use for any "change/turn off/enable X" request about the OS or an app.
---
# Change a setting

1. **Find the CLI way**, in this order of preference:
   - An app config file in `dotfiles/` (Ghostty, tmux, zsh, git, Claude). Edit it in the repo, never the linked copy.
   - `defaults write` → add it to the right section of `macos.sh` with a short comment. To find a key, compare
     `defaults read <domain>` before and after the user toggles it in the UI.
   - `pmset`, `scutil`, `systemsetup`, `networksetup`: commands that need sudo go in a clearly marked block, and the user runs them.
   - UI automation (osascript / System Events) only as a last resort; document why.
2. **Apply** it (run the line or `mac settings`; `killall Dock|Finder|SystemUIServer` as needed) and **verify** with `defaults read`.
3. Say whether it needs a logout or restart.
4. Add a CHANGELOG entry (with how to undo it, if that isn't obvious), then commit and push.
