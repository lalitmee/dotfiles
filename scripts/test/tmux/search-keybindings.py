"""Check source lookup and table navigation with real fzf in a terminal."""

import os
import fcntl
from pathlib import Path
import pty
import re
import select
import shutil
import subprocess
import struct
import tempfile
import termios
import time


root = Path(__file__).resolve().parents[3]
source = root / "tmux/.config/tmux/scripts/popup/search-keybindings.sh"
with tempfile.TemporaryDirectory(
    prefix="keybindings-",
    dir="/tmp/opencode" if Path("/tmp/opencode").is_dir() else None,
) as directory:
    home = Path(directory)
    config = home / ".config/tmux"
    config.mkdir(parents=True)
    (config / "tmux.conf.local").write_text(
        "bind -T other x display-message wrong\n"
        "bind -r 'x' display-message correct\n"
        "bind -T special a display-message wrong\n"
        "bind -T special z display-message correct\n"
    )
    (config / "tmux.conf").write_text("")
    script = home / "picker.zsh"
    script.write_text(source.read_text().replace("/tmp/tmux", str(home / "tmp")))
    lib = home / "lib/popup-style.sh"
    lib.parent.mkdir()
    lib.write_text((root / "tmux/.config/tmux/scripts/lib/popup-style.sh").read_text())
    tmux = home / "tmux"
    tmux.write_text("""#!/bin/sh
case "$1" in
    list-keys) printf '%s\n' 'bind-key -r -T prefix x display-message correct' 'bind-key -T prefix y display-message another' 'bind-key -T prefix g switch-client -T special' 'bind-key -T root F2 switch-client -T special' 'bind-key -T special z display-message special-action'
        for key in F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12; do
            printf 'bind-key -T special %s switch-client -T root\n' "$key"
        done ;;
    show-option) echo C-a ;;
    display) echo 120 ;;
    display-popup) for arg do command=$arg; done; zsh -c "$command" ;;
    new-window) printf '%s\n' "$2" > "$HOME/jump" ;;
esac
""")
    tmux.chmod(0o755)
    fzf = home / "fzf"
    fzf.write_text("#!/bin/sh\nawk -F '\t' -v key=\"$KEY\" '$3 == key {print; exit}'\n")
    fzf.chmod(0o755)
    env = dict(
        os.environ, HOME=str(home), PATH=f"{home}:{os.environ['PATH']}", EDITOR="true"
    )
    for key, line in [("x", 2), ("z", 4)]:
        subprocess.run(["zsh", str(script)], env=dict(env, KEY=key), check=True)
        assert (
            home / "jump"
        ).read_text().strip() == f"nvim +{line} {config}/tmux.conf.local", (
            key,
            (home / "jump").read_text(),
        )
    (home / "jump").unlink()
    original_config = (config / "tmux.conf.local").read_text()
    (config / "tmux.conf.local").write_text("bind -T other x display-message wrong\n")
    subprocess.run(["zsh", str(script)], env=dict(env, KEY="x"), check=True)
    assert not (home / "jump").exists(), (
        "missing binding must not jump to another table"
    )
    (config / "tmux.conf.local").write_text(original_config)

    # Exercise the real fzf bindings, not an imitation of its reload actions.
    real_fzf = shutil.which("fzf")
    assert real_fzf, "fzf is required"
    fzf.write_text(f'#!/bin/sh\nexec "{real_fzf}" "$@"\n')
    pid, master = pty.fork()
    if pid == 0:
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 120, 0, 0))
        os.execvpe(
            "zsh",
            ["zsh", "-f", str(script)],
            dict(
                env,
                TERM="xterm-256color",
                FZF_DEFAULT_OPTS="",
                FZF_DEFAULT_OPTS_FILE="/dev/null",
            ),
        )

    def wait_for(text):
        output = b""
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if select.select([master], [], [], 0.1)[0]:
                try:
                    output += os.read(master, 65536)
                except OSError as error:
                    raise AssertionError(
                        f"picker exited waiting for {text!r}: {output[-500:]!r}"
                    ) from error
                if text.encode() in output:
                    return
        raise AssertionError(f"missing {text!r}: {output[-500:]!r}")

    reaped = False
    try:
        wait_for("Search tmux keybindings")
        os.write(master, b"\x14")  # Ctrl-T
        wait_for("Tables>")
        tables = (home / "tmp/keytables.txt").read_text().splitlines()
        rows = {}
        for row in tables:
            display, table, marker = row.split("\t")
            assert marker == "__table__"
            rows.setdefault(table, display)
        root_rows = [
            re.sub(r"\x1b\[[0-9;]*m", "", row.split("\t")[0])
            for row in tables
            if row.split("\t")[1] == "root"
        ]
        assert len(root_rows) > 1, "long entry lists must wrap"
        assert all(len(row) <= 102 for row in root_rows), root_rows
        assert all(not row.strip().startswith("root") for row in root_rows[1:])
        assert list(rows) == ["root", "prefix", "special"]
        plain = {
            table: re.sub(r"\x1b\[[0-9;]*m", "", row) for table, row in rows.items()
        }
        assert re.split(r"\s{2,}", plain["special"].strip()) == [
            "special",
            "13",
            "C-a → g, F2",
        ]
        assert re.split(r"\s{2,}", plain["prefix"].strip()) == ["prefix", "3", "C-a"]
        assert (
            plain["root"].index("1")
            == plain["prefix"].index("3")
            == plain["special"].index("13")
        )
        entry_column = plain["special"].index("C-a")
        assert ", ".join(row[entry_column:].strip() for row in root_rows) == ", ".join(
            f"special → F{i}" for i in range(1, 13)
        )
        colors = {
            table: re.search(r"\x1b\[(?:1;)?38;[25];[0-9;]+m", row)[0]
            for table, row in rows.items()
        }
        assert len(set(colors.values())) == 3
        for row in (home / "tmp/keybindings_all.txt").read_text().splitlines():
            display, table = row.split("\t")[:2]
            assert colors[table] in display, "table color must match in both views"
        os.write(master, b"F12")  # Select a root continuation row, not its heading.
        time.sleep(0.1)
        os.write(master, b"\r")
        wait_for("Bindings>")
        os.write(master, b"\x1b[Z")  # Shift-Tab
        wait_for("Search tmux keybindings")
        os.write(master, b"\x14")
        wait_for("Tables>")
        os.write(master, b"special 13")
        wait_for("1/5")
        os.write(master, b"\r")
        wait_for("Bindings>")
        os.write(master, b"z")
        wait_for("1/1")
        os.write(master, b"\r")
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            done, status = os.waitpid(pid, os.WNOHANG)
            if done:
                reaped = True
                break
            time.sleep(0.05)
        else:
            raise AssertionError("Enter did not finish source selection")
        assert os.waitstatus_to_exitcode(status) == 0
        assert (home / "jump").exists(), [
            p.read_text() for p in (home / "tmp").glob("search-log-*")
        ]
        assert (
            home / "jump"
        ).read_text().strip() == f"nvim +4 {config}/tmux.conf.local"
    finally:
        if not reaped:
            os.killpg(pid, 9)
            # Never block forever on a picker that left a straggler behind.
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                if os.waitpid(pid, os.WNOHANG)[0]:
                    break
                time.sleep(0.05)
        os.close(master)
print("PASS: literal source lookup and real-fzf table browsing, drill-down, and return")
