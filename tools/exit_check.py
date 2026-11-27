"""Clean-exit check: python tools/exit_check.py [--runs 5] [--verbose].

Starts the real game flow headless through res://tests/scenes/exit_probe.tscn in three scenarios (title then quit,
title then level start then quit, level then pause menu then quit), each runs times with its own data folder below
<testdata>/exit_check, and fails on any 'ObjectDB instances leaked' or 'resources still in use' line, any engine
error line, a non-zero exit code or a missing EXIT_PROBE line. tools/run_tests.py runs it in the smoke stage.
Exit codes: 0 clean, 1 failure, 2 Godot binary missing.
"""
import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import TESTDATA, find_godot, godot_env, load_allowlist, run_godot, scan_output, strip_ansi  # noqa: E402

PROBE_SCENE = "res://tests/scenes/exit_probe.tscn"
SCENARIOS = ("title", "level", "pause")
RUNS = 5
TIMEOUT = 60
LEAK_PATTERNS = ("ObjectDB instances leaked", "resources still in use")
PROBE_LINE = "EXIT_PROBE scenario="
EXIT_OK, EXIT_FAIL, EXIT_NO_GODOT = 0, 1, 2


def leak_lines(text: str) -> list:
    """Return every output line (warning or error) that reports leaked instances or resources at exit."""
    return [line.strip() for line in strip_ansi(text).splitlines() if any(p in line for p in LEAK_PATTERNS)]


def check_output(text: str, rc, allowlist=()) -> list:
    """Return the problems of one probe run: leak lines, engine error lines, exit code and a missing probe line."""
    problems = ["leak: %s" % line for line in leak_lines(text)]
    problems += ["error: %s" % line for line in scan_output(text, allowlist) if not any(p in line for p in LEAK_PATTERNS)]
    if rc is None:
        problems.append("timeout")
    elif rc != 0:
        problems.append("exit code %s" % rc)
    if PROBE_LINE not in strip_ansi(text):
        problems.append("no EXIT_PROBE line")
    return problems


def probe_args(scenario: str, data_dir: Path, verbose: bool = False) -> list:
    """Godot arguments of one headless probe run (run_godot adds --headless and --path)."""
    extra = ["--verbose"] if verbose else []
    return extra + ["--fixed-fps", "60", PROBE_SCENE, "--", "--exit-scenario=%s" % scenario,
                    "--data-dir=%s" % Path(data_dir).as_posix()]


def plan(base: Path, runs: int = RUNS, scenarios=SCENARIOS) -> list:
    """Return [(name, scenario, data_dir)] for every run, each with its own data folder below base/exit."""
    out = []
    for scenario in scenarios:
        for i in range(runs):
            name = "%s_%d" % (scenario, i + 1)
            out.append((name, scenario, Path(base) / "exit" / name))
    return out


def run(godot, base: Path, runs: int = RUNS, scenarios=SCENARIOS, verbose: bool = False, runner=run_godot) -> list:
    """Run every planned probe; return [(check name, ok, detail)] and keep each log below base/exit/logs."""
    allowlist = load_allowlist()
    env = godot_env(base)
    logs = Path(base) / "exit" / "logs"
    logs.mkdir(parents=True, exist_ok=True)
    checks = []
    for name, scenario, data_dir in plan(base, runs, scenarios):
        data_dir.mkdir(parents=True, exist_ok=True)
        rc, out = runner(godot, probe_args(scenario, data_dir, verbose), env, timeout=TIMEOUT)
        (logs / ("%s.log" % name)).write_text(out, encoding="utf-8")
        problems = check_output(out, rc, allowlist)
        checks.append(("exit %s" % name, not problems, "\n".join(problems)))
    return checks


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--runs", type=int, default=RUNS)
    parser.add_argument("--verbose", action="store_true", help="pass --verbose to Godot to name leaked classes")
    opts = parser.parse_args(argv)
    godot = find_godot()
    if godot is None:
        print("Godot binary not found (set GODOT_BIN)", file=sys.stderr)
        return EXIT_NO_GODOT
    checks = run(godot, TESTDATA / "exit_check", opts.runs, verbose=opts.verbose)
    bad = [c for c in checks if not c[1]]
    for name, ok, detail in checks:
        print("%s %s" % ("ok  " if ok else "FAIL", name))
        if detail:
            print("  " + detail.replace("\n", "\n  "))
    print("exit check: %d runs, %d failed" % (len(checks), len(bad)))
    return EXIT_FAIL if bad else EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
