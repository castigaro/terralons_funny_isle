# Run report – Release 1.3.0

## Wishes of this round

First round (stopped): BI-33, BI-28, BI-29, BI-30 merged. Second round: BI-31 merged, BI-32 not accepted. Fix round 1.3.0 (this update): finish 1.3.0 with an empty backlog – merge BI-32 (L10), fix QA-5 (L9 shard shower rings), BI-36 (BONUS tag spacing), BI-35 (nut launch warning) and BI-37 (missing-sprite export proof), then release check over all ten levels and the local tag `v1.3.0-rc1`.

## Release goal

Reached: all items of 1.3.0 are merged, the backlog has no open or planned item, the bot wins all ten levels with 3 stars, the fresh exe passes its smoke run, local tag `v1.3.0-rc1`. No push.

The fix round merged FX-1 itself. FX-2 (reviewed, verdict merge) stopped at its merge step because the step ended before its test run exited, and FX-3 had not started. Both were finished outside the run: FX-2 merged after a complete green `run_tests` on the branch, FX-3 built and merged directly, then the release check below.

## Items

| ID | Title | Findings | Status | Rework rounds |
|---|---|---|---|---|
| FX-1 | Merge BI-32 (L10 Sky Temple Ruins) with L9 into main | BI-32 | merged (ad43955) | 0 |
| FX-2 | Shard shower without black rings, BONUS tag spacing | QA-5, BI-36 | merged (ae79552) outside the run after a green `run_tests` on the branch | 0 |
| FX-3 | Nut launch warning, missing-sprite export proof | BI-35, BI-37 | merged (1628c04), built outside the run | – |
| BI-34 | Release preparation | – | done, tag `v1.3.0-rc1` | – |

Earlier rounds: BI-24, BI-33, BI-28, BI-29, BI-30, BI-31 done in 1.3.0; BI-31 had 1 rework round, BI-32 2 rework rounds in the second round before FX-1 finished it.

- BI-35: the code fix was already on main (d12924b, instance ids bound to the throw timers); FX-3 adds the headless test that frees the coconuts before their throw and checks the event ends cleanly. The test runner does not scan the engine log, so "no warning" was checked by reading the test log.
- BI-37: `python tools/export.py --prove-missing-sprite` removed the chicken sprite in a copy below `<testdata>/export-proof`; the throwaway exe's smoke run failed with `SMOKE FAIL level l1_beach_camp: unknown kind chicken` and the tool printed `PROOF OK`. BI-26 criterion 3 is verified. Documented in README (no repo CLAUDE.md/AGENTS.md exists).

## Deferred findings

None.

## Release QA (main at 1628c04)

- `python tools/run_tests.py`: syntax 64, import 1, gdscript 182, bot 1, python 371, smoke 16, validators 9, hygiene 2 – ALL TESTS PASSED.
- Export: `python tools/export.py` built `build/TerralonsFunnyIsle.exe` (version 1.3.0, 137.4 MB) and its smoke run reported `SMOKE OK`.
- Visual check EN 1920x1080 (`tools/playtest.py --out <testdata>/final-130`): all ten levels won with 3 stars – L1 14.5 s, L2 36.0 s, L3 38.6 s, L4 62.3 s, L5 66.2 s, L6 66.0 s, L7 83.1 s, L8 107.3 s, L9 129.8 s, L10 71.7 s with `campaign_complete=true`; L1 loss reached.
- Visual check DE 1280x720 for L9 (`--levels l9 --locale de --size 1280x720`): won with 3 stars. The shard shower at 49 s shows light blue drops, no black rings, in both runs (QA-5 fixed); BONUS tag rows readable with a clear gap in EN and DE (BI-36).

## Open points

- Human playtest, listening pass and exe signing stay out of scope.
- Observation: L10 is hardest by task count and event density, but the plain bot needs 71.7 s, less than L8 and L9.
- Observation: the L9 drops are still many small rings, now light instead of black; if they feel too busy in the human playtest, a later round can thin them out.

## Process observations

- Merge steps ended while a long `run_tests` run was still active (FX-2, and earlier retries for FX-1): the merge gate needs a longer wait or a run started earlier.
- A commit-before-review gate was added for this round; the BI-32 uncommitted-rework defect did not recur.

## Earlier detail

## BI-24 – Clean exit without leaked-instance warnings (closed in BI-33)

Result: not reproduced.

- Check: `tools/exit_check.py` starts `res://tests/scenes/exit_probe.tscn` headless (Godot 4.7.2, `--fixed-fps 60`, own data folder per run below the testdata folder) in three scenarios, 5 runs each: title then quit, title then level start (`l1_beach_camp`) then quit, level then pause menu then quit. Every run quits through the real path of the game, `main.quit()` (settings flush, then `Audio.quit_game()` with its settle frames).
- Output of all 15 runs: exit code 0, the `EXIT_PROBE` line present, no `ObjectDB instances leaked`, no `resources still in use` and no engine error line. One more pass of the three scenarios with Godot `--verbose` showed no leaked object or resource either.
- Cause: none found. The single sighting in 1.0.0 (run report 1.0.0) was one headless start whose scenario was not recorded and was not reproduced then either; the real quit path (`Audio.quit_game()`: stop every player, wait until the mixer released its playbacks, then `SceneTree.quit()`) leaves nothing behind in any of the three scenarios. No product code change was needed.
- Regression guard: `tools/run_tests.py` runs the 15 probe runs in the smoke stage (one check per run, about 30 s), so a future leak at exit fails the test run. `python tools/exit_check.py --verbose` names the leaked classes for an investigation.
