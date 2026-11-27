"""tools/exit_check.py: leak lines in warnings and errors, the per-run problem list and the 15 planned probe runs."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import exit_check  # noqa: E402

CLEAN = "Godot Engine v4.7.2.stable.official\nEXIT_PROBE scenario=title screen=1\n"
LEAK_WARNING = "WARNING: ObjectDB instances leaked at exit (run with --verbose for details).\n"
LEAK_ERROR = "ERROR: 2 resources still in use at exit (run with --verbose for details).\n"


class LeakLinesTest(unittest.TestCase):
    def test_finds_warning_and_error_lines(self):
        lines = exit_check.leak_lines(CLEAN + LEAK_WARNING + "   at: cleanup (core/object/object.cpp)\n" + LEAK_ERROR)
        self.assertEqual(len(lines), 2)
        self.assertIn("ObjectDB instances leaked", lines[0])
        self.assertIn("resources still in use", lines[1])

    def test_clean_output_has_none(self):
        self.assertEqual(exit_check.leak_lines(CLEAN), [])

    def test_ansi_colours_are_ignored(self):
        self.assertEqual(len(exit_check.leak_lines("\x1b[33mWARNING: ObjectDB instances leaked at exit\x1b[0m\n")), 1)


class CheckOutputTest(unittest.TestCase):
    def test_clean_run_passes(self):
        self.assertEqual(exit_check.check_output(CLEAN, 0), [])

    def test_leak_fails_once_per_line(self):
        problems = exit_check.check_output(CLEAN + LEAK_ERROR, 0)
        self.assertEqual(len(problems), 1)
        self.assertTrue(problems[0].startswith("leak:"))

    def test_exit_code_timeout_and_missing_probe_line(self):
        self.assertIn("exit code 1", exit_check.check_output(CLEAN, 1))
        self.assertIn("timeout", exit_check.check_output(CLEAN, None))
        self.assertIn("no EXIT_PROBE line", exit_check.check_output("Godot Engine\n", 0))

    def test_error_lines_fail_unless_allowlisted(self):
        text = CLEAN + "ERROR: something broke\n"
        self.assertEqual(len(exit_check.check_output(text, 0)), 1)
        allow = [re.compile("something broke")]
        self.assertEqual(exit_check.check_output(text, 0, allow), [])


class PlanTest(unittest.TestCase):
    def test_fifteen_runs_with_own_data_folders(self):
        base = common.TESTDATA / "unit_exit"
        runs = exit_check.plan(base)
        self.assertEqual(len(runs), 15)
        self.assertEqual(sorted({scenario for _n, scenario, _d in runs}), ["level", "pause", "title"])
        dirs = {d for _n, _s, d in runs}
        self.assertEqual(len(dirs), 15)
        for d in dirs:
            self.assertTrue(str(d).startswith(str(base)))

    def test_probe_args(self):
        args = exit_check.probe_args("pause", Path("x/data"))
        self.assertIn(exit_check.PROBE_SCENE, args)
        self.assertIn("--exit-scenario=pause", args)
        self.assertIn("--data-dir=x/data", args)
        self.assertGreater(args.index("--exit-scenario=pause"), args.index("--"))
        self.assertNotIn("--verbose", args)
        self.assertEqual(exit_check.probe_args("title", Path("d"), verbose=True)[0], "--verbose")

    def test_run_uses_the_runner_and_reports_each_run(self):
        base = common.TESTDATA / "unit_exit"
        calls = []

        def fake(godot, args, env, timeout):
            calls.append(args)
            scenario = [a for a in args if a.startswith("--exit-scenario=")][0].split("=", 1)[1]
            if scenario == "pause":
                return 0, "EXIT_PROBE scenario=pause\n" + LEAK_WARNING
            return 0, "EXIT_PROBE scenario=%s\n" % scenario

        checks = exit_check.run(Path("godot.exe"), base, runs=2, runner=fake)
        self.assertEqual(len(calls), 6)
        failed = [name for name, ok, _d in checks if not ok]
        self.assertEqual(failed, ["exit pause_1", "exit pause_2"])
        self.assertTrue((base / "exit" / "logs" / "pause_1.log").is_file())


if __name__ == "__main__":
    unittest.main()
