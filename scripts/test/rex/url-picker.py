#!/usr/bin/env python3
"""Focused URL picker tests; never open a browser or change the clipboard."""

import base64
import importlib.util
import io
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "rex/.config/rex/scripts/url_picker.py"
spec = importlib.util.spec_from_file_location("url_picker", SCRIPT)
picker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(picker)
URL = "https://example.com/path?q=one&next=$(no-shell)"


class UrlPickerTests(unittest.TestCase):
    def test_extract(self):
        text = """Old https://old.example/x.
        [docs](https://example.com/wiki/Foo_(bar)).
        IPv6 <http://[::1]:3000/a> and https://EXAMPLE.com/a?q=1&b=2;
        Ignore ftp://example.com, https://, https://[bad, https://host:bad/a
        Ignore https://user:password@example.com and https://example.com/\u202eevil
        Latest https://old.example/x.
        """
        self.assertEqual(
            picker.extract_urls(text),
            [
                "https://old.example/x",
                "https://EXAMPLE.com/a?q=1&b=2",
                "http://[::1]:3000/a",
                "https://example.com/wiki/Foo_(bar)",
            ],
        )

    def run_picker(self, key="enter", code=0, output=None, capture=URL):
        results = [
            subprocess.CompletedProcess([], 0, capture),
            subprocess.CompletedProcess(
                [], code, output if output is not None else f"{key}\n{URL}\n"
            ),
            subprocess.CompletedProcess([], 0),
        ]
        with (
            patch.dict("os.environ", {"REX_TARGET_BLOCK": "block:source"}),
            patch.object(picker.subprocess, "run", side_effect=results) as run,
            patch("sys.stdout", new_callable=io.StringIO) as stdout,
            patch("builtins.input", return_value="") as prompt,
        ):
            result = picker.main()
        return result, run, stdout.getvalue(), prompt

    def test_open_uses_source_unwrap_and_argument_array(self):
        result, run, stdout, _ = self.run_picker()
        self.assertEqual(result, 0)
        self.assertEqual(stdout, "")
        self.assertEqual(
            run.call_args_list[0].args[0],
            ["rex", "capture", "-b", "block:source", "--trim", "--unwrap"],
        )
        fzf = run.call_args_list[1]
        self.assertIn("--expect=enter,ctrl-y", fzf.args[0])
        self.assertTrue("env" not in fzf.kwargs, "fzf must inherit the user's defaults")
        self.assertEqual(run.call_args_list[2].args[0], ["rex", "open", URL])

    def test_user_fzf_styling_and_bindings_are_not_overridden(self):
        with patch.dict(
            "os.environ",
            {
                "FZF_DEFAULT_OPTS": "--color=prompt:#ff628c --bind=ctrl-j:down",
                "FZF_DEFAULT_OPTS_FILE": "/tmp/user-fzf-options",
            },
        ):
            _, run, _, _ = self.run_picker()
        fzf = run.call_args_list[1]
        self.assertTrue(
            "env" not in fzf.kwargs, "fzf must inherit both defaults variables"
        )
        self.assertIn("--no-border", fzf.args[0])
        self.assertIn("--no-expect", fzf.args[0])
        self.assertIn("--no-print-query", fzf.args[0])
        for option in fzf.args[0]:
            self.assertFalse(option.startswith(("--color=", "--layout=", "--bind=")))

    def test_copy_uses_osc52_without_open(self):
        _, run, stdout, _ = self.run_picker(key="ctrl-y")
        encoded = base64.b64encode(URL.encode()).decode()
        self.assertEqual(stdout, f"\033]52;c;{encoded}\007")
        self.assertEqual(run.call_count, 2)

    def test_cancel_and_no_match_have_no_side_effect(self):
        for code in (1, 130):
            with self.subTest(code=code):
                result, run, stdout, _ = self.run_picker(code=code, output="")
                self.assertEqual(result, 0)
                self.assertEqual(run.call_count, 2)
                self.assertEqual(stdout, "")

    def test_no_urls(self):
        _, run, stdout, prompt = self.run_picker(capture="No links here")
        self.assertEqual(run.call_count, 1)
        self.assertEqual(stdout, "")
        prompt.assert_called_once()

    def test_untrusted_or_malformed_picker_output_fails_closed(self):
        for output in ("enter\nhttps://other.example\n", f"weird\n{URL}\n", URL):
            with self.subTest(output=output), self.assertRaises(RuntimeError):
                self.run_picker(output=output)

    def test_picker_error(self):
        with self.assertRaises(RuntimeError):
            self.run_picker(code=2)

    def test_missing_source_does_not_capture_another_pane(self):
        with patch.dict("os.environ", {}, clear=True), self.assertRaises(RuntimeError):
            picker.main()

    def test_capture_and_open_errors_propagate(self):
        for call in (0, 2):
            with self.subTest(call=call):
                results = [
                    subprocess.CompletedProcess([], 0, URL),
                    subprocess.CompletedProcess([], 0, f"enter\n{URL}\n"),
                    subprocess.CompletedProcess([], 0),
                ]
                results[call] = subprocess.CalledProcessError(1, "rex")
                with (
                    patch.dict("os.environ", {"REX_TARGET_BLOCK": "block:source"}),
                    patch.object(picker.subprocess, "run", side_effect=results),
                    self.assertRaises(subprocess.CalledProcessError),
                ):
                    picker.main()

    def test_binding_registered_once(self):
        config = (ROOT / "rex/.config/rex/init.lua").read_text()
        self.assertEqual(config.count('rex.bind("alt+u", "pick_pane_url")'), 1)
        self.assertIn("url_picker.py", config)


if __name__ == "__main__":
    unittest.main()
