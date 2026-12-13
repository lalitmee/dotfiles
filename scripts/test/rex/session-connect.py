#!/usr/bin/env python3
"""Isolated checks for the shared Rex fzf/gum connection script."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[3]
CONNECT = REPO / "rex/.config/rex/scripts/sesh/connect.sh"
TYPING = "Error: The person is typing; try again after a pause; nothing was done."


class ConnectionTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="rex-session-connect.")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.log = self.root / "calls"
        self.env = dict(os.environ)
        self.env.update(
            HOME=str(self.root),
            PATH=f"{self.root}:{os.environ['PATH']}",
            CALLS=str(self.log),
            COUNT=str(self.root / "count"),
        )
        self.env.pop("REX_CLIENT", None)
        rex = self.root / "rex"
        rex.write_text("""#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
with open(os.environ['CALLS'], 'a') as log:
    log.write(json.dumps(args) + '\\n')
if args == ['client', 'inspect', '--json']:
    if os.environ.get('INSPECT_FAIL'):
        print('Error: Choose a client with -C.', file=sys.stderr)
        sys.exit(4)
    print(json.dumps({'client': {'client_id': os.environ.get('REX_CLIENT', 'client:fixed')}}))
elif args == ['list', '--json']:
    print(json.dumps({'sessions': [{'label': 'project with spaces', 'session_id': 'session:existing'}]}))
elif args and args[0] == 'new':
    if os.environ.get('CREATE_FAIL'):
        print('Error: Creation failed.', file=sys.stderr)
        sys.exit(6)
    print(os.environ.get('CREATE_JSON', json.dumps({'session_id': 'session:created'})))
elif args[:4] == ['-C', os.environ.get('REX_CLIENT', 'client:fixed'), 'do', 'session.select']:
    count = Path(os.environ['COUNT'])
    n = int(count.read_text()) + 1 if count.exists() else 1
    count.write_text(str(n))
    if n <= int(os.environ.get('FAILURES', '0')):
        print(os.environ['REFUSAL'], file=sys.stderr)
        sys.exit(7)
else:
    print('Unexpected Rex call: ' + repr(args), file=sys.stderr)
    sys.exit(99)
""")
        rex.write_text(
            rex.read_text().replace("#!/usr/bin/env python3", "#!" + sys.executable, 1)
        )
        rex.chmod(0o755)
        helper = self.root / ".config/rex/scripts/sesh/find-session-for-directory.sh"
        helper.parent.mkdir(parents=True)
        helper.write_text("#!/bin/zsh\nexit 0\n")
        sleep = self.root / "sleep"
        sleep.write_text('#!/bin/sh\nprintf \'sleep %s\\n\' "$1" >> "$SLEEPS"\n')
        sleep.chmod(0o755)
        self.env["SLEEPS"] = str(self.root / "sleeps")

    def run_connect(self, selection="🪟 project\tsession:existing", **environment):
        run = subprocess.run(
            ["zsh", str(CONNECT), selection],
            env=self.env | environment,
            input="",
            capture_output=True,
            text=True,
            timeout=10,
        )
        self.calls = (
            [json.loads(line) for line in self.log.read_text().splitlines()]
            if self.log.exists()
            else []
        )
        self.selects = [call for call in self.calls if "session.select" in call]
        self.sleeps = (
            (self.root / "sleeps").read_text().splitlines()
            if (self.root / "sleeps").exists()
            else []
        )
        return run

    def test_cli_fallback_and_existing_path(self):
        resolver = CONNECT.parent / "cli-path.sh"
        result = subprocess.run(
            ["zsh", str(resolver), "client", "inspect", "--json"],
            env=self.env,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("client:fixed", result.stdout)
        bundle = (
            self.root
            / "Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS"
        )
        bundle.mkdir(parents=True)
        bundled = bundle / "rex"
        bundled.write_text("#!/bin/sh\nprintf 'bundled:%s' \"$1\"\n")
        bundled.chmod(0o755)
        result = subprocess.run(
            ["/bin/zsh", str(resolver), "probe"],
            env=self.env | {"PATH": "/usr/bin:/bin"},
            capture_output=True,
            text=True,
        )
        self.assertEqual((result.returncode, result.stdout), (0, "bundled:probe"))

    def test_immediate_success_without_sleep(self):
        run = self.run_connect()
        self.assertEqual((run.returncode, run.stderr), (0, ""))
        self.assertEqual(
            self.selects,
            [
                [
                    "-C",
                    "client:fixed",
                    "do",
                    "session.select",
                    "session_id=session:existing",
                ]
            ],
        )
        self.assertEqual(self.sleeps, [])

    def test_typing_retries_preserve_client_and_target(self):
        run = self.run_connect(FAILURES="2", REFUSAL=TYPING)
        self.assertEqual((run.returncode, run.stderr), (0, ""))
        self.assertEqual(len(self.selects), 3)
        self.assertTrue(all(call == self.selects[0] for call in self.selects))
        self.assertEqual(self.sleeps, ["sleep 0.15"] * 2)
        self.assertEqual(self.calls.count(["client", "inspect", "--json"]), 1)

    def test_typing_exhaustion_preserves_failure(self):
        run = self.run_connect(FAILURES="99", REFUSAL=TYPING)
        self.assertEqual(run.returncode, 7)
        self.assertEqual(len(self.selects), 21)
        self.assertEqual(len(self.sleeps), 20)
        self.assertIn(TYPING, run.stderr)
        self.assertIn("Could not open", run.stderr)

    def test_unrelated_failures_do_not_retry(self):
        for error in [
            "Error: Remote control is off.",
            "Error: request timed out.",
            "Error: A dialog or popup is open; nothing was done.",
        ]:
            with self.subTest(error=error):
                self.log.unlink(missing_ok=True)
                run = self.run_connect(FAILURES="99", REFUSAL=error)
                self.assertEqual(run.returncode, 7)
                self.assertEqual(len(self.selects), 1)
                self.assertEqual(self.sleeps, [])
                self.assertIn(error, run.stderr)

    def test_inherited_client_is_pinned(self):
        run = self.run_connect(REX_CLIENT="client:chosen", FAILURES="1", REFUSAL=TYPING)
        self.assertEqual(run.returncode, 0)
        self.assertTrue(all(call[1] == "client:chosen" for call in self.selects))

    def test_ansi_fzf_and_gum_label_selection(self):
        for selection in [
            "🪟 \033[36mproject with spaces\033[0m\tsession:existing",
            "🪟 \033[36mproject with spaces\033[0m",
        ]:
            with self.subTest(selection=selection):
                self.log.unlink(missing_ok=True)
                run = self.run_connect(selection)
                self.assertEqual(run.returncode, 0, run.stderr)
                self.assertEqual(self.selects[0][-1], "session_id=session:existing")
                self.assertFalse(any(call[0] == "new" for call in self.calls))

    def test_directory_is_created_once_when_switch_retries(self):
        directory = self.root / "project with spaces"
        directory.mkdir()
        run = self.run_connect(
            f"📁 ~/project with spaces\t{directory}", FAILURES="2", REFUSAL=TYPING
        )
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(
            [call for call in self.calls if call[0] == "new"],
            [["new", "project with spaces", "-c", str(directory), "--json"]],
        )
        self.assertEqual(len(self.selects), 3)
        self.assertTrue(
            all(call[-1] == "session_id=session:created" for call in self.selects)
        )

    def test_gum_directory_expands_home(self):
        (self.root / "project").mkdir()
        run = self.run_connect("📁 ~/project")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn(
            ["new", "project", "-c", str(self.root / "project"), "--json"], self.calls
        )

    def test_creation_failure_or_missing_id_never_selects(self):
        for environment in [{"CREATE_FAIL": "1"}, {"CREATE_JSON": "{}"}]:
            with self.subTest(environment=environment):
                self.log.unlink(missing_ok=True)
                run = self.run_connect(f"📁 folder\t{self.root}", **environment)
                self.assertNotEqual(run.returncode, 0)
                self.assertEqual(self.selects, [])

    def test_ambiguous_client_fails_before_creation(self):
        run = self.run_connect(f"📁 folder\t{self.root}", INSPECT_FAIL="1")
        self.assertEqual(run.returncode, 4)
        self.assertIn("Choose a client", run.stderr)
        self.assertEqual(self.calls, [["client", "inspect", "--json"]])

    def test_empty_selection_has_no_side_effects(self):
        run = self.run_connect("")
        self.assertEqual(run.returncode, 0)
        self.assertEqual(self.calls, [])


if __name__ == "__main__":
    unittest.main()
