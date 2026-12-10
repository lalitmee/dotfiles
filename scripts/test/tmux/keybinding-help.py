"""Check repository-owned tmux bindings and popup help on a private socket."""

import argparse
import csv
import os
import re
import shlex
import subprocess
import tempfile
from collections import Counter
from functools import cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CONFIG = ROOT / "tmux/.config/tmux"
HELP = CONFIG / "scripts/popup/help/tables"
HELP_COMMAND = re.compile(r"scripts/popup/help/help\.sh ([\w-]+)")
PLUGIN_KEYS = {
    "C-a F": "@fingers-key",
    "C-a C-t": "@tome_key",
    "C-a C-s": "@tome_scratch_key",
}


def binding(command):
    """Read the key and table from tmux's normalized command prefix."""
    words = iter(shlex.shlex(command, posix=True))
    words.whitespace_split = True
    words.commenters = ""
    operation = next(words)
    if operation not in {"bind-key", "unbind-key"}:
        return None
    table = "prefix"
    all_keys = False
    for word in words:
        if word == "-T":
            table = next(words)
        elif word == "-n":
            table = "root"
        elif word == "-N":
            next(words)
        elif word == "-a":
            all_keys = True
        elif word not in {"-r", "-q", "--"}:
            return operation, table, word
    if all_keys:
        return operation, table, None
    raise ValueError(f"Missing key in {command}")


def check(socket, config=CONFIG):
    home = Path(socket).parent / "home"
    home.mkdir()
    env = {**os.environ, "HOME": str(home), "LC_ALL": "C"}
    env.pop("TMUX", None)
    env.pop("TMUX_PANE", None)

    def tmux(*args):
        return subprocess.check_output(
            ["tmux", "-S", socket, *args], env=env, text=True
        )

    @cache
    def normalize(key):
        # Let tmux resolve aliases and modifier ordering using its key parser.
        tmux("bind-key", "-T", "probe", "--", key, "display-message", "probe")
        command = tmux("list-keys", "-T", "probe", "--", key).strip()
        return binding(command)[2]

    tmux("-f", "/dev/null", "new-session", "-d", "exec sleep 60")
    try:
        return check_help(tmux, normalize, config, home)
    finally:
        tmux("kill-server")


def config_commands(tmux, config, home, relative, parents=()):
    if relative in parents:
        raise ValueError(f"Recursive tmux source: {relative}")
    # Parse only. Startup hooks, user overrides, and plugins are never run.
    path = (config / relative).resolve()
    if not path.is_relative_to(config.resolve()):
        raise ValueError(f"Source escapes tmux config: {relative}")
    output = tmux("source-file", "-nv", str(path))
    line_pattern = re.compile(rf"^{re.escape(str(path))}:(\d+): (\S.*)$")
    for line in output.splitlines():
        match = line_pattern.match(line)
        if not match:
            continue
        number, command = match.groups()
        if command.startswith("source-file "):
            for argument in shlex.split(command)[1:]:
                if argument.startswith("-"):
                    continue
                path = Path(argument)
                if path.is_relative_to(home / ".config/tmux"):
                    yield from config_commands(
                        tmux,
                        config,
                        home,
                        str(path.relative_to(home / ".config/tmux")),
                        (*parents, relative),
                    )
                elif path.parent != home / ".local/state/omarchy/current/theme":
                    raise ValueError(f"{relative}:{number}: unhandled source {path}")
        else:
            yield f"{relative}:{number}", command


def check_help(tmux, normalize, config, home):
    help_dir = config / HELP.relative_to(CONFIG)
    errors = []
    active = {}
    options = {}
    for location, command in config_commands(tmux, config, home, "tmux.conf"):
        parsed = binding(command)
        if not parsed:
            if command.startswith("set-option -g "):
                _, _, name, *value = shlex.split(command)
                options[name] = " ".join(value)
            continue
        operation, table, key = parsed
        if key is None:
            for identity in list(active):
                if identity[0] == table:
                    del active[identity]
            continue
        identity = table, normalize(key)
        if operation == "unbind-key":
            active.pop(identity, None)
            continue
        if identity in active:
            errors.append(f"{location}: {table} {key} overwrites {active[identity][0]}")
        active[identity] = location, command

    help_tables = {}
    for (table, _), (_, command) in active.items():
        match = HELP_COMMAND.search(command)
        if match:
            help_tables[match[1]] = table

    for name in sorted(
        set(help_tables) | {path.stem for path in help_dir.glob("*.txt")}
    ):
        path = help_dir / f"{name}.txt"
        if name not in help_tables or not path.is_file():
            errors.append(f"{path.name}: missing popup binding or help file")
            continue
        with path.open(newline="", encoding="utf-8") as stream:
            rows = list(csv.reader(stream, delimiter="\t", quoting=csv.QUOTE_NONE))
        if (
            not rows
            or rows[0] != ["Key", "Description"]
            or any(
                len(row) != 2 or not all(cell.strip() for cell in row)
                for row in rows[1:]
            )
        ):
            errors.append(f"{path.name}: expected nonempty Key and Description columns")
            continue
        keys = Counter(row[0] for row in rows[1:])
        for key, count in keys.items():
            if count > 1:
                errors.append(f"{path.name}: duplicate help key {key}")
        if name == "global":
            prefix = options["prefix"]
            for key in keys:
                parts = key.split()
                if len(parts) == 2 and parts[0] == prefix:
                    identity = "prefix", normalize(parts[1])
                elif len(parts) == 1:
                    identity = "root", normalize(parts[0])
                else:
                    errors.append(f"{path.name}: invalid shortcut {key}")
                    continue
                if (
                    identity not in active
                    and options.get(PLUGIN_KEYS.get(key)) != parts[-1]
                ):
                    errors.append(f"{path.name}: stale shortcut {key}")
        else:
            expected = {key for table, key in active if table == help_tables[name]}
            documented = Counter(normalize(key) for key in keys)
            for key in sorted(documented):
                if documented[key] > 1:
                    errors.append(f"{path.name}: multiple labels for key {key}")
            for key in sorted(expected - documented.keys()):
                errors.append(f"{path.name}: missing key {key}")
            for key in sorted(documented.keys() - expected):
                errors.append(f"{path.name}: stale key {key}")
    return errors


def self_test(directory):
    config = directory / "config"
    help_dir = config / HELP.relative_to(CONFIG)
    help_dir.mkdir(parents=True)
    (config / "tmux.conf").write_text(
        "source-file ~/.config/tmux/tmux.conf.local\n"
        "bind -T demo M-C-x display-message overwritten\n"
        "bind -T other x display-message independent\n"
    )
    (config / "tmux.conf.local").write_text(
        'bind-key -T demo ? run-shell "scripts/popup/help/help.sh demo"\n'
        "bind -T demo C-M-x display-message original\n"
        "bind -T demo x display-message undocumented\n"
        "bind -T demo y display-message removed\n"
        "unbind -T demo y\n"
    )
    (help_dir / "demo.txt").write_text(
        "Key\tDescription\n?\tHelp\nC-M-x\tExample key\ny\tStale key\n"
    )
    assert check(str(directory / "socket"), config) == [
        "tmux.conf:2: demo M-C-x overwrites tmux.conf.local:2",
        "demo.txt: missing key x",
        "demo.txt: stale key y",
    ]
    print("PASS: duplicate bindings and help drift are detected")


if __name__ == "__main__":
    arguments = argparse.ArgumentParser(description=__doc__)
    arguments.add_argument("--self-test", action="store_true")
    with tempfile.TemporaryDirectory(prefix="tmux-bindings-") as temporary:
        directory = Path(temporary)
        if arguments.parse_args().self_test:
            self_test(directory)
        else:
            failures = check(str(directory / "socket"))
            if failures:
                raise SystemExit("\n".join(failures))
            print("PASS: tmux bindings and help keys agree")
