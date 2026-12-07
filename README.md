# machine: a Mac that Claude Code manages

An opinionated macOS setup in the spirit of [Omarchy](https://omarchy.org), DHH's "malleable OS for the age of agents".
Omarchy gives your coding agent the tools and skills to understand, fix and shape a whole Linux system. A Mac can't be
re-shipped as a distro, so here this repo plays that part: **every change to the Mac goes through a Claude Code session,
and every change lands in git.**

You say "install Postgres", "turn off autocorrect" or "why is my Mac so slow?". Claude makes the change the reproducible
way (Brewfile, `defaults write`, a dotfile), verifies it, logs it in `CHANGELOG.md` with the reason, commits and pushes.
What this adds is a record: the repo is the source of truth for your own changes, and `mac doctor` checks every day that
the Mac still matches it.

## How it works

- **`CLAUDE.md`** holds the rules Claude follows: every change reproducible, CLI before UI automation, no bloat,
  no secrets in git, every change logged. A global `~/.claude/CLAUDE.md` (from `dotfiles/claude/`) makes every Claude
  session on the Mac, in any folder, follow the same rules or send you to `mac`.
- **Skills** in `.claude/skills/` make Claude follow the same steps every time: `add-app`, `remove-app`,
  `change-setting`, `new-theme`, `diagnose-load`.
- **`mac doctor`** is a read-only check that the Mac matches the repo. It catches the drift a plain dotfiles repo misses:
  - packages: the Brewfile is satisfied
  - **unrecorded installs**: Homebrew packages, apps and LaunchAgents/Daemons that nothing in the repo accounts for
  - **settings drift**: it reads back every `defaults write` in `macos.sh` and lists the ones macOS no longer has
  - dotfile links, toolchains, projects, sign-ins, FileVault, firewall, Touch ID for sudo
  - current load (CPU, memory pressure, swap, disk)
  - with `--full`: pending macOS updates, and Homebrew packages with known vulnerabilities that a released version fixes
    (Homebrew's built-in `brew vulns`, which asks OSV.dev; apps aren't covered, they update themselves)
- **A version history.** `versions.txt` lists everything installed with its version, and is committed whenever it changes.
  When a supply-chain attack or vulnerability is announced, `git log -p versions.txt` shows whether your Mac had the
  affected version, and from when to when. (A Brewfile can't pin versions, and most apps update themselves anyway.)
- **A daily doctor run** (LaunchAgent) records versions, runs `mac doctor --full`, writes `~/Library/Logs/mac-doctor.log` and shows a notification only when a check fails.
- **gitleaks** runs as a pre-commit hook, so a token never lands in the repo.
- **Your own values stay out of git**: emails, project names, Dock apps and Chrome accounts go in `machine.local`.
  Facts about your Mac and projects that Claude should know go in `CLAUDE.local.md`. Both are git-ignored.

## What's here

| Path | Purpose |
|---|---|
| `CLAUDE.md` | Rules and layout for Claude Code; imports `CLAUDE.local.md` |
| `CHANGELOG.md` | Dated log of every change made to the machine, and why |
| `Brewfile` | Every Homebrew package and app (`brew bundle`) |
| `macos.sh` | System settings via `defaults write` (keyboard, Finder, Dock, Siri/Apple Intelligence off, privacy). Safe to re-run |
| `bin/mac` | The `mac` command (below) |
| `machine.local.example` | Template for this Mac's own values: projects, extra apps, Dock, Chrome accounts, cloud checks |
| `CLAUDE.local.md.example` | Template for machine facts and project notes for Claude |
| `themes/` | Themes for `mac theme` (Ghostty, tmux, bat, fzf, macOS light/dark) |
| `.claude/skills/` | add-app, remove-app, change-setting, new-theme, diagnose-load |
| `scripts/doctor.sh` | `mac doctor`. Personal checks go in `scripts/doctor.local.sh` (see the `.example`) |
| `scripts/settings_check.py` | Used by doctor: compares `macos.sh` with what macOS reports |
| `scripts/versions.sh` | Writes `versions.txt`: every Homebrew formula and cask, app and toolchain with its version. `mac update` and the daily run commit it when it changes |
| `scripts/doctor-daily.sh` | Daily run from the LaunchAgent `local.machine.doctor`: records versions, runs `mac doctor --full`, notifies on failure |
| `scripts/load.py` | `mac load`: why the Mac is slow right now (CPU, memory, swap, disk, heat), with likely cause and fix |
| `scripts/link.sh` | Symlinks `dotfiles/`, merges Claude Code's `settings.json` (Claude rewrites that file), installs LaunchAgents |
| `scripts/toolchains.sh` | Node LTS (fnm), Python (uv, default `python3`), Rust stable (rustup) |
| `scripts/install-apps.sh` | Apps not in Homebrew (GitHub releases, vendor installers) |
| `scripts/sudo-setup.sh` | Root-only settings: Touch ID for sudo, firewall + stealth mode, Spotlight skips ~/projects |
| `scripts/make-launchers.sh` | Builds a Spotlight app **Mac** that opens `mac` in Ghostty |
| `scripts/chrome-profiles.sh` | Lists Chrome accounts from `machine.local` that have no signed-in profile |
| `hooks/pre-commit` | gitleaks secret scan |
| `dotfiles/` | zsh, tmux, Ghostty, git, cargo (half the cores per build, sccache), Claude Code settings and global CLAUDE.md, LaunchAgents |

## What it installs

- **Terminal and shell:** Ghostty, tmux, zsh with fzf, zoxide, eza, bat, direnv
- **CLI:** git, gh, ripgrep, fd, jq, wget, mas, dockutil, ffmpeg, gitleaks
- **Languages:** Node LTS (fnm), Python (uv), Rust stable (rustup) with sccache
- **Apps:** Google Chrome, Claude Desktop, and Claude Code itself
- **Settings:** fast key repeat, no autocorrect or smart quotes, Finder shows everything, minimal Dock,
  Stage Manager and desktop widgets off, Siri and Apple Intelligence off, ad tracking off

It's a starting point. Fork it, then ask Claude to change whatever you disagree with.

## Set up a Mac

1. Install the Xcode Command Line Tools: `xcode-select --install`
2. Install [Homebrew](https://brew.sh):
   `/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"`
3. Fork this repo (keep your fork private if you like), sign in and clone it:
   ```sh
   eval "$(/opt/homebrew/bin/brew shellenv)"
   brew install gh && gh auth login --web --git-protocol https
   gh repo clone <you>/machine ~/machine
   ```
4. Your own values:
   ```sh
   cd ~/machine
   cp machine.local.example machine.local       # projects, Dock, Chrome accounts...
   cp CLAUDE.local.md.example CLAUDE.local.md   # facts about this Mac for Claude
   git config --file ~/.gitconfig.local user.name "Your Name"
   git config --file ~/.gitconfig.local user.email you@example.com
   ```
5. Packages, dotfiles, toolchains, settings:
   ```sh
   brew bundle --file Brewfile
   ./scripts/link.sh
   ./scripts/toolchains.sh
   ./macos.sh
   ./scripts/install-apps.sh
   ./bin/mac theme tokyo-night
   ./scripts/make-launchers.sh
   sudo ./scripts/sudo-setup.sh
   ```
6. Install [Claude Code](https://claude.com/claude-code), open a new terminal and run `mac doctor`. From here on, run `mac` and ask.

Some things need a person: making Chrome the default browser, signing in to apps, and granting privacy permissions
(Input Monitoring, Developer Tools). Log out and back in once so the keyboard settings apply.

## Daily use

| Command | What it does |
|---|---|
| `mac` / `mac -c` / `mac "prompt"` | Claude Code session in ~/machine (new / continue / start with a prompt). Also Spotlight → "Mac" |
| `mac update` | Update everything: pull this repo, re-link dotfiles, Homebrew, Rust, Node LTS, Python, Claude Code; list macOS updates; record versions |
| `mac theme [name]` | Switch theme everywhere: tokyo-night, catppuccin-mocha, catppuccin-latte, gruvbox, rose-pine, nord |
| `mac settings` / `mac link` / `mac log` | Re-apply macos.sh / re-link dotfiles / show recent changes |
| `mac load [--deep]` | Why is the Mac slow, with processes grouped (Claude sessions, Rust builds, Chrome...). `--deep` also measures what fills the disk |
| `mac doctor [--full]` | Check this Mac against the repo. `--full` also lists pending macOS updates and fixable known vulnerabilities |

## Notes

- Built-in macOS apps sit on the sealed system volume and can't be removed without turning off SIP. They stay.
- Gatekeeper quarantine stays on deliberately. The firewall is on with stealth mode; signed apps are still allowed.
- Claude Code rewrites `~/.claude/settings.json` when you change a setting inside it, so that file is merged rather than linked.
  `mac doctor` warns about settings made in Claude Code that aren't in the repo yet.

## License

MIT
