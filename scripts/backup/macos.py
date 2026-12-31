#!/usr/bin/env python3
"""Commit and push a configured Mac backup without rebasing or forcing pushes."""

import argparse
import fcntl
import json
import logging
from logging.handlers import RotatingFileHandler
import os
from pathlib import Path
import subprocess
import tempfile

LOG = logging.getLogger("project-backup")


class BackupBlocked(Exception):
    pass


def run(repo, *args, timeout=90, env=None):
    result = subprocess.run(
        args,
        cwd=repo,
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        timeout=timeout,
    )
    if result.returncode:
        raise BackupBlocked(
            f"{args[0]} {args[1]} exited {result.returncode}: {result.stdout.strip()[-6000:]}"
        )
    return result.stdout.strip()


def git(repo, *args, **kwargs):
    return run(repo, "/usr/bin/git", *args, **kwargs)


def is_busy(repo):
    return any(
        (repo / git(repo, "rev-parse", "--git-path", name)).exists()
        for name in (
            "index.lock",
            "rebase-apply",
            "rebase-merge",
            "MERGE_HEAD",
            "CHERRY_PICK_HEAD",
            "REVERT_HEAD",
            "sequencer",
            "BISECT_START",
        )
    )


def scan(repo, *args, env=None):
    run(
        repo,
        "gitleaks",
        "git",
        "--redact=100",
        "--no-banner",
        *args,
        env=env,
    )


def preview_staged_changes(repo):
    # Scan a temporary index before touching the user's real staging area.
    with tempfile.TemporaryDirectory(prefix="backup-index-") as temp:
        env = {**os.environ, "GIT_INDEX_FILE": str(Path(temp) / "index")}
        git(repo, "read-tree", "HEAD", env=env)
        git(repo, "add", "--all", env=env)
        scan(repo, "--staged", env=env)


def run_repository_checks(repo, scan_secrets):
    args = ("pre-commit", "run", "--hook-stage", "pre-commit")
    try:
        run(repo, *args, timeout=300)
    except BackupBlocked as error:
        # The dotfiles hooks can format staged files. Recheck their output once.
        if "files were modified by this hook" not in str(error) or is_busy(repo):
            raise
        if scan_secrets:
            preview_staged_changes(repo)
        git(repo, "add", "--update")
        if scan_secrets:
            scan(repo, "--staged")
        run(repo, *args, timeout=300)


def backup(repo, expected_remote, scan_secrets):
    if Path(git(repo, "rev-parse", "--show-toplevel")).resolve() != repo.resolve():
        raise BackupBlocked("Configured path is not the root of the repository")
    if is_busy(repo):
        LOG.info("Skipped: Git operation in progress")
        return
    if (
        git(repo, "remote", "get-url", "--all", "origin") != expected_remote
        or git(repo, "remote", "get-url", "--push", "--all", "origin")
        != expected_remote
    ):
        raise BackupBlocked("Origin fetch or push URL differs from the approved remote")

    branch = git(repo, "symbolic-ref", "--short", "HEAD")
    upstream = git(
        repo, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{upstream}"
    )
    if upstream != f"origin/{branch}":
        raise BackupBlocked(
            "The current branch does not track its matching origin branch"
        )

    head = git(repo, "rev-parse", "HEAD")
    dirty = bool(
        git(
            repo,
            "--no-optional-locks",
            "status",
            "--porcelain",
            "--untracked-files=normal",
        )
    )
    ahead = int(git(repo, "rev-list", "--count", f"{upstream}..HEAD"))
    if not dirty and not ahead:
        LOG.info("No changes or unpushed commits")
        return

    # Fetch the intended branch only. A diverged branch needs manual attention.
    target = f"refs/heads/{branch}"
    git(repo, "fetch", "--no-tags", "origin", target)
    remote_head = git(repo, "rev-parse", "FETCH_HEAD")
    try:
        git(repo, "merge-base", "--is-ancestor", remote_head, head)
    except BackupBlocked as error:
        raise BackupBlocked(
            "Origin has changes absent locally. Resolve them before backing up."
        ) from error

    if is_busy(repo) or git(repo, "rev-parse", "HEAD") != head:
        LOG.info("Skipped: Git state changed while checking origin")
        return

    if dirty:
        if scan_secrets:
            preview_staged_changes(repo)
        git(repo, "add", "--all")
        if git(repo, "diff", "--cached", "--name-only"):
            if scan_secrets:
                scan(repo, "--staged")
            if (repo / ".pre-commit-config.yaml").is_file():
                run(
                    repo, "pre-commit", "run", "--hook-stage", "pre-commit", timeout=300
                )
            git(repo, "commit", "-m", "chore: back up project changes", timeout=300)

    new_head = git(repo, "rev-parse", "HEAD")
    if new_head == remote_head:
        LOG.info("No changes left to push")
        return
    if is_busy(repo) or git(repo, "symbolic-ref", "--short", "HEAD") != branch:
        LOG.info("Skipped push: Git state changed")
        return
    if scan_secrets:
        scan(repo, "--log-opts", f"{remote_head}..{new_head}")
    git(repo, "push", "origin", f"{new_head}:{target}")
    LOG.info("Backed up %s to origin/%s", new_head[:12], branch)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("group", nargs="?")
    group = parser.parse_args().group
    config = Path(__file__).with_name("config.json")
    repos = [
        entry
        for entry in json.loads(config.read_text())["repositories"]
        if (group is None or entry["group"] == group) and "macos" in entry
    ]
    if not repos:
        parser.error("No Mac backup repositories are configured for that group")

    # Avoid inheriting task-specific Git environment overrides.
    for key in tuple(os.environ):
        if key.startswith(("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_")) or key in {
            "GIT_CONFIG_COUNT",
            "GIT_CONFIG_PARAMETERS",
            "GIT_DIR",
            "GIT_WORK_TREE",
            "GIT_INDEX_FILE",
            "GIT_SSH_COMMAND",
        }:
            os.environ.pop(key)
    os.environ["GIT_TERMINAL_PROMPT"] = "0"
    home = Path.home()
    os.environ["PATH"] = (
        f"{home}/.config/bin:/usr/local/bin:/usr/local/go/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    )
    os.environ.setdefault("PRE_COMMIT_HOME", str(home / ".local-user/cache/pre-commit"))
    state = home / ".local-user/state/project-backup"
    state.mkdir(parents=True, exist_ok=True, mode=0o700)
    ca_bundle = state / "ca-bundle.pem"
    if ca_bundle.is_file():
        os.environ.setdefault("SSL_CERT_FILE", str(ca_bundle))
        os.environ.setdefault("NODE_EXTRA_CA_CERTS", str(ca_bundle))

    with (state / "backup.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 0

        handler = RotatingFileHandler(
            state / f"{group or 'all'}.log", maxBytes=262144, backupCount=2
        )
        handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
        LOG.addHandler(handler)
        LOG.setLevel(logging.INFO)
        failures = 0
        for entry in repos:
            settings = entry["macos"]
            repo = Path(os.path.expandvars(settings["path"]))
            LOG.info("Checking %s", entry["name"])
            try:
                backup(repo, settings["remote"], settings["scan_secrets"])
            except (OSError, BackupBlocked, subprocess.TimeoutExpired) as error:
                LOG.error("%s: %s", entry["name"], error)
                failures += 1
        return int(bool(failures))


if __name__ == "__main__":
    raise SystemExit(main())
