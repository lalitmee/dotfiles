#!/usr/bin/env python3
"""Edit or merge Ansible Vault bookmarks after a single local password prompt."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
from urllib.parse import unquote_to_bytes, urlsplit


def password_fd():
    """Return an anonymous RAM-backed descriptor; never log pinentry output."""
    result = subprocess.run(
        ["pinentry-gtk"],
        input=b"SETTITLE Private%20bookmarks\nSETDESC Unlock%20your%20Ansible%20Vault%20to%20edit%20bookmarks.\nSETPROMPT Vault%20passphrase:\nGETPIN\nBYE\n",
        capture_output=True,
        timeout=300,
    )
    data = [line[2:] for line in result.stdout.splitlines() if line.startswith(b"D ")]
    if (
        result.returncode
        or len(data) != 1
        or not data[0]
        or any(line.startswith(b"ERR ") for line in result.stdout.splitlines())
    ):
        raise ValueError("Password prompt cancelled or unavailable")
    password = unquote_to_bytes(data[0])
    if b"\n" in password or b"\r" in password or b"\x00" in password:
        raise ValueError("Unsupported passphrase characters")
    fd = os.memfd_create("bookmark-vault", os.MFD_CLOEXEC)
    os.fchmod(fd, 0o600)
    os.write(fd, password + b"\n")
    return fd


def validate(data):
    if (
        not isinstance(data, dict)
        or data.get("version") != 1
        or not isinstance(data.get("bookmarks"), list)
    ):
        raise ValueError("Expected a version-1 bookmark document")
    for entry in data["bookmarks"]:
        if (
            not isinstance(entry, dict)
            or not isinstance(entry.get("title"), str)
            or not entry["title"].strip()
        ):
            raise ValueError("Bookmark title is required")
        url = entry.get("url")
        if (
            not isinstance(url, str)
            or any(ord(c) < 32 for c in url)
            or urlsplit(url).scheme not in ("http", "https")
            or not urlsplit(url).hostname
        ):
            raise ValueError("Invalid bookmark URL")
        if "container" in entry and (
            not isinstance(entry["container"], str)
            or not entry["container"].strip()
            or len(entry["container"]) > 128
            or any(ord(c) < 32 for c in entry["container"])
            or entry.get("browser") != "brave"
        ):
            raise ValueError("A named container requires the Brave browser")
    return data


def key(entry):
    return (entry["url"], entry.get("container", ""))


def merge(doc, incoming):
    if not isinstance(incoming, list):
        raise ValueError("Merge input must be a JSON array")
    validate({"version": 1, "bookmarks": incoming})
    existing = doc["bookmarks"]
    for entry in incoming:
        matches = [old for old in existing if key(old) == key(entry)]
        if matches:
            if len(matches) != 1 or matches[0] != entry:
                raise ValueError(
                    "Bookmark identity already exists with different metadata"
                )
        else:
            existing.append(entry)
    return doc


def atomic_write(path, data, expected, mode=0o600):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        raise ValueError("Refusing to replace a symbolic link")
    fd, filename = tempfile.mkstemp(prefix=".vault-write-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as target:
            os.fchmod(target.fileno(), mode)
            target.write(data)
            target.flush()
            os.fsync(target.fileno())
        if (path.read_bytes() if path.exists() else None) != expected:
            raise ValueError("Concurrent change detected; retry")
        os.replace(filename, path)
    finally:
        if os.path.exists(filename):
            os.unlink(filename)


def main():
    command, vault_path, runtime_path = sys.argv[1:]
    vault, runtime = Path(vault_path), Path(runtime_path)
    if vault.is_symlink() or runtime.is_symlink():
        raise ValueError("Refusing symbolic-link vault or runtime file")
    original = vault.read_bytes()
    if not original.startswith(b"$ANSIBLE_VAULT;"):
        raise ValueError("Vault is not encrypted")
    runtime_before = runtime.read_bytes() if runtime.exists() else None
    incoming = json.load(sys.stdin) if command == "merge" else None
    fd = None
    password_file = os.environ.get("ANSIBLE_VAULT_PASSWORD_FILE")
    try:
        if not password_file:
            fd = password_fd()
            password_file = f"/proc/self/fd/{fd}"

        vault_env = dict(os.environ)
        vault_env.pop("ANSIBLE_VAULT_PASSWORD_FILE", None)
        vault_env.pop("ANSIBLE_VAULT_IDENTITY_LIST", None)

        def ansible(operation, args, data=None):
            if fd is not None:
                os.lseek(fd, 0, os.SEEK_SET)
            result = subprocess.run(
                [
                    "ansible-vault",
                    operation,
                    "--vault-password-file",
                    password_file,
                    *args,
                ],
                input=data,
                capture_output=True,
                env=vault_env,
                pass_fds=() if fd is None else (fd,),
            )
            if result.returncode:
                raise ValueError("Ansible Vault operation failed (check passphrase)")
            return result.stdout

        decrypted = ansible("view", [str(vault)])
        doc = validate(json.loads(decrypted))
        # Keep any editor temporary files outside the repository, in a private directory.
        if command == "edit":
            with tempfile.TemporaryDirectory(prefix="bookmark-edit-", dir="/tmp") as td:
                path = Path(td) / "bookmarks.json"
                path.write_bytes(decrypted)
                path.chmod(0o600)
                editor = shlex.split(
                    os.environ.get("VISUAL")
                    or os.environ.get("EDITOR")
                    or "nvim -n -i NONE"
                )
                if Path(editor[0]).name in ("vim", "nvim"):
                    editor.extend(["-n", "-i", "NONE"])
                subprocess.run(
                    [*editor, str(path)],
                    check=True,
                    cwd=td,
                    env=os.environ | {"TMPDIR": td},
                )
                new_doc = validate(json.loads(path.read_bytes()))
        else:
            new_doc = merge(doc, incoming)
        unchanged = new_doc == json.loads(decrypted)
        plaintext = (json.dumps(new_doc, indent=2, ensure_ascii=False) + "\n").encode()
        if unchanged:
            plaintext = decrypted
        if not unchanged:
            # Encrypt to stdout in memory: no plaintext file ever enters dotfiles.
            ciphertext = ansible("encrypt", ["--output", "-", "-"], plaintext)
            if not ciphertext.startswith(b"$ANSIBLE_VAULT;"):
                raise ValueError("Encryption did not return a vault document")
            if (runtime.read_bytes() if runtime.exists() else None) != runtime_before:
                raise ValueError("Runtime changed concurrently; retry")
            atomic_write(vault, ciphertext, original)
        if runtime_before != plaintext:
            atomic_write(runtime, plaintext, runtime_before)
        elif runtime.exists():
            runtime.chmod(0o600)
        print("Encrypted bookmark vault and private runtime are synchronized.")
    finally:
        if fd is not None:
            os.close(fd)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError):
        # Do not dump JSON, subprocess stderr, or tracebacks containing secrets.
        print(
            "Secure bookmark operation failed; no passphrase or bookmark data was logged.",
            file=sys.stderr,
        )
        sys.exit(1)
