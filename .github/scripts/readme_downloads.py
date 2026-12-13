#!/usr/bin/env python3
"""Points the README's downloads table at a new release.

The table sits between <!-- downloads:start --> and <!-- downloads:end --> and has one row per
platform; the release workflows call this after publishing:

    readme_downloads.py README.md mac 1.2.3
    readme_downloads.py README.md agent 1.2.3
"""
import re
import sys

REPO = "https://github.com/owenprosser/SteamBar"


def row(kind, version):
    if kind == "mac":
        base = f"{REPO}/releases/download/mac-v{version}"
        return (f"| **Mac** (macOS 14 or later) | [SteamBar-{version}.zip]({base}/SteamBar-{version}.zip) "
                f"| [{version}]({REPO}/releases/tag/mac-v{version}) |")
    base = f"{REPO}/releases/download/agent-v{version}"
    return (f"| **Windows agent** (Windows 10/11, 64-bit) | [SteamBarAgentSetup-{version}.exe]({base}/SteamBarAgentSetup-{version}.exe) "
            f"· [portable zip]({base}/SteamBarAgent-{version}-portable.zip) "
            f"| [{version}]({REPO}/releases/tag/agent-v{version}) |")


def main(path, kind, version):
    if kind not in ("mac", "agent") or not re.fullmatch(r"\d+\.\d+\.\d+", version):
        sys.exit("usage: readme_downloads.py README.md mac|agent X.Y.Z")
    text = open(path, encoding="utf-8").read()
    start, end = "<!-- downloads:start -->", "<!-- downloads:end -->"
    if start not in text or end not in text:
        sys.exit(f"{path} has no downloads table")
    prefix = "| **Mac**" if kind == "mac" else "| **Windows agent**"
    head, rest = text.split(start, 1)
    table, tail = rest.split(end, 1)
    lines = [row(kind, version) if line.startswith(prefix) else line for line in table.split("\n")]
    if not any(line.startswith(prefix) for line in table.split("\n")):
        sys.exit(f"downloads table has no {prefix} row")
    with open(path, "w", encoding="utf-8") as f:
        f.write(head + start + "\n".join(lines) + end + tail)


if __name__ == "__main__":
    main(*sys.argv[1:])
