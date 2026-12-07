#!/usr/bin/env python3
"""mac load: why is this Mac slow right now? Read-only.

    mac load            CPU, memory, swap, disk, heat: findings with a likely cause and a fix
    mac load --deep     also measure what fills the disk (build output, caches); takes a minute
    mac load --brief    one line per area, tab-separated (level, area, text, hint); used by mac doctor

Standard library only, so it also runs on the system Python.
"""
import glob
import os
import re
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
GB = 1024 ** 3
SAMPLE_SECONDS = 2


def run(cmd, timeout=30):
    """Output of a command, or '' when it fails or times out."""
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def sysctl(name):
    return run(["sysctl", "-n", name]).strip()


def to_bytes(text):
    """'310M', '4224K+', '1.2G-' as top prints them."""
    match = re.match(r"([\d.]+)([BKMGT]?)", text)
    if not match:
        return 0
    return int(float(match.group(1)) * {"": 1, "B": 1, "K": 1024, "M": 1024 ** 2, "G": GB, "T": 1024 ** 4}[match.group(2)])


def human(size):
    for unit in ("B", "K", "M", "G", "T"):
        if abs(size) < 1024 or unit == "T":
            return f"{size:.0f}{unit}" if unit in "BKM" else f"{size:.1f}{unit}"
        size /= 1024
    return ""


def etime_seconds(text):
    """ps etime: [[dd-]hh:]mm:ss."""
    days, _, rest = text.rpartition("-")
    parts = [int(p) for p in rest.split(":")]
    while len(parts) < 3:
        parts.insert(0, 0)
    return int(days or 0) * 86400 + parts[0] * 3600 + parts[1] * 60 + parts[2]


def vm_counters():
    out = run(["vm_stat"])
    page = int(re.search(r"page size of (\d+)", out).group(1)) if "page size" in out else 16384
    values = {m.group(1): int(m.group(2)) for m in re.finditer(r'^"?([^":]+)"?:\s+(\d+)\.', out, re.M)}
    return page, values


RUST = {"rustc", "cargo", "rustdoc", "clippy-driver", "ld", "cc", "clang", "build-script-build", "sccache", "rust-lld"}
NODE = {"node", "npm", "npx", "vite", "tsc", "esbuild", "tsserver", "pnpm", "yarn", "bun"}
SPOTLIGHT = {"mds", "mds_stores", "mdworker", "mdworker_shared", "mdsync", "corespotlightd", "spotlightknowledged"}


def family(comm):
    """Group a process by what it belongs to, so 40 helpers show as one line."""
    base = os.path.basename(comm)
    low = base.lower()
    if low == "claude" or "/claude/versions/" in comm or "/.local/share/claude/" in comm:
        return "Claude Code sessions"
    if "Google Chrome" in comm:
        return "Chrome"
    app = re.search(r"/([^/]+)\.app/", comm)
    if app and not comm.startswith("/System/") and not comm.startswith("/usr/"):
        return app.group(1)
    if low == "rust-analyzer":
        return "rust-analyzer"
    if low in RUST:
        return "Rust builds"
    if low in NODE:
        return "Node"
    if low.startswith("python") or low == "uv":
        return "Python"
    if low in SPOTLIGHT:
        return "Spotlight indexing"
    if low.startswith("postgres"):
        return "Postgres"
    if low.startswith("nix"):
        return "Nix"
    return base


def sample():
    """One snapshot: per-process CPU (measured over SAMPLE_SECONDS) and memory, plus system counters."""
    _, before = vm_counters()
    top = run(["top", "-l", "2", "-s", str(SAMPLE_SECONDS), "-stats", "pid,cpu,mem"], timeout=60)
    page, after = vm_counters()
    block = top.split("PID ")[-1]  # the second sample; the first has no CPU figures
    usage = {}
    for line in block.splitlines()[1:]:
        cols = line.split()
        if len(cols) >= 3 and cols[0].isdigit():
            usage[int(cols[0])] = (float(cols[1]), to_bytes(cols[2]))
    idle = re.findall(r"CPU usage:.*?([\d.]+)% idle", top)
    procs = []
    for line in run(["ps", "-Ao", "pid=,ppid=,etime=,comm="]).splitlines():
        cols = line.split(None, 3)
        if len(cols) < 4 or int(cols[0]) not in usage:
            continue
        pid = int(cols[0])
        procs.append({"pid": pid, "ppid": int(cols[1]), "age": etime_seconds(cols[2]), "comm": cols[3],
                      "name": os.path.basename(cols[3]), "family": family(cols[3]),
                      "cpu": usage[pid][0], "mem": usage[pid][1]})
    swap = re.search(r"used = ([\d.]+)M", sysctl("vm.swapusage"))
    therm = re.search(r"CPU_Speed_Limit\s*=\s*(\d+)", run(["pmset", "-g", "therm"]))
    stat = os.statvfs("/System/Volumes/Data")
    return {
        "ncpu": int(sysctl("hw.ncpu") or 1),
        "ram": int(sysctl("hw.memsize") or 0),
        "load": [float(x) for x in re.findall(r"[\d.]+", sysctl("vm.loadavg"))][:3],
        "idle": float(idle[-1]) if idle else None,
        "pressure": int(sysctl("kern.memorystatus_vm_pressure_level") or 1),
        "swap_used": float(swap.group(1)) * 1024 ** 2 if swap else 0,
        "swapouts": (after.get("Swapouts", 0) - before.get("Swapouts", 0)) * page,
        "swapins": (after.get("Swapins", 0) - before.get("Swapins", 0)) * page,
        "compressed": after.get("Pages occupied by compressor", 0) * page,
        "disk_free": stat.f_bavail * stat.f_frsize,
        "disk_total": stat.f_blocks * stat.f_frsize,
        "speed_limit": int(therm.group(1)) if therm else 100,
        "low_power": "lowpowermode         1" in run(["pmset", "-g"]),
        "on_battery": "Battery Power" in run(["pmset", "-g", "batt"]),
        "procs": procs,
    }


def by_family(procs):
    groups = {}
    for proc in procs:
        group = groups.setdefault(proc["family"], {"cpu": 0.0, "mem": 0, "count": 0})
        group["cpu"] += proc["cpu"]
        group["mem"] += proc["mem"]
        group["count"] += 1
    return groups


def analyse(snap):
    """Findings: (level, area, what, why/fix lines). Levels: ok, warn, fail."""
    findings = []
    groups = by_family(snap["procs"])
    ncpu = snap["ncpu"]

    def add(level, area, what, *fixes):
        findings.append((level, area, what, list(fixes)))

    def top_families(key, count=3):
        ranked = sorted(groups.items(), key=lambda kv: -kv[1][key])[:count]
        if key == "cpu":
            return ", ".join(f"{name} {g['cpu']:.0f}%" for name, g in ranked if g["cpu"] >= 5)
        return ", ".join(f"{name} {human(g['mem'])}" for name, g in ranked)

    # --- CPU
    load1 = snap["load"][0] if snap["load"] else 0
    ratio = load1 / ncpu
    busy = 100 - snap["idle"] if snap["idle"] is not None else 0
    cpu_level = "fail" if ratio > 1.5 or busy > 95 else "warn" if ratio > 0.8 or busy > 75 else "ok"
    cpu_text = f"load {load1:.1f} on {ncpu} cores, {busy:.0f}% busy"
    if cpu_level == "ok":
        add("ok", "CPU", cpu_text)
    else:
        add(cpu_level, "CPU", f"{cpu_text}. Top: {top_families('cpu') or 'nothing above 5%'}")

    cargos = [p for p in snap["procs"] if p["name"] == "cargo"]
    rust = groups.get("Rust builds", {"cpu": 0, "count": 0})
    if len(cargos) > 1 and rust["cpu"] > 100:
        jobs = max(2, ncpu // len(cargos))
        add("warn", "CPU", f"{len(cargos)} cargo builds run at once ({rust['count']} compiler processes, {rust['cpu']:.0f}% CPU)",
            f"each build starts {ncpu} jobs by default, so together they oversubscribe the CPU",
            f"cap them: CARGO_BUILD_JOBS={jobs} for the sessions that build, or `[build] jobs = {jobs}` in ~/.cargo/config.toml",
            "or let one build finish before starting the next")
    spot = groups.get("Spotlight indexing", {"cpu": 0})
    if spot["cpu"] > 50:
        add("warn", "CPU", f"Spotlight is indexing ({spot['cpu']:.0f}% CPU)",
            "usually a build wrote many files into an indexed folder; it settles by itself",
            "check that ~/projects is excluded: System Settings › Spotlight › Search Privacy")
    update = sum(p["cpu"] for p in snap["procs"] if p["name"].startswith(("com.apple.StreamingUnzipService", "com.apple.MobileAsset", "softwareupdated", "nsurlsessiond")))
    if update > 50:
        add("warn" if cpu_level != "ok" else "ok", "CPU", f"macOS is downloading or unpacking an update in the background ({update:.0f}% CPU)",
            "it finishes by itself; nothing to fix")
    kernel = next((p for p in snap["procs"] if p["name"] == "kernel_task"), None)
    if kernel and kernel["cpu"] > 100:
        add("warn", "Heat", f"kernel_task at {kernel['cpu']:.0f}% CPU: macOS is holding the CPU back to cool down",
            "the cause is whatever else is heating the machine; reduce that load")
    for proc in snap["procs"]:
        if proc["cpu"] > 80 and proc["age"] > 1800 and proc["family"] not in ("Rust builds",) and proc["name"] != "kernel_task":
            add("warn", "CPU", f"{proc['name']} (pid {proc['pid']}, {proc['family']}) has been at {proc['cpu']:.0f}% CPU; it started {proc['age'] // 60} min ago",
                "possibly stuck: look at what it is doing before stopping it (`sample <pid> 3` or `ps -p <pid> -o args=`)")
    orphans = [p for p in snap["procs"] if p["ppid"] == 1 and p["name"] in ("cargo", "rustc", "node") and p["cpu"] > 20 and p["age"] > 600]
    for proc in orphans:
        add("warn", "CPU", f"{proc['name']} (pid {proc['pid']}) runs without a parent at {proc['cpu']:.0f}% CPU",
            "its terminal or session is gone; it is probably left over. Confirm, then `kill <pid>`")

    # --- Memory and swap
    pressure = {1: "normal", 2: "warning", 4: "critical"}.get(snap["pressure"], str(snap["pressure"]))
    swap_gb = snap["swap_used"] / GB
    swapping = snap["swapouts"] > 16 * 1024 ** 2 or snap["swapins"] > 64 * 1024 ** 2
    mem_level = "fail" if snap["pressure"] == 4 else "warn" if snap["pressure"] == 2 or swapping or swap_gb > 4 else "ok"
    mem_text = f"pressure {pressure}, swap {swap_gb:.1f} GB used, compressed {human(snap['compressed'])} of {human(snap['ram'])} RAM"
    if mem_level == "ok":
        add("ok", "Memory", mem_text)
    else:
        fixes = [f"biggest users: {top_families('mem', 4)}"]
        if swapping:
            fixes.append(f"swapping right now ({human(snap['swapouts'] / SAMPLE_SECONDS)}/s out, {human(snap['swapins'] / SAMPLE_SECONDS)}/s in): this is what makes everything stall")
        elif swap_gb > 4:
            fixes.append("swap is in use but idle now: an earlier peak. It only costs disk space; a restart clears it")
        fixes.append("free memory by closing what you don't need from the list above; quitting an app gives it back at once")
        add(mem_level, "Memory", mem_text, *fixes)
    claude = groups.get("Claude Code sessions")
    if claude and (claude["mem"] > 0.3 * snap["ram"] or claude["count"] >= 12):
        add("warn" if mem_level != "ok" else "ok", "Memory",
            f"{claude['count']} Claude Code processes use {human(claude['mem'])}",
            "close idle Claude sessions; the largest ones are listed under Processes")

    # --- Disk
    free_gb = snap["disk_free"] / GB
    free_pct = 100 * snap["disk_free"] / snap["disk_total"] if snap["disk_total"] else 100
    disk_level = "fail" if free_gb < 15 or free_pct < 5 else "warn" if free_gb < 40 or free_pct < 12 else "ok"
    disk_text = f"{free_gb:.0f} GB free ({free_pct:.0f}%)"
    if disk_level == "ok":
        add("ok", "Disk", disk_text)
    else:
        add(disk_level, "Disk", disk_text,
            "a full disk slows builds and leaves no room for swap",
            "run `mac load --deep` to see what fills it (usually cargo target/ folders, node_modules, the Nix store, caches)")

    # --- Heat and power
    if snap["speed_limit"] < 100:
        add("warn", "Heat", f"CPU is throttled to {snap['speed_limit']}% because of heat",
            "reduce parallel builds; keep the vents clear; a hard surface helps")
    elif not any(f[1] == "Heat" for f in findings):
        add("ok", "Heat", "no thermal throttling")
    if snap["low_power"]:
        add("warn", "Power", "Low Power Mode is on: macOS caps CPU speed",
            "turn it off for heavy work: System Settings › Battery › Low Power Mode (or `sudo pmset -a lowpowermode 0`)")
    elif snap["on_battery"] and cpu_level != "ok":
        add("warn", "Power", "running on battery under heavy load", "plug in: sustained builds drain it fast")
    return findings, groups


DEEP_CLEANUP = {
    "target": "cargo clean (in that project); rebuilds from scratch next time",
    "node_modules": "delete it; `npm install` restores it",
    ".venv": "delete it; `uv sync` restores it",
    ".devbox": "leave it unless the project is unused; `devbox install` restores it",
}
DEEP_FIXED = [
    ("~/.cargo", "registry and installed tools; `cargo cache` is not installed, so remove ~/.cargo/registry/cache by hand"),
    ("~/.rustup", "toolchains: `rustup toolchain list`, then uninstall the ones you don't use"),
    ("~/Library/Caches", "app caches; `brew cleanup -s` empties Homebrew's part; Mozilla.sccache is the Rust compile cache (10 GB cap)"),
    ("~/.claude", "Claude Code session history and caches"),
    ("~/Library/Application Support/Google/Chrome", "Chrome profiles"),
    ("~/.local/share/uv", "uv Pythons and tools; `uv cache clean` for the cache"),
    ("~/.cache", "tool caches (uv, pip, Playwright browsers)"),
    ("~/.npm", "`npm cache clean --force`"),
    ("~/Library/Developer", "Xcode / simulator data"),
    ("~/.Trash", "empty the Trash"),
    ("~/Downloads", "your files: check by hand"),
]


def du(path):
    out = run(["du", "-skx", path], timeout=120)
    return int(out.split()[0]) * 1024 if out.split() else 0


def deep():
    """Measure what fills the disk. Slow on purpose: it walks the build folders."""
    rows = []
    found = run(["find", f"{HOME}/projects", "-maxdepth", "5", "-type", "d",
                 "(", "-name", "target", "-o", "-name", "node_modules", "-o", "-name", ".venv", "-o", "-name", ".devbox", ")",
                 "-prune"], timeout=120).splitlines()
    for path in found:
        kind = os.path.basename(path)
        if kind == "target" and not os.path.exists(os.path.join(path, "CACHEDIR.TAG")):
            continue  # not a cargo build folder
        rows.append((du(path), path.replace(HOME, "~"), DEEP_CLEANUP[kind]))
    for path, hint in DEEP_FIXED:
        full = os.path.expanduser(path)
        if os.path.isdir(full):
            rows.append((du(full), path, hint))
    nix = run(["df", "-k", "/nix"]).splitlines()
    if len(nix) > 1 and nix[-1].split()[-1] == "/nix":
        rows.append((int(nix[-1].split()[2]) * 1024, "/nix", "`nix store gc` (or `devbox run -- nix store gc`) removes unused packages"))
    swapfiles = sum(os.path.getsize(f) for f in glob.glob("/System/Volumes/VM/swapfile*"))
    if swapfiles:
        rows.append((swapfiles, "/System/Volumes/VM (swap files)", "a restart clears them"))
    print("\nWhat fills the disk (largest first)")
    for size, path, hint in sorted(rows, reverse=True)[:20]:
        if size >= 200 * 1024 ** 2:
            print(f"  {human(size):>7}  {path}\n           → {hint}")


COLORS = {"ok": "\033[32m", "warn": "\033[33m", "fail": "\033[31m"}
LABELS = {"ok": "ok  ", "warn": "warn", "fail": "HIGH"}


def main(argv):
    snap = sample()
    findings, groups = analyse(snap)
    if "--brief" in argv:
        for level, area, what, fixes in findings:
            if level != "ok" or area in ("CPU", "Memory", "Disk"):
                print("\t".join([level, area, what, fixes[0] if fixes else ""]))
        return 0
    color = sys.stdout.isatty()
    order = {"fail": 0, "warn": 1, "ok": 2}
    problems = [f for f in findings if f[0] != "ok"]
    print(f"{snap['ncpu']} cores, {human(snap['ram'])} RAM, load {' '.join(f'{x:.1f}' for x in snap['load'])}"
          f"  ({time.strftime('%H:%M:%S')}, CPU measured over {SAMPLE_SECONDS} s)\n")
    print("Findings" if problems else "Findings: nothing is under strain right now")
    for level, area, what, fixes in sorted(findings, key=lambda f: order[f[0]]):
        tag = f"{COLORS[level]}{LABELS[level]}\033[0m" if color else LABELS[level]
        print(f"  {tag}  {area}: {what}")
        for fix in fixes:
            print(f"          → {fix}")
    print("\nProcesses by group                    CPU      memory   count")
    ranked = sorted(groups.items(), key=lambda kv: -(kv[1]["cpu"] + kv[1]["mem"] / snap["ram"] * 100 * snap["ncpu"]))
    for name, group in ranked[:12]:
        print(f"  {name[:34]:<34} {group['cpu']:>5.0f}%  {human(group['mem']):>9}   {group['count']:>4}")
    heavy = sorted(snap["procs"], key=lambda p: -(p["cpu"] + p["mem"] / snap["ram"] * 100 * snap["ncpu"]))[:8]
    print("\nHeaviest single processes             CPU      memory   pid     running")
    for proc in heavy:
        age = f"{proc['age'] // 3600}h{proc['age'] % 3600 // 60:02d}m"
        print(f"  {(proc['name'] + ' (' + proc['family'] + ')' if proc['family'] != proc['name'] else proc['name'])[:34]:<34}"
              f" {proc['cpu']:>5.0f}%  {human(proc['mem']):>9}   {proc['pid']:<7} {age}")
    if "--deep" in argv:
        deep()
    elif any(f[1] == "Disk" and f[0] != "ok" for f in findings):
        print("\nDisk is low: `mac load --deep` shows what fills it.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
