#!/usr/bin/env python3
"""Check the mockups and transcripts in a design document against their stated sizes.

Usage: check-mockups.py DESIGN.md [--default-width N]

For every fenced code block, find the size it claims: a WxH or "N columns" / "N cols" in the
block's info string, its first line, the three lines of prose above it, or the nearest heading
above it. Then measure the block
in terminal cells (East Asian Wide/Fullwidth = 2, combining marks = 0, ambiguous = 1) and report
blocks that are wider or taller than stated. Blocks with no stated size are checked against
--default-width (default 80) and reported as WARN only.

Exit status: 0 if no block exceeds its stated size, 1 otherwise.
"""
import re
import sys
import unicodedata

SIZE = re.compile(r"(\d{2,3})\s*[x×]\s*(\d{1,3})")
COLS = re.compile(r"(\d{2,3})\s*(?:columns|cols|col)\b", re.I)
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def cells(line):
    width = 0
    for ch in ANSI.sub("", line):
        if unicodedata.combining(ch) or unicodedata.category(ch) in ("Mn", "Me", "Cf"):
            continue
        width += 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1
    return width


def stated(texts):
    for text in texts:
        m = SIZE.search(text)
        if m:
            return int(m.group(1)), int(m.group(2))
        m = COLS.search(text)
        if m:
            return int(m.group(1)), None
    return None


def blocks(lines):
    i = 0
    while i < len(lines):
        m = re.match(r"^(\s*)(```+|~~~+)(.*)$", lines[i])
        if not m:
            i += 1
            continue
        fence, info, start = m.group(2), m.group(3), i
        body = []
        i += 1
        while i < len(lines) and not lines[i].lstrip().startswith(fence):
            body.append(lines[i][len(m.group(1)):] if lines[i].startswith(m.group(1)) else lines[i])
            i += 1
        yield start + 1, info, body
        i += 1


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    path, default = argv[0], 80
    if "--default-width" in argv:
        default = int(argv[argv.index("--default-width") + 1])
    lines = open(path, encoding="utf-8").read().splitlines()
    fails = warns = 0
    for lineno, info, body in blocks(lines):
        if not body:
            continue
        prose = [l for l in lines[max(0, lineno - 4):lineno - 1] if l.strip()][::-1]
        heading = next((l for l in reversed(lines[:lineno - 1]) if l.startswith("#")), "")
        size = stated([info, body[0]] + prose + [heading])
        width = max(cells(l) for l in body)
        height = len(body)
        widest = max(range(height), key=lambda k: cells(body[k]))
        if size:
            w, h = size
            bad = width > w or (h is not None and height > h)
            label = f"{w}x{h}" if h else f"{w} cols"
            status = "FAIL" if bad else "ok"
            fails += bad
            if bad or "-v" in argv:
                print(f"{status} line {lineno}: stated {label}, measured {width}x{height}"
                      + (f" (widest: line {lineno + 1 + widest})" if width > w else ""))
        elif width > default:
            warns += 1
            print(f"WARN line {lineno}: no stated size, {width} cells wide > {default} "
                  f"(widest: line {lineno + 1 + widest})")
    print(f"SUMMARY fail={fails} warn={warns}")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
