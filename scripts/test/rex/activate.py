#!/usr/bin/env python3
"""Isolated checks for the shared Rex window-activation script."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[3]
ACTIVATE = REPO / "rex/.config/rex/scripts/sesh/activate.sh"
NEW_TAB = REPO / "rex/.config/rex/scripts/sesh/new-tab.sh"


class FakeRex:
    """A stand-in `rex` that records calls and replays scripted answers."""

    def __init__(self, root: Path, log: Path):
        self.root = root
        self.log = log
        self.rex = root / "rex"
        self.rex.write_text(
            f"""#!{os.sys.executable}
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
with open({str(log)!r}, "a") as handle:
    handle.write(json.dumps(args) + "\\n")
env = os.environ

def fail(message, code=1):
    print(message, file=sys.stderr)
    sys.exit(code)

if args == ["client", "inspect", "--json"]:
    if env.get("INSPECT_FAIL"):
        fail("Error: Choose a client with -C.", 4)
    print(json.dumps({{"client": {{"client_id": env.get("REX_CLIENT", "client:app")}}}}))
elif args[:2] == ["window", "new"]:
    if env.get("CREATE_FAIL"):
        fail("Error: could not create the window.", 6)
    print(json.dumps({{"window_id": env.get("NEW_WINDOW", "window:new"),
                      "block_ids": ["block:new"], "revision": 3}}))
elif args[:2] == ["window", "inspect"]:
    if env.get("INSPECT_WINDOW_FAIL"):
        fail("Error: no such window.", 3)
    print(json.dumps({{"session_id": env.get("NEW_SESSION", "session:created"),
                      "window_id": args[2]}}))
elif args[:2] == ["session", "inspect"]:
    print(json.dumps({{"session_id": args[2],
                      "active_window_id": env.get("ACTIVE_WINDOW", "window:active")}}))
elif "session.select" in args:
    count = Path(env["COUNT"])
    seen = int(count.read_text()) + 1 if count.exists() else 1
    count.write_text(str(seen))
    if seen <= int(env.get("FAILURES", "0")):
        fail(env.get("REFUSAL", "Error: refused"), 7)
    print("{{}}")
else:
    fail("Unexpected Rex call: " + repr(args), 99)
""",
            encoding="utf-8",
        )
        self.rex.chmod(0o755)

        # `sleep` records its argument instead of delaying the test.
        sleep = root / "sleep"
        sleep.write_text('#!/bin/sh\nprintf \'sleep %s\\n\' "$1" >> "$SLEEPS"\n')
        sleep.chmod(0o755)
        self.sleeps = root / "sleeps"

        # activate.sh looks for its siblings, so point HOME at the fixture.
        config = root / ".config/rex/scripts/sesh"
        config.mkdir(parents=True)
        for name in ("activate.sh", "new-tab.sh", "cli-path.sh"):
            (config / name).write_text(
                (REPO / "rex/.config/rex/scripts/sesh" / name).read_text()
            )
            (config / name).chmod(0o755)

    def env(self, **overrides):
        environment = dict(os.environ)
        environment.update(
            HOME=str(self.root),
            PATH=f"{self.root}:{os.environ['PATH']}",
            SLEEPS=str(self.sleeps),
            COUNT=str(self.root / "count"),
        )
        environment.pop("REX_CLIENT", None)
        environment.update({k: str(v) for k, v in overrides.items()})
        return environment

    def run(self, script: Path, *args, **overrides):
        result = subprocess.run(
            ["zsh", str(script), *args],
            env=self.env(**overrides),
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.calls = (
            [json.loads(line) for line in self.log.read_text().splitlines()]
            if self.log.exists()
            else []
        )
        self.selects = [call for call in self.calls if "session.select" in call]
        self.sleep_calls = (
            self.sleeps.read_text().splitlines() if self.sleeps.exists() else []
        )
        return result


class ActivateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rex-activate.")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.fake = FakeRex(self.root, self.root / "calls")

    @property
    def activate(self) -> Path:
        return self.root / ".config/rex/scripts/sesh/activate.sh"

    @property
    def new_tab(self) -> Path:
        return self.root / ".config/rex/scripts/sesh/new-tab.sh"

    def test_switches_with_both_ids_and_resolves_the_client_once(self):
        result = self.fake.run(self.activate, "session:one", "window:one")
        self.assertEqual((result.returncode, result.stderr), (0, ""), result.stderr)
        self.assertEqual(
            self.fake.selects,
            [
                [
                    "-C",
                    "client:app",
                    "do",
                    "session.select",
                    "session_id=session:one",
                    "window_id=window:one",
                ]
            ],
        )
        self.assertEqual(self.fake.calls.count(["client", "inspect", "--json"]), 1)
        self.assertEqual(self.fake.sleep_calls, [], "a first attempt must not wait")

    def test_missing_window_falls_back_to_the_active_one(self):
        result = self.fake.run(self.activate, "session:one")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(["session", "inspect", "session:one", "--json"], self.fake.calls)
        self.assertEqual(self.fake.selects[0][-1], "window_id=window:active")

    def test_transient_refusal_is_retried(self):
        result = self.fake.run(
            self.activate,
            "session:one",
            "window:one",
            FAILURES=2,
            REFUSAL="Error: refused",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.fake.selects), 3)
        self.assertEqual(self.fake.selects[0], self.fake.selects[2])
        self.assertEqual(self.fake.sleep_calls, ["sleep 0.15"] * 2)

    def test_permanent_error_is_reported_immediately(self):
        result = self.fake.run(
            self.activate,
            "session:one",
            "window:one",
            FAILURES=99,
            REFUSAL="Error: not_found",
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(self.fake.selects), 1, "a permanent error is not retried")
        self.assertIn("not_found", result.stderr)

    def test_missing_client_is_not_an_error(self):
        result = self.fake.run(
            self.activate, "session:one", "window:one", INSPECT_FAIL=1, FAILURES=99
        )
        self.assertEqual(
            result.returncode, 0, "no app connected means nothing to switch"
        )
        self.assertEqual(self.fake.selects, [])

    def test_empty_session_does_nothing(self):
        result = self.fake.run(self.activate, "")
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.fake.calls, [])

    def test_new_tab_shows_the_window_it_created(self):
        result = self.fake.run(
            self.new_tab, "Logs", "-c", "/tmp", "--", "tail", "-f", "app.log"
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        created = [call for call in self.fake.calls if call[:2] == ["window", "new"]]
        self.assertEqual(
            created[0],
            [
                "window",
                "new",
                "Logs",
                "-c",
                "/tmp",
                "--json",
                "--",
                "tail",
                "-f",
                "app.log",
            ],
            "--json must stay in the options, not become an argument of the command",
        )
        self.assertEqual(len(self.fake.selects), 1)
        self.assertEqual(self.fake.selects[0][-2], "session_id=session:created")
        self.assertEqual(self.fake.selects[0][-1], "window_id=window:new")

    def test_new_tab_without_a_command_still_switches(self):
        result = self.fake.run(self.new_tab, "Scratch")
        self.assertEqual(result.returncode, 0, result.stderr)
        created = [call for call in self.fake.calls if call[:2] == ["window", "new"]]
        self.assertEqual(created[0], ["window", "new", "Scratch", "--json"])
        self.assertEqual(len(self.fake.selects), 1)

    def test_new_tab_creation_failure_never_switches(self):
        result = self.fake.run(self.new_tab, "Logs", CREATE_FAIL=1)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.fake.selects, [])

    def test_new_tab_uninspectable_window_never_switches(self):
        result = self.fake.run(self.new_tab, "Logs", INSPECT_WINDOW_FAIL=1)
        self.assertEqual(
            result.returncode, 0, "the tab exists even if we cannot switch to it"
        )
        self.assertEqual(self.fake.selects, [])


if __name__ == "__main__":
    unittest.main()
