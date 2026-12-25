#!/usr/bin/env python3
"""Validate Conventional Commit messages and the automated backup header."""

import re
import sys
from pathlib import Path

ALLOWED_TYPES = (
    "build",
    "chore",
    "ci",
    "docs",
    "feat",
    "fix",
    "perf",
    "refactor",
    "revert",
    "style",
    "test",
)
MAX_HEADER_LENGTH = 52
MAX_BODY_LINE_LENGTH = 72

CONVENTIONAL_HEADER = re.compile(
    rf"^(?:{'|'.join(ALLOWED_TYPES)})(?:\([a-z0-9][a-z0-9._/-]*\))?!?: (.+)$"
)
SKIP_HEADER = re.compile(r"^(?:Merge |Revert \"|fixup! |squash! |amend! )")
BACKUP_HEADER = re.compile(
    r"^auto: [a-z0-9][a-z0-9_-]* backup on "
    r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$"
)
CO_AUTHOR_TRAILER = re.compile(r"^co-authored-by\s*:", re.IGNORECASE)
AGENT_ATTRIBUTION = re.compile(
    r"^(?:created-by|made-with)\s*:.*\b(?:cursor|copilot|codex|claude|chatgpt|gemini|antigravity)\b",
    re.IGNORECASE,
)
URL_RE = re.compile(r"https?://\S+")


def clean_message(raw: str) -> str:
    """Strip git scissor diff section and comment lines."""
    without_scissor = re.split(r"^# -+ >8 -+$", raw, maxsplit=1, flags=re.MULTILINE)[0]
    lines = [
        line
        for line in without_scissor.replace("\r\n", "\n").splitlines()
        if not line.startswith("#")
    ]
    return "\n".join(lines).strip()


def validate_message(raw: str) -> list[str]:
    """Return validation errors for a commit message (empty list means valid)."""
    cleaned = clean_message(raw)
    if not cleaned:
        return ["Commit message cannot be empty."]

    lines = cleaned.split("\n")
    header = lines[0]

    if SKIP_HEADER.match(header) or BACKUP_HEADER.fullmatch(header):
        return []

    errors: list[str] = []

    if len(header) > MAX_HEADER_LENGTH:
        errors.append(
            f"Header exceeds {MAX_HEADER_LENGTH} characters ({len(header)} chars)."
        )

    match = CONVENTIONAL_HEADER.fullmatch(header)
    if not match:
        errors.append(
            "Header must match '<type>[optional (scope)][!]: <subject>' "
            f"with type in: {', '.join(ALLOWED_TYPES)}."
        )
    else:
        subject = match.group(1)
        if not subject.strip():
            errors.append("Subject cannot be empty.")
        if subject.endswith("."):
            errors.append("Subject must not end with a trailing period ('.').")
        if re.match(r"^[A-Z][a-z]", subject):
            errors.append(
                "Subject must use lowercase imperative style (do not capitalize the first word)."
            )

    if len(lines) > 1 and lines[1] != "":
        errors.append(
            "A blank line is required between the header and the commit body."
        )

    for idx, line in enumerate(lines[2:], start=3):
        if len(line) > MAX_BODY_LINE_LENGTH and not URL_RE.search(line):
            errors.append(
                f"Body line {idx} exceeds {MAX_BODY_LINE_LENGTH} characters ({len(line)} chars)."
            )

    for line in lines:
        stripped = line.strip()
        if CO_AUTHOR_TRAILER.match(stripped) or AGENT_ATTRIBUTION.match(stripped):
            errors.append(
                "Commit message must not include Co-authored-by or AI attribution trailers."
            )
            break

    return errors


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: check-commit-message.py <message-file>", file=sys.stderr)
        return 2

    message_path = Path(sys.argv[1])
    errors = validate_message(message_path.read_text(encoding="utf-8"))
    if not errors:
        return 0

    print("Commit blocked: invalid Conventional Commit message:", file=sys.stderr)
    for err in errors:
        print(f"  - {err}", file=sys.stderr)
    print(
        "Example: fix(tmux): resolve key conflict\n"
        "Automated backups may use: auto: <repo> backup on YYYY-MM-DD HH:MM:SS",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
