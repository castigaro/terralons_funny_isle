# Run report – Release 1.3.0

## Wishes of this round

Finish release 1.3.0 after the stopped first round (BI-33, BI-28, BI-29, BI-30 merged): build BI-31 (L9 Crystal Caves with the banana peel) and BI-32 (L10 Sky Temple Ruins with the wind gust, hardest level) in parallel, then prepare 1.3.0 for BI-28 to BI-33. L1–L8 and BI-33 unchanged, no publishing, round ends with a local `v1.3.0-rc1` tag.

## Release goal

Not reached. BI-31 is merged (afa6b17); BI-32 is not. No `v1.3.0-rc1` tag is set and `readyForRelease` is false. The release is prepared as far as it can be: version 1.3.0 in `project.godot` and `export_presets.cfg`, CHANGELOG and README for nine playable islands, a fresh exe. Level 10 stays a locked 'coming soon' entry in this build, and the campaign-complete screen does not exist yet.

## Items

| ID | Title | Path through the process | Status |
|---|---|---|---|
| BI-24 | Clean exit without leaked-instance warnings | closed inside BI-33 (first round): not reproduced in 15 runs | done in 1.3.0 |
| BI-33 | Options and help | first round, merged | done in 1.3.0 |
| BI-28 | L6 Mangrove Marsh, ten-level select | first round, merged | done in 1.3.0 |
| BI-29 | L7 Shipwreck Cove, barrel barrage | first round, merged | done in 1.3.0 |
| BI-30 | L8 Bamboo Hot Springs, geyser burst | first round, merged (2637593) | done in 1.3.0 |
| BI-31 | L9 Crystal Caves, banana peel | UX guidelines, build, review (blocking: bot lost L9 in the windowed flow because the slip throw deadlocked), one rework (bot turn above the input deadzone, blocked throws re-plan), merged | done in 1.3.0 (afa6b17) |
| BI-32 | L10 Sky Temple Ruins, wind gust | UX guidelines, build, review R0 (playtest never loaded L10), rework 1 (unlock built-ahead levels in playtest, failing start is an error), review R1 (three doc and comment changes staged but not committed), rework 2 not carried out, review R2 (same blocker) | not accepted after 2 rework rounds, not merged |
| BI-34 | Release preparation | this report | open, prepared without tag |

## Rework rounds

- BI-31: 1 round. The review found the windowed bot stuck for 180 s on one spot holding a peel; fixed in 9108e79, afterwards all three plain seeds, hold and inject runs win with 3 stars.
- BI-32: 2 rework rounds, ended not accepted. Round 1 fixed the real gaps (playtest unlock and exit code, sharper wind arrow). Both later reviews found the same process defect, not a code defect: the staged changes (doc-comment reorder in `scripts/flow/flow_rules.gd`, a comment on `Item.wind_push`, release notes in `docs/playtest.md`) were never committed, and the second rework coder stopped mid-step. The committed code on `feature/BI-32` (febb4b0) passed run_tests, export smoke and the visual check in both reviews.

## Open points

- BI-32 is the gap: commit the saved patch (`terralons_funny_isle.testdata/release/BI-32-staged-rework.patch`) on `feature/BI-32`, merge main into it, add the L9 < L10 comparison test and the L9 -> L10 unlock link, rerun run_tests and the playtest, merge, then set `v1.3.0-rc1`. The release preparation removed the BI-32 worktree as instructed; the branch and its commits remain.
- QA-5 (new, open): the L9 shard shower shows about a hundred black rings over the screen.
- Human playtest, listening pass, unsigned exe, EventActor warning (BI-35), BONUS tag spacing (BI-36), export-check negative test (BI-37) stay open.
- Observation: L9 result screen shows 'Next level' greyed out because L10 does not exist yet; this resolves with BI-32. The loss screen of L1 focuses 'Next level' by default; not changed by this release.
- Observation: the plain bot times show the curve flattening at the end (L9 126 s, 42 % of the timer, L8 103 s); a human needs two to three times as long. L10 (BI-32 branch) was won by the bot in about 70 s, faster than L8, so it is hardest by task count and event density only.

## Process observations

- Parallel items sharing registry, i18n and bot lists went well: BI-31 merged without conflict because BI-32 never reached main.
- The rework loop has no check that the coder's work is committed before the review starts; two reviews in a row saw the same uncommitted index. A commit-before-review gate would have saved a round.
- Bot-only completion tests did not catch the L9 windowed deadlock; the windowed playtest did. The visual check earned its place.

## Release QA

- Version: 1.3.0 in `project.godot`, `export_presets.cfg` (1.3.0.0) and `tests/core/test_export_tool.py`.
- `python tools/run_tests.py` on main: syntax 62, import 1, gdscript 173, bot 1, python 355, smoke 16 (exit check 15 runs, 0 failed), validators 9 all pass. The hygiene stage reported only this round's own uncommitted CHANGELOG and README edits, made before the run; nothing else changed.
- Export: `python tools/export.py` built `D:/projects2/fdp-runs/terralons_funny_isle/build/TerralonsFunnyIsle.exe`, version 1.3.0, 137.3 MB, built 2026-11-28 16:39 local time, and its smoke run reported `SMOKE OK` (content check over all sprites and the nine built levels clean, no unknown kind or missing resource).
- Visual check: `python tools/playtest.py --out <testdata>/release/pt` (EN, 1920x1080, 106 screenshots) exited 0 with FINISH DONE. Bot times and results, all with 3 stars: L1 14.4 s, L2 35.5 s, L3 38.1 s, L4 62.3 s, L5 63.7 s, L6 64.1 s, L7 80.9 s, L8 103.1 s, L9 126.3 s (42 % of 300 s); the L1 loss and the credits were reached. L10 is not playable (not merged), so the check covers nine levels, not ten.
- What the screenshots show: title and the ten-slot level select (L10 'coming soon', no clipping), settings, intro cards and HUDs of L1–L9 with readable task rows and no clipped text, the textures and themes of every level distinct (sand, farm, jungle, lagoon, basalt, mangrove, shipwreck planks, stone and bamboo, crystal cave), the L9 result and the credits including the new derived art lines. No placeholder shapes seen. One real problem: QA-5 (black rings in `95_l9_crystal_caves_t049_en.png`). In the L9 intro the card overlaps the task panel behind it, which is the usual dimmed backdrop and reads fine.

## BI-24 – Clean exit without leaked-instance warnings (closed in BI-33)

Result: not reproduced.

- Check: `tools/exit_check.py` starts `res://tests/scenes/exit_probe.tscn` headless (Godot 4.7.2, `--fixed-fps 60`, own data folder per run below the testdata folder) in three scenarios, 5 runs each: title then quit, title then level start (`l1_beach_camp`) then quit, level then pause menu then quit. Every run quits through the real path of the game, `main.quit()` (settings flush, then `Audio.quit_game()` with its settle frames).
- Output of all 15 runs: exit code 0, the `EXIT_PROBE` line present, no `ObjectDB instances leaked`, no `resources still in use` and no engine error line. One more pass of the three scenarios with Godot `--verbose` showed no leaked object or resource either.
- Cause: none found. The single sighting in 1.0.0 (run report 1.0.0) was one headless start whose scenario was not recorded and was not reproduced then either; the real quit path (`Audio.quit_game()`: stop every player, wait until the mixer released its playbacks, then `SceneTree.quit()`) leaves nothing behind in any of the three scenarios. No product code change was needed.
- Regression guard: `tools/run_tests.py` runs the 15 probe runs in the smoke stage (one check per run, about 30 s), so a future leak at exit fails the test run. `python tools/exit_check.py --verbose` names the leaked classes for an investigation.
