#!/bin/zsh
# Symlink dotfiles into place. Safe to re-run; backs up real files once.
set -e
D=~/machine/dotfiles
link() { mkdir -p "$(dirname "$2")"; [ -e "$2" ] && [ ! -L "$2" ] && mv "$2" "$2.bak"; ln -sfn "$1" "$2"; echo "$2 -> $1"; }
link $D/zsh/zshrc            ~/.zshrc
link $D/zsh/zprofile         ~/.zprofile
link $D/tmux/tmux.conf       ~/.tmux.conf
link $D/ghostty/config       ~/.config/ghostty/config
link $D/claude/CLAUDE.md     ~/.claude/CLAUDE.md
link $D/git/gitconfig        ~/.gitconfig
link $D/cargo/config.toml     ~/.cargo/config.toml
# Claude Code rewrites ~/.claude/settings.json itself (which replaced the symlink), so it is a real
# file: the repo's keys are merged in, and keys set from inside Claude Code are kept. mac doctor checks it.
merge_json() {
  local src=$1 dst=$2 tmp
  [ -L "$dst" ] && cp "$(readlink "$dst")" "$dst.tmp" && mv "$dst.tmp" "$dst"
  if [ -f "$dst" ]; then tmp=$(mktemp); jq -s '.[0] * .[1]' "$dst" "$src" > "$tmp" && mv "$tmp" "$dst"
  else mkdir -p "$(dirname "$dst")"; cp "$src" "$dst"; fi
  chmod 600 "$dst"; echo "$dst <- merged from $src"
}
merge_json $D/claude/settings.json ~/.claude/settings.json
# LaunchAgents from this repo: copied, not linked (launchd may refuse a symlinked plist), reloaded when changed
for src in $D/launchd/*.plist; do
  dst=~/Library/LaunchAgents/${src:t}
  cmp -s "$src" "$dst" && launchctl print gui/$(id -u)/${src:t:r} >/dev/null 2>&1 && continue
  launchctl bootout gui/$(id -u) "$dst" 2>/dev/null || true
  cp "$src" "$dst" && launchctl bootstrap gui/$(id -u) "$dst" && echo "$dst loaded"
done
# This repo's git hooks (gitleaks pre-commit)
git -C ~/machine config core.hooksPath hooks && echo "git hooks -> ~/machine/hooks"
