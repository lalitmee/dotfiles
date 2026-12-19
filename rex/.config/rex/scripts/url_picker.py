#!/usr/bin/env python3
"""Pick a printed HTTP(S) URL from the source Rex pane without saving its output."""

import base64
import os
import re
import subprocess
import sys
import unicodedata
from urllib.parse import urlsplit


# shortcut: printed HTTP(S) URLs only; add OSC 8 parsing if hidden targets are needed.
def extract_urls(text):
    urls = []
    seen = set()
    for match in reversed(
        list(re.finditer(r"https?://[^\s<>\x00-\x1f\x7f\"'`]+", text, re.I))
    ):
        url = match.group().rstrip(".,;:!?")
        while url and url[-1] in ")]}":
            opening = {")": "(", "]": "[", "}": "{"}[url[-1]]
            if url.count(url[-1]) <= url.count(opening):
                break
            url = url[:-1].rstrip(".,;:!?")
        try:
            parsed = urlsplit(url)
            if (
                not parsed.hostname
                or parsed.username is not None
                or parsed.password is not None
            ):
                continue
            parsed.port
        except ValueError:
            continue
        if any(unicodedata.category(c).startswith("C") for c in url):
            continue
        if url not in seen:
            seen.add(url)
            urls.append(url)
    return urls


def main():
    block = os.environ.get("REX_TARGET_BLOCK")
    if not block:
        raise RuntimeError("No source Rex pane was provided.")
    captured = subprocess.run(
        ["rex", "capture", "-b", block, "--trim", "--unwrap"],
        capture_output=True,
        text=True,
        check=True,
        timeout=30,
    )
    urls = extract_urls(captured.stdout)
    if not urls:
        input("No printed HTTP(S) URLs found in this pane. Press Enter to close.")
        return 0
    # User fzf defaults may change the output protocol or launch preview commands.
    env = dict(os.environ, FZF_DEFAULT_OPTS="", FZF_DEFAULT_OPTS_FILE="")
    picked = subprocess.run(
        [
            "fzf",
            "--no-multi",
            "--expect=enter,ctrl-y",
            "--layout=reverse",
            "--border",
            "--prompt=URL> ",
            "--header=Enter: open | Ctrl-Y: copy | Esc: cancel",
            "--color=bg:#0b1926,fg:#ffffff,hl:#ffc600,bg+:#193549,fg+:#ffffff,hl+:#ffc600",
        ],
        input="\n".join(urls) + "\n",
        stdout=subprocess.PIPE,
        text=True,
        env=env,
        check=False,
    )
    if picked.returncode in (1, 130):
        return 0
    if picked.returncode:
        raise RuntimeError("The URL picker failed.")
    result = picked.stdout.splitlines()
    if (
        len(result) != 2
        or result[0] not in ("enter", "ctrl-y")
        or result[1] not in urls
    ):
        raise RuntimeError("The URL picker returned an unexpected selection.")
    key, url = result
    if key == "ctrl-y":
        # OSC 52 reaches the client clipboard, including when the server is remote.
        encoded = base64.b64encode(url.encode()).decode("ascii")
        sys.stdout.write(f"\033]52;c;{encoded}\007")
        sys.stdout.flush()
        # Rune drops clipboard events after this pane loses focus or closes.
        input("Copied URL. Press Enter to close.")
    else:
        subprocess.run(["rex", "open", url], check=True, timeout=30)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, subprocess.SubprocessError, RuntimeError) as error:
        # Do not echo command arguments: selected URLs can contain private data.
        print(
            f"URL picker: {type(error).__name__}; capture, selection, or open failed.",
            file=sys.stderr,
        )
        if sys.stdin.isatty():
            input("Press Enter to close.")
        sys.exit(1)
    except (KeyboardInterrupt, EOFError):
        sys.exit(0)
