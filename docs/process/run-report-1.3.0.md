# Run report – Release 1.3.0

## Wishes of this round

First round (stopped): BI-33, BI-28, BI-29, BI-30 merged. Second round: BI-31 merged, BI-32 not accepted. Fix round 1.3.0 (this update): finish 1.3.0 with an empty backlog – merge BI-32 (L10), fix QA-5 (L9 shard shower rings), BI-36 (BONUS tag spacing), BI-35 (nut launch warning) and BI-37 (missing-sprite export proof), then release check over all ten levels and the local tag `v1.3.0-rc1`.

## Release goal

Not reached. Only FX-1 (BI-32) is merged; FX-2 (QA-5, BI-36) failed at the merge step and FX-3 (BI-35, BI-37) was not started because it depends on FX-2. The backlog still has open items, so no `v1.3.0-rc1` tag is set and `readyForRelease` is false. All ten levels are playable on main and the fresh exe was verified.

## Items

| ID | Title | Findings | Status | Rework rounds |
|---|---|---|---|---|
| FX-1 | Merge BI-32 (L10 Sky Temple Ruins) with L9 into main | BI-32 | merged (ad43955) | 0 |
| FX-2 | Shard shower without black rings, BONUS tag spacing | QA-5, BI-36 | not merged: committed on `fix/FX-2` (283049b, rain drops drawn with additive blending, tests `test_rain_drops.gd` and `test_tag_gap.gd`), merge step ended before its test run exited | 0 |
| FX-3 | Nut launch warning, missing-sprite export proof | BI-35, BI-37 | not started (dependency FX-2 not merged) | 0 |
| BI-34 | Release preparation | – | open, prepared without tag | – |

Earlier rounds: BI-24, BI-33, BI-28, BI-29, BI-30, BI-31 done in 1.3.0 (see below); BI-31 had 1 rework round, BI-32 2 rework rounds in the second round before FX-1 finished it.

## Deferred findings

None deferred by decision. Open because unfinished: QA-5 and BI-36 (fix on `fix/FX-2`, needs a merge after a complete test run), BI-35 and BI-37 (not started).

## Release QA (main at ad43955 plus this release commit)

- Version: 1.3.0 in `project.godot` and `export_presets.cfg` (1.3.0.0).
- `python tools/run_tests.py`: syntax 64, import 1, gdscript 180, bot 1, python 367, smoke 16 (exit check 15 runs, 0 failed), validators 9, hygiene 2 – all pass.
- Export: `python tools/export.py` built `D:/projects2/fdp-runs/terralons_funny_isle/build/TerralonsFunnyIsle.exe` (version 1.3.0, 137.4 MB, built 2026-11-29 01:00 local time) and its smoke run reported `SMOKE OK` (content check clean, no unknown kind or missing resource).
- Visual check: `python tools/playtest.py --out <testdata>/release/pt2` (EN, 1920x1080, 119 screenshots) exited 0, FINISH DONE. Bot results, all 3 stars: L1 14.5 s, L2 35.9 s, L3 38.4 s, L4 62.3 s, L5 65.9 s, L6 65.9 s, L7 82.8 s, L8 106.6 s, L9 129.5 s (43 % of 300 s), L10 71.6 s with the campaign-complete screen; L1 loss and credits reached. All ten levels covered.
- Screenshots show: title, ten-slot level select without clipping, readable task rows in L9 and L10, distinct themes, L10 campaign-complete result panel with three stars and the Credits button. One real problem, already in the backlog as QA-5: `96_l9_crystal_caves_t049_en.png` still shows about a hundred black rings over L9 (the fix is only on the unmerged branch). No new QA item. DE and 1280x720 were not run in this check.

## Open points

- Merge `fix/FX-2` after a complete run_tests and a visual check of the L9 shower and the BONUS tag in EN and DE at 1920x1080 and 1280x720, then do FX-3, then set `v1.3.0-rc1`.
- Human playtest, listening pass and exe signing stay out of scope.
- Observation: L10 is hardest by task count and event density, but the plain bot needs 71.6 s, less than L8 and L9.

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
