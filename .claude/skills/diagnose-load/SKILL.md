---
name: diagnose-load
description: Find out why this Mac is slow, hot, loud or unresponsive and say how to fix it. Covers CPU hogs, memory pressure and swap, a full disk, heat throttling and stuck or leftover processes (many Claude sessions, parallel Rust builds). Use when the user says the Mac is slow, laggy, loaded, hot, the fans are on, builds crawl, the disk is full, or asks what is using CPU, memory or disk.
---
# Diagnose a loaded Mac

Everything here is read-only until step 4. Never stop a process or delete anything without asking first.

## 1. Measure
Run `mac load` (scripts/load.py). It measures for 2 seconds and prints findings (HIGH / warn / ok) for CPU, memory and swap,
disk, heat and power, then processes grouped by what they belong to.
- Load comes and goes. If the user reports slowness that the report doesn't show, run it again 2 or 3 times, 20 s apart, before concluding.
- If Disk is `warn` or `HIGH`, or the user asks about disk space, also run `mac load --deep` (takes about a minute).
- This session is itself one of the "Claude Code sessions" processes, and so is its build if it runs one. Don't report your own work as the cause without saying so.

## 2. Find the root cause, not the symptom
Read the findings in this order; an earlier one usually explains the later ones.

| Finding | It usually means | Confirm with |
|---|---|---|
| Memory `HIGH`, "swapping right now" | Real memory shortage. This is the one that freezes the whole machine | Biggest users line; `top -l 1 -o mem -n 15 -stats pid,command,mem` |
| Swap used but not swapping | An earlier peak that has passed. Costs disk only | Nothing to fix; a restart clears it |
| CPU `HIGH`, several cargo builds | Each build runs one job per core, so N builds ask for N × cores | `ps -Ao pid,ppid,etime,args \| grep -E "[c]argo (build\|test\|check\|run\|tauri)"` shows which sessions own them |
| CPU `HIGH`, one process, running long | Stuck process | `ps -p <pid> -o etime,args=`; `sample <pid> 3` shows what it is doing |
| Process without a parent (ppid 1) | Left over after its session or terminal closed | `ps -p <pid> -o lstart,args=` |
| kernel_task high, or "throttled" | Heat. kernel_task is the brake, not the cause | `pmset -g therm`; look at what else is busy |
| Spotlight indexing | A build wrote many files into an indexed folder | `mdfind -onlyin ~/projects -count 'kMDItemFSName == "package.json"'` must be 0 |
| macOS update in the background | Download or unpack of an update | Finishes by itself |
| Low Power Mode on | macOS caps CPU speed | `pmset -g \| grep lowpowermode` |
| Disk low | Build output and caches | `mac load --deep` |

To see which folder a Claude session or a build belongs to: `lsof -a -p <pid> -d cwd -Fn | tail -1`.

## 3. Report
Answer in this shape, shortest first:
1. **Cause** in one sentence, with the number that shows it (for example "three cargo builds at once: 1,700% CPU on 10 cores").
2. **What to do now**, as specific commands or clicks, most effective first.
3. **How to stop it recurring**, only if there is a real setting for it.
If nothing is under strain, say so plainly and name the heaviest thing anyway.

## 4. Fix (only what the user approves)
| Cause | Now | Durable |
|---|---|---|
| Parallel cargo builds | Let one finish; stop the others with Ctrl-C in their session | Already capped: `jobs = 5` in `dotfiles/cargo/config.toml` (linked to ~/.cargo/config.toml). Lower it if three or more builds at once are normal |
| Memory shortage | Quit the biggest app or session the user doesn't need | Fewer sessions open at once; `rust-analyzer` and each Claude session cost memory even when idle |
| Stuck or leftover process | `kill <pid>`, wait 5 s, check; `kill -9 <pid>` only if it ignores that and the user agrees | Note which tool left it behind |
| Heat | Reduce parallel work; plug in; hard surface | Same `jobs` cap |
| Disk full | From `mac load --deep`: `cargo clean` in unused projects, delete `node_modules` / `.venv` of projects not in use, `brew cleanup -s`, `nix store gc`, `uv cache clean`, `npm cache clean --force` | none |
| Spotlight indexing code | Wait | ~/projects in System Settings › Spotlight › Search Privacy (`mac doctor` checks it) |
| Low Power Mode | System Settings › Battery | leave to the user |

Rules:
- Ask before every `kill` and every delete, naming the process (with its folder) or the path and its size.
- Never stop: `kernel_task`, `WindowServer`, `launchd`, `mds*` (it restarts and starts over), this session's own process tree, or Postgres started by devbox while a dev server uses it.
- Never delete inside a project's source. Only build output and caches that a command can restore, and say which command restores it.
- A durable change (cargo jobs, any config) is a machine change: follow the change-setting skill (dotfiles, CHANGELOG, commit, push).
- After a fix, run `mac load` again and report the before and after numbers.

## Thresholds the script uses
CPU: warn above 0.8 × cores load or 75% busy, HIGH above 1.5 × cores or 95%. Memory: macOS's own pressure level
(warning / critical), or active swapping, or more than 4 GB swap. Disk: warn under 40 GB or 12% free, HIGH under 15 GB or 5%.
Change them in `scripts/load.py` if they prove too noisy or too quiet.
