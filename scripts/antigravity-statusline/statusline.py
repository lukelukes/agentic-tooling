#!/usr/bin/env python3
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone

RESET = "\033[0m"
DIM = "\033[2m"
BOLD = "\033[1m"
CYAN = "\033[36m"
BLUE = "\033[34m"
MAGENTA = "\033[35m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
RED = "\033[31m"

ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")


def visible_len(s: str) -> int:
    return len(ANSI_RE.sub("", s))


def fmt_tokens(n: float | int) -> str:
    n = int(round(n))
    if n >= 1_000_000:
        return f"{n / 1_000_000:.1f}M".replace(".0M", "M")
    if n >= 1_000:
        return f"{n / 1_000:.1f}k".replace(".0k", "k")
    return str(n)


def fmt_duration(sec: float | int | None) -> str | None:
    if sec is None:
        return None
    sec = max(0, int(sec))
    if sec < 60:
        return "<1m"
    days, rem = divmod(sec, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60
    if days > 0:
        return f"{days}d {hours}h"
    if hours > 0:
        return f"{hours}h {mins}m"
    return f"{mins}m"


def seconds_until(bucket: dict) -> int | None:
    sec = bucket.get("reset_in_seconds")
    if isinstance(sec, (int, float)):
        return int(sec)
    ts = bucket.get("reset_time")
    if isinstance(ts, str) and ts:
        try:
            dt = datetime.fromisoformat(ts.replace("Z", "+00:00"))
            return max(0, int((dt - datetime.now(timezone.utc)).total_seconds()))
        except ValueError:
            return None
    return None


def get_git_info(cwd: str, vcs: dict) -> str:
    branch = vcs.get("branch") or ""
    dirty = bool(vcs.get("dirty"))
    flags = []
    ahead = behind = 0

    if cwd and os.path.isdir(cwd):
        try:
            out = subprocess.check_output(
                ["git", "--no-optional-locks", "-C", cwd, "status", "--porcelain=v1", "-b"],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=0.5,
            )
            lines = out.splitlines()
            if lines and lines[0].startswith("## "):
                header = lines[0][3:]
                if not branch:
                    b = header.split("...")[0].strip()
                    if b.startswith("No commits yet on "):
                        b = b[len("No commits yet on "):]
                    elif b == "HEAD (no branch)":
                        b = "HEAD"
                    branch = b
                m_ahead = re.search(r"ahead (\d+)", header)
                m_behind = re.search(r"behind (\d+)", header)
                if m_ahead:
                    ahead = int(m_ahead.group(1))
                if m_behind:
                    behind = int(m_behind.group(1))

            staged = unstaged = untracked = conflicts = False
            for line in lines[1:]:
                if len(line) < 2:
                    continue
                x, y = line[0], line[1]
                if x == "?" and y == "?":
                    untracked = True
                elif "U" in (x, y) or (x == "A" and y == "A") or (x == "D" and y == "D"):
                    conflicts = True
                else:
                    if x != " ":
                        staged = True
                    if y != " ":
                        unstaged = True
            if conflicts:
                flags.append("!")
            if staged:
                flags.append("+")
            if unstaged:
                flags.append("*")
            if untracked:
                flags.append("?")
        except Exception:
            if dirty:
                flags.append("*")
    elif dirty:
        flags.append("*")

    if not branch:
        return ""

    parts = [f"{MAGENTA}{branch}{RESET}"]
    state = "".join(flags)
    if state:
        parts.append(f"{YELLOW}{state}{RESET}")
    if ahead:
        parts.append(f"{GREEN}↑{ahead}{RESET}")
    if behind:
        parts.append(f"{RED}↓{behind}{RESET}")
    return " ".join(parts)


def pick_quota_buckets(quota: dict, model_hint: str) -> tuple[dict | None, dict | None]:
    if not isinstance(quota, dict) or not quota:
        return None, None

    def get_valid(keys: list[str]) -> dict | None:
        for k in keys:
            v = quota.get(k)
            if isinstance(v, dict) and v.get("remaining_fraction") is not None:
                return v
        return None

    hint = model_hint.lower()
    if "argon" in hint:
        short_keys = ["gemini-5h"]
        weekly_keys = ["gemini-argon-wtu-weekly", "gemini-weekly"]
    elif "gemini" in hint:
        short_keys = ["gemini-5h"]
        weekly_keys = ["gemini-weekly"]
    else:
        # 3rd-party models (Claude, GPT, etc.)
        short_keys = ["3p-5h", "gemini-5h"]
        weekly_keys = ["3p-weekly", "gemini-weekly"]

    return get_valid(short_keys), get_valid(weekly_keys)


def quota_color(pct: int) -> str:
    if pct <= 15:
        return RED
    if pct <= 40:
        return YELLOW
    return GREEN


def ctx_color(pct: int) -> str:
    if pct >= 85:
        return RED
    if pct >= 65:
        return YELLOW
    return GREEN


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except Exception:
        return

    # 1. Model
    model = data.get("model")
    if isinstance(model, dict):
        model_name = model.get("display_name") or model.get("id") or "unknown"
        effort = model.get("effort")
        if effort and effort.lower() not in model_name.lower():
            model_name = f"{model_name} ({effort})"
        model_hint = f"{model.get('id', '')} {model_name}"
    elif isinstance(model, str) and model:
        model_name = model_hint = model
    else:
        model_name = model_hint = "unknown"

    # 2. Folder
    ws = data.get("workspace") if isinstance(data.get("workspace"), dict) else {}
    cwd = ws.get("current_dir") or data.get("cwd") or ""
    home = os.path.expanduser("~")
    if cwd == home:
        folder = "~"
    else:
        folder = os.path.basename(cwd.rstrip("/")) or cwd or "?"

    # 3. Context tokens/total (% filled)
    cw = data.get("context_window") if isinstance(data.get("context_window"), dict) else {}
    size = cw.get("context_window_size") or 0
    used_pct_raw = cw.get("used_percentage")
    used_tokens = cw.get("total_input_tokens")
    if (used_tokens is None or used_tokens == 0) and used_pct_raw and size > 0:
        used_tokens = (used_pct_raw * size) / 100.0
    elif used_tokens is None:
        used_tokens = 0
    if used_pct_raw is None:
        used_pct = int(round((used_tokens / size) * 100)) if size > 0 else 0
    else:
        used_pct = int(round(used_pct_raw))

    cc = ctx_color(used_pct)
    if size > 0:
        ctx_str = f"{cc}{fmt_tokens(used_tokens)}/{fmt_tokens(size)} ({used_pct}%){RESET}"
    else:
        ctx_str = f"{cc}{used_pct}%{RESET}"

    # 4. Branch + git state
    vcs = data.get("vcs") if isinstance(data.get("vcs"), dict) else {}
    git_str = get_git_info(cwd, vcs)

    sep = f" {DIM}|{RESET} "
    left_parts = [
        f"{BOLD}{CYAN}{model_name}{RESET}",
        f"{BLUE}{folder}{RESET}",
        ctx_str,
    ]
    if git_str:
        left_parts.append(git_str)
    left = sep.join(left_parts)

    # 5. Right side: 5h limit / weekly limit (5h reset in ...)
    short_q, weekly_q = pick_quota_buckets(data.get("quota") or {}, model_hint)
    right_parts = []
    if short_q is not None:
        p5 = int(round(short_q["remaining_fraction"] * 100))
        right_parts.append(f"5h: {quota_color(p5)}{p5}%{RESET}")
    if weekly_q is not None:
        pw = int(round(weekly_q["remaining_fraction"] * 100))
        right_parts.append(f"wk: {quota_color(pw)}{pw}%{RESET}")

    right = " / ".join(right_parts)
    if short_q is not None:
        reset_str = fmt_duration(seconds_until(short_q))
        if reset_str:
            right = f"{right} {DIM}(5h reset in {reset_str}){RESET}"

    width = data.get("terminal_width") or int(os.environ.get("COLUMNS", 0) or 0) or 100
    l_len = visible_len(left)
    r_len = visible_len(right)

    if not right:
        print(left)
    elif l_len + r_len + 2 <= width:
        print(f"{left}{' ' * (width - l_len - r_len)}{right}")
    else:
        print(f"{left}{sep}{right}")


if __name__ == "__main__":
    main()
