# Run report – Release 1.3.0

## BI-24 – Clean exit without leaked-instance warnings (closed in BI-33)

Result: not reproduced.

- Check: `tools/exit_check.py` starts `res://tests/scenes/exit_probe.tscn` headless (Godot 4.7.2, `--fixed-fps 60`, own data folder per run below the testdata folder) in three scenarios, 5 runs each: title then quit, title then level start (`l1_beach_camp`) then quit, level then pause menu then quit. Every run quits through the real path of the game, `main.quit()` (settings flush, then `Audio.quit_game()` with its settle frames).
- Output of all 15 runs: exit code 0, the `EXIT_PROBE` line present, no `ObjectDB instances leaked`, no `resources still in use` and no engine error line. One more pass of the three scenarios with Godot `--verbose` showed no leaked object or resource either.
- Cause: none found. The single sighting in 1.0.0 (run report 1.0.0) was one headless start whose scenario was not recorded and was not reproduced then either; the real quit path (`Audio.quit_game()`: stop every player, wait until the mixer released its playbacks, then `SceneTree.quit()`) leaves nothing behind in any of the three scenarios. No product code change was needed.
- Regression guard: `tools/run_tests.py` runs the 15 probe runs in the smoke stage (one check per run, about 30 s), so a future leak at exit fails the test run. `python tools/exit_check.py --verbose` names the leaked classes for an investigation.
