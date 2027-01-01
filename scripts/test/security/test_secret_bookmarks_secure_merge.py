"""Isolated merge tests; never reads the real user's vault."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[3]
SYNC = ROOT / "bookmarks/sync-secret-bookmarks"


class SecureMergeTests(unittest.TestCase):
    def test_merge_and_fail_closed(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            vault = root / "vault.json"
            runtime = root / "runtime.json"
            config = root / "config.json"
            key = root / "dummy.pass"
            key.write_text("dummy-only-passphrase\n")
            key.chmod(0o600)
            config.write_text('{"externalBookmarkFiles": []}')
            env = os.environ | {
                "BOOKMARKS_VAULT_FILE": str(vault),
                "BOOKMARKS_RUNTIME_FILE": str(runtime),
                "BROWSE_CONFIG_FILE": str(config),
                "ANSIBLE_VAULT_PASSWORD_FILE": str(key),
            }

            def run(command, data=None, extra=None):
                return subprocess.run(
                    [str(SYNC), command],
                    input=data,
                    text=True,
                    env=env | (extra or {}),
                    capture_output=True,
                )

            self.assertEqual(run("init").returncode, 0)
            self.assertEqual(run("pull").returncode, 0)
            entries = [
                {
                    "title": "Fixture A",
                    "url": "https://example.com/",
                    "browser": "brave",
                    "container": "Fixture A",
                },
                {
                    "title": "Fixture B",
                    "url": "https://example.com/",
                    "browser": "brave",
                    "container": "Fixture B",
                },
            ]
            result = run("merge", json.dumps(entries))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(vault.read_bytes().startswith(b"$ANSIBLE_VAULT;"))
            self.assertNotIn(b"Fixture A", vault.read_bytes())
            self.assertEqual(json.loads(runtime.read_text())["bookmarks"], entries)
            self.assertEqual(runtime.stat().st_mode & 0o777, 0o600)
            before = (vault.read_bytes(), runtime.read_bytes())
            self.assertEqual(run("merge", json.dumps(entries)).returncode, 0)
            self.assertEqual(before, (vault.read_bytes(), runtime.read_bytes()))
            invalid = entries + [{"title": "Bad", "url": "javascript:alert(1)"}]
            self.assertNotEqual(run("merge", json.dumps(invalid)).returncode, 0)
            conflict = [dict(entries[0], title="Different")]
            self.assertNotEqual(run("merge", json.dumps(conflict)).returncode, 0)
            # A fake graphical prompt exercises the RAM-only password path.
            prompt_bin = root / "pinentry-gtk"
            prompt_bin.write_text(
                '#!/bin/sh\ncat >/dev/null\nprintf "OK\\nD dummy-only-passphrase\\nOK\\n"\n'
            )
            prompt_bin.chmod(0o700)
            graphical = env.copy()
            graphical.pop("ANSIBLE_VAULT_PASSWORD_FILE")
            graphical["PATH"] = str(root) + ":" + env["PATH"]
            response = subprocess.run(
                [str(SYNC), "merge"],
                input=json.dumps(entries),
                text=True,
                env=graphical,
                capture_output=True,
            )
            self.assertEqual(response.returncode, 0, response.stderr)
            self.assertEqual(before, (vault.read_bytes(), runtime.read_bytes()))
            prompt_bin.write_text(
                '#!/bin/sh\ncat >/dev/null\nprintf "ERR 1 cancelled\\n"\n'
            )
            response = subprocess.run(
                [str(SYNC), "merge"],
                input=json.dumps(entries),
                text=True,
                env=graphical,
                capture_output=True,
            )
            self.assertNotEqual(response.returncode, 0)
            self.assertEqual(before, (vault.read_bytes(), runtime.read_bytes()))
            key.write_text("wrong-dummy-password\n")
            self.assertNotEqual(run("merge", json.dumps(entries)).returncode, 0)
            self.assertEqual(before, (vault.read_bytes(), runtime.read_bytes()))


if __name__ == "__main__":
    unittest.main()
