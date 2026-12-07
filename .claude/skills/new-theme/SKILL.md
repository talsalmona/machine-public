---
name: new-theme
description: Add or edit a theme for `mac theme` (Ghostty + tmux + bat + fzf + macOS light/dark). Use when the user wants a new color scheme or a change to the theming.
---
# Themes

How theming works:
- Themes are `~/machine/themes/<name>.theme`: shell `key=value` lines read by `bin/mac` (`cmd_theme`).
- Keys: `appearance` (dark|light), `ghostty` (a name from `ghostty +list-themes`), `bat` (a name from `bat --list-themes`),
  and `bg`, `fg`, `muted`, `accent` (hex colors for the tmux status bar and fzf).
- `mac theme <name>` writes the generated files into `~/.config/mac/theme/`, which are not in the repo. They are included by
  `dotfiles/ghostty/config` (`config-file`), `dotfiles/tmux/tmux.conf` (`source-file -q`) and `dotfiles/zsh/zshrc`.
- Claude Code's theme is `auto`, so it follows macOS light/dark.

To add a theme:
1. Check that the Ghostty and bat names exist (`/Applications/Ghostty.app/Contents/MacOS/ghostty +list-themes`, `bat --list-themes`). If bat lacks one, use the closest match.
2. Take the colors from the theme's official palette.
3. Create `themes/<name>.theme`, run `mac theme <name>`, and have the user check it.
4. Add a CHANGELOG entry and a README theme list update, then commit.
To theme a new tool, extend `cmd_theme` in `bin/mac` and include the generated file from that tool's dotfile.
