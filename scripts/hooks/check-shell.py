"""Route shell checks by interpreter, including Zsh scripts named *.sh."""

import re
import subprocess
import sys
from pathlib import Path


def shell(path):
    with path.open("rb") as script:
        first_line = script.readline()
    if first_line.startswith(b"#!"):
        match = re.search(
            rb"(?:^|[/\s])(bash|dash|sh|zsh|ksh|fish|csh|tcsh|ash)(?=\s|$)", first_line
        )
        if match:
            return match[1].decode("ascii")
    if path.suffix == ".zsh" or path.name in {
        ".zshrc",
        ".zprofile",
        ".zshenv",
        ".zlogin",
        ".zlogout",
    }:
        return "zsh"
    return "sh"


def main(tool, filenames):
    interpreters = {filename: shell(Path(filename)) for filename in filenames}
    if tool == "zsh":
        failures = 0
        for filename, interpreter in interpreters.items():
            if interpreter == "zsh":
                failures |= subprocess.run(
                    ["zsh", "-fn", "--", filename], check=False
                ).returncode
        return bool(failures)
    supported = {"bash", "dash", "sh", "ksh", "ash"}
    selected = [
        filename
        for filename, interpreter in interpreters.items()
        if interpreter in supported
    ]
    if not selected:
        return 0
    write = tool == "shfmt-write"
    if write:
        tool = "shfmt"
    options = {
        "shellcheck": ["--norc", "--severity=warning", "--external-sources"],
        "shfmt": [
            "--write" if write else "--diff",
            "--indent",
            "4",
            "--case-indent",
            "--binary-next-line",
            "--space-redirects",
        ],
    }
    return subprocess.run(
        [tool, *options[tool], "--", *selected], check=False
    ).returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
