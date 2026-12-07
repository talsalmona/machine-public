# ~/machine: control repo for this Mac

This repo is the source of truth for how this laptop is set up. All installs, removals and
system or app config changes are made through Claude Code sessions and recorded here.

## Rules
- Every change is made in a reproducible way: Brewfile (packages/apps), macos.sh (system defaults),
  dotfiles/ (configs, symlinked into place), or scripts/.
- Order of preference: CLI / config file > `defaults write` > UI automation (last resort, documented).
- Log every change in CHANGELOG.md (date, what, why). Update README.md when installs, layout or rebuild steps change. Then commit and push.
- Keep the machine minimal: no bloatware, no apps "just in case".
- Never commit secrets (tokens, keys, .env). A gitleaks pre-commit hook (hooks/pre-commit) enforces it; never bypass it with --no-verify.
- Personal values (emails, accounts, project names, hostnames) go in `machine.local` or `CLAUDE.local.md`, both git-ignored, never in tracked files.
- After a change, `mac doctor` should still pass; add a check to scripts/doctor.sh (or doctor.local.sh for personal checks) for anything new that can drift.
- All code projects live in ~/projects (one folder per repo).

## Layout
- Brewfile: `brew bundle --file ~/machine/Brewfile`
- macos.sh: idempotent system settings; safe to re-run
- scripts/sudo-setup.sh: settings that need root. Run it from the terminal app; from a Claude session macOS blocks parts of it (/etc/pam.d, Spotlight config)
- dotfiles/: linked by `scripts/link.sh`, except ~/.claude/settings.json (merged, since Claude Code rewrites it) and dotfiles/launchd/ (copied and loaded)
- bin/mac: the `mac` command. `mac doctor` checks the Mac against this repo (also runs daily from the LaunchAgent local.machine.doctor, log in ~/Library/Logs/mac-doctor.log); `mac load` (scripts/load.py) explains a slow Mac (skill: diagnose-load)
- dotfiles/cargo/config.toml: global cargo settings (half the cores per build, sccache, light debug info). They apply to every Rust project here
- machine.local / CLAUDE.local.md: this Mac's own values and facts (copied from the .example files)
- versions.txt: installed versions, written and committed by scripts/versions.sh (mac update, daily job). After a security announcement, `git log -p versions.txt` shows whether and when this Mac had the affected version
- CHANGELOG.md: history of changes

@CLAUDE.local.md
