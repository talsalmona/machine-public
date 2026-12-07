# This Mac is managed through Claude Code

The control repo is **~/machine**. Read ~/machine/CLAUDE.md for the rules.

- Any install, removal or system/app config change on this computer must be recorded in ~/machine
  (Brewfile / macos.sh / dotfiles / scripts), with a CHANGELOG.md entry, then committed and pushed.
- If the user asks for that kind of change in a session that isn't in ~/machine, either make it following those rules
  (and say so), or suggest they run `mac` in a terminal, which opens a Claude session in ~/machine.
- If something on the machine was changed without being recorded, point it out and offer to record it.
- Code projects live in ~/projects.
- Before any git or PR work in a repo, read its rules from the default branch (`git fetch -q origin && git show origin/main:CLAUDE.md`):
  the checked-out branch may predate them, and Claude Code only loads the CLAUDE.md that is on disk when the session starts.
