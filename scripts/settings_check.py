#!/usr/bin/env python3
"""Compare every `defaults write` in macos.sh with what macOS reports now.

Prints one line per setting that differs ("domain key: want X, have Y") and exits 1
if any do. macos.sh stays the only list of settings; nothing is duplicated here.
"""
import os
import shlex
import subprocess
import sys

MACOS_SH = os.path.expanduser("~/machine/macos.sh")


def want_value(kind, raw):
    raw = os.path.expandvars(raw)
    if kind == "-bool":
        return "1" if raw.lower() in ("true", "yes", "1") else "0"
    if kind == "-int":
        return str(int(raw))
    if kind == "-float":
        return float(raw)
    return raw


def have_value(domain, key, kind):
    r = subprocess.run(["defaults", "read", domain, key], capture_output=True, text=True)
    if r.returncode != 0:
        return None
    v = r.stdout.strip()
    if kind == "-float":
        try:
            return float(v)
        except ValueError:
            return v
    return v


def settings():
    for line in open(MACOS_SH):
        line = line.strip()
        if not line.startswith("defaults write "):
            continue
        tok = shlex.split(line, comments=True)
        # defaults write <domain> <key> -<type> <value> [redirections]
        if len(tok) < 6 or not tok[4].startswith("-"):
            continue
        domain = "NSGlobalDomain" if tok[2] == "-g" else tok[2]
        yield domain, tok[3], tok[4], tok[5]


def main():
    drift = 0
    for domain, key, kind, raw in settings():
        want = want_value(kind, raw)
        have = have_value(domain, key, kind)
        if have != want:
            drift += 1
            print(f"{domain} {key}: want {want}, have {'(unset)' if have is None else have}")
    sys.exit(1 if drift else 0)


if __name__ == "__main__":
    main()
