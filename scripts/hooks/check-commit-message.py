#!/usr/bin/env python3
"""Validate Conventional Commit headers and the automated backup header."""

import re
import sys
from pathlib import Path

CONVENTIONAL_HEADER = re.compile(
    r"^(?:build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)"
    r"(?:\([a-z0-9][a-z0-9._/-]*\))?!?: .+"
)
BACKUP_HEADER = re.compile(
    r"^auto: [a-z0-9][a-z0-9_-]* backup on "
    r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$"
)


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: check-commit-message.py <message-file>", file=sys.stderr)
        return 2

    message_path = Path(sys.argv[1])
    lines = message_path.read_text(encoding="utf-8").splitlines()
    header = lines[0].strip() if lines else ""
    if CONVENTIONAL_HEADER.fullmatch(header) or BACKUP_HEADER.fullmatch(header):
        return 0

    print(
        "Commit blocked: use a Conventional Commit header "
        "(for example, 'fix(tmux): resolve key conflict'). "
        "Automated backups may use 'auto: <repo> backup on YYYY-MM-DD HH:MM:SS'.",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
