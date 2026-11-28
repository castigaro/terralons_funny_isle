# Playtest log (R-24, R-72)

Release 1.0.0 target: levels of about 3–5 minutes, a first run of about 20–30 minutes in total. The 3-star limit is the level timer × (1 − `three_star_time_share` 0.25), so a 3-star run has to finish within timer × 0.75.

## Per level (BI-11)

Bot times come from the headless completion tests (`tests/levels/test_complete_*.gd`, seeded schedule, events active, 60 fps fixed clock). "Bot, no wait" is the pure work time (`TFI_BOT_NO_HOLD=1`, measured for L3–L5; L1 and L2 from the BI-10 notes in `docs/levels.md`), "bot, held" is the test as committed, which holds the last task until every event has ended. First-run times are an estimate (bot, no wait × 3, assumption A-2), not a measurement with a human player.

| Level | Timer | 3-star: finish within | Bot, no wait | Bot, held | First run (source) |
|---|---|---|---|---|---|
| `l1_beach_camp` | 240 s | 180 s (3:00) | about 15 s | 90.8 s | about 45 s (estimate) |
| `l2_farm_meadow` | 210 s | 157 s (2:37) | about 30 s | 115.3 s | about 90 s (estimate) |
| `l3_jungle` | 200 s | 150 s (2:30) | 38.6 s | 131.2 s | about 116 s (estimate) |
| `l4_lagoon` | 260 s | 195 s (3:15) | 63.0 s | 191.4 s | about 189 s (estimate) |
| `l5_volcano_cliffs` | 250 s | 187 s (3:07) | 61.6 s | 114.2 s | about 185 s (estimate) |
| `l6_mangrove_marsh` | 260 s | 195 s (3:15) | 65.6 s | 97.9 s | about 197 s (estimate) |
| `l7_shipwreck_cove` | 290 s | 217 s (3:37) | 73.0 s | 160.1 s | about 219 s (estimate) |
| `l8_bamboo_hot_springs` | 295 s | 221 s (3:41) | 100.8 s | 157.9 s | about 302 s (estimate) |
| `l9_crystal_caves` | 300 s | 225 s (3:45) | 125.8 s | 136.2 s | about 377 s (estimate) |
| `l10_sky_temple_ruins` | 300 s | 225 s (3:45) | 64.7 s | 135.2 s | about 194 s (estimate) |
| Total | 2605 s (43:25) | 1953 s (32:33) | about 639 s | 1330.2 s | about 1914 s, 31:54 (estimate) |

## Reading

- The bot knows every target, never misses a grab and walks shortest paths, so the × 3 estimate is a lower bound. It puts L4 and L5 at about 3 minutes (inside the 3–5 minute range) and L1–L3 below it; the estimated total of about 10 minutes is below the 20–30 minute target.
- The upper bound of a first run without restarts is the sum of the timers, 19:20. Restarts for missed optional tasks (sandcastle, goat before the stampede, feeding before the rain) and replays for 3 stars add to it. Whether the real first run reaches 20–30 minutes needs a human run; it is handed to the windowed smoke run of BI-14 as an open point, and the timers (180–300 s rule) stay as they are until then.
- Escalation holds in the data: seconds per work unit fall from 48 (L1) to 35.7 (L5), L5 has four tasks and three events (L1: three and two), two of which always overlap (the bot test sees two active events at once), and the first event window of L4 and L5 opens at 20 s. L6 (BI-28) continues the ramp: 32.5 s per unit, five tasks of which three are required (L5: four and two), four events (L5: three) with the first window at 18 s, and the crab pinch slows every careless approach. L7 (BI-29) ramps again: 29.0 s per unit, four required tasks of five (L6: three), five events in 290 s (L6: four in 260 s) with the first window at 14 s, and the barrel barrage knocks loads out of careless hands on the busy middle path. Its plain bot runs finish before the gull squall, so all three seeds give the same time; the barrage at 14–28 s always falls inside them. L8 (BI-30) keeps four required tasks of five but ramps the rest: 26.8 s per unit (11 units), six events in 295 s (L7: five in 290 s) with the first window at 12 s and a mean gap of 22.6 s between event starts (L7: 32.25 s), and two geyser bursts on the paths to the bath house and the moss garden launch whatever stands on a vent. Its plain bot runs need about 101–103 s, so the west burst (12–24 s), the moss slick, the steam shower and the east burst (94–108 s) fall inside them for every seed; the latest worst case wins at 134.5 s, 86.7 s inside the 3-star limit. L9 (BI-31) ramps to six required tasks of seven and 23.1 s per unit (13 units, the banana peel slip task counts two), five events in 300 s with the first window at 11 s and a shortest start gap of 3 s (L8: 3 s); the bot makes two animals slip first (it throws a peel just beyond a goat or chicken and walks at the animal from behind, so it flees over the peel). Its plain bot runs need 98.6 s for all three seeds, the worst cases win at 112.3 s and 117.6 s (at least 107 s inside the 3-star limit, 61 % of the timer left) and the injection run at 164.8 s (measured after the BI-31 bot rework: the slip throw turns with full-strength input, because a turn input of 0.2 sat on the 0.2 action deadzone and froze the castaway at the stand point in the windowed playtest; a blocked throw re-plans, and a staged hold waits outside the target zone, so a coconut that knocks the unit out of the castaway's hands cannot deliver it early). The windowed playtest (`python tools/playtest.py --levels l9`, progress with L1–L8 won seeded) won L9 with 3 stars in English at 1920x1080 (130.0 s bot time, 175.9 s left, 43 % used) and in German at 1280x720 (120.3 s, 182.3 s left, 40 % used); `tools/flat_area_check.py` finds no flat window in either set of shots. The full English playtest without `--levels` won L1–L9 with 3 stars each (L9 138.2 s bot time, 46 % used). L10 (BI-32) is the hardest level by its data: seven required tasks of eight, 13 work units in 300 s (23.1 s per unit), eight events with the first window at 10 s, a mean gap of 12.9 s and a minimum gap of 2 s between event starts, three wind gusts that push everything loose. Its seven pens sit around a central court, so the plain bot needs only about 65–69 s and its ×3 first-run estimate (about 194 s) stays below L8's; the difficulty comes from the event density, not from longer walks. The latest worst case wins at 121.7 s, 103.3 s inside the 3-star limit (FX-1 run, with the hat task due before the storm shower).

## Decision on the L1 and L2 event windows

Unchanged (25–45 s and 20–40 s first windows). With the estimated first runs of about 45 s and 90 s the first event of L1 and both events of L2 fire during a normal first run; only a very fast replay can finish L1 before its parrot raid, which is fine for a learning level.

## Windowed check

The three new levels were rendered with the windowed binary (`python tools/capture_level.py --level res://scenes/levels/<id>.tscn`, output in the testdata folder): castaway 98 px (L3, L5) and 146 px (L4) tall at 1080p, the theme mix (jungle grass and trees, sand ring and lagoon, rock clusters) reads as intended. An interactive play-through by a person was not possible in this autonomous run.

## Bot playthrough (BI-12)

`tests/bot/test_bot_<level>.gd` play every shipped level headless on the 60 fps fixed clock. The bot only feeds the real input actions: `tests/support/action_input.gd` presses `move_*` (analog per axis), `dash` and `interact` through `Input.action_press` before the castaway reads them and sends `finish` as an `InputEventAction`; it never sets an input source, moves an entity or calls the session (`tests/core/test_bot_input_only.py` scans for that). A press reaches the castaway one physics tick later, so the driver stands still for two ticks after a throw press. The level knowledge sits in `tests/support/bot_plans.gd` (steps per task: kinds, target zone, use target); `bot_planner.gd` turns it into goals for `level_driver.gd`, `bot_run.gd` runs one level and checks it.

Matrix per level (six runs, L1 and L9 eight):

| Run | Schedule | Check |
|---|---|---|
| `plain` × 3 | seeded: the level seed plus two extra seeds from `tests/fixtures/bot/seeds.json` (pairwise different schedules, checked in `test_bot_selftest.gd`) | won, every task done, 3 stars |
| `hold` earliest / latest | every event at the start or end of its window | as `plain`, and every scheduled event triggered and ended before the win |
| `inject` | level seed | every task entity the bot grabs is thrown into open water once; non-swimmers must be lost with reason `water` and respawn at a reachable point within throw flight + respawn delay + 1 s, swimmers must be free and grabbable again within 25 s; won with every task done |
| `finish_off` (L1) | level seed, `auto_finish_when_all_done` off | REQUIRED_DONE and not won while the bot keeps `finish` back, then the finish action wins with 3 stars |
| `determinism` (L1, L9) | level seed twice | equal entries except `wall_seconds` |

Worst case: the `hold` runs keep the final unit of the last open task back until every scheduled event has ended ("staged" hold: the bot carries the unit to a waiting band of 1.5–2.5 × `use_radius` around the target, so it never sits inside the target zone, and delivers it right after the last event). Throw spots for the injection are found by ray and motion queries only: a reachable cell, a direction, the castaway walking on to the shore line, and a predicted landing on water inside the bounds and outside the thrown kind's own target zones (a throw never counts as a delivery). A kind with no water at all outside its target zones is recorded under `inject_skipped` (L3: the frogs, whose pond is the only water inside the bounds); a kind without a spot in a level that has such water fails the run.

Results of the BI-12 run (elapsed game seconds until the win, 3-star limit in brackets):

| Level | Plain (3 seeds) | Hold earliest | Hold latest | Inject (respawns) |
|---|---|---|---|---|
| `l1_beach_camp` (180 s) | 14.5 / 14.5 / 14.5 | 61.0 | 93.7 | 57.7 (5) |
| `l2_farm_meadow` (157 s) | 35.0 / 35.0 / 35.0 | 78.4 | 108.4 | 58.0 (2) |
| `l3_jungle` (150 s) | 38.0 / 37.2 / 37.9 | 98.4 | 118.4 | 53.5 (2, frogs skipped) |
| `l4_lagoon` (195 s) | 62.6 / 59.6 / 65.7 | 158.4 | 178.4 | 81.2 (3) |
| `l5_volcano_cliffs` (187 s) | 63.0 / 63.0 / 63.0 | 98.2 | 101.0 | 145.8 (6) |
| `l6_mangrove_marsh` (195 s) | 68.2 / 65.2 / 63.1 | 87.6 | 92.6 | 91.1 |
| `l7_shipwreck_cove` (217 s) | 78.7 / 78.7 / 78.7 | 150.8 | 155.6 | 131.4 (9) |
| `l8_bamboo_hot_springs` (221 s) | 103.2 / 103.2 / 103.2 | 129.5 | 134.5 | 153.7 (3) |
| `l9_crystal_caves` (225 s) | 98.6 / 98.6 / 98.6 | 112.3 | 117.6 | 164.8 (11) |
| `l10_sky_temple_ruins` (225 s) | 65.1 / 68.9 / 67.0 | 116.3 | 121.7 | 111.1 (7) |
| Total | – | – | – | about 17 min wall time for the bot runs of all ten levels (FX-1 run) |

L4 latest is the tightest case: the big wave ends at 178 s, the staged hold wins at 178.4 s, 16.6 s inside the 3-star limit. L1 and L5 finish their plain runs before or between the events, so their seeds give the same times. All runs end with 3 stars, the injection runs included.

Each test writes its run to `<testdata>/run_tests/bot/<level>.json` (`TFI_BOT_REPORT_DIR`, set by `tools/common.py`): `{level, runs: [...]}`, one entry per (variant, mode, seed) with result, reason, state, tasks done/total, done ids, time left, elapsed, three-star time, stars, triggered, ended and scheduled event ids, respawns, throws, inject errors and skips, stuck task, last goal, carried kind, `wall_seconds` and `written_at`. `python tools/run_tests.py` prints the fresh runs as a table in its `bot` stage and fails on a missing level or a failed run; a failing test prints `BOT FAIL level=… mode=… seed=… variant=… reason=… stuck_task=… goal=… carried=… elapsed=… tasks=… time_left=…`. `TFI_BOT_TRACE=1` prints goals, throws, losses and respawns of every run.

## Windowed smoke and performance (BI-14)

`python tools/smoke.py` (also the opt-in stages of `python tools/run_tests.py --windowed`, see the README) ran the real game flow in a borderless window at 1920x1080 and 1280x720 on the development machine, which is the reference machine (Windows 11, NVIDIA GeForce RTX 3060 Laptop GPU, OpenGL 3.3 compatibility renderer, vsync on as in the project default).

- **Smoke:** title and all five levels at both sizes, three screenshots each plus one bonk frame per level; the music matched every screen (`title`, `level_1`–`level_3` as mapped in the level data), every level played a shake and a puff for `object_bonked`, and the picture outside the HUD changed by 2.0–7.6 % between the first and the third shot (animated water and foliage, castaway idle). No engine error and no audio or rendering warning in stdout or the log file.
- **Performance:** 60 s bot run (`hold`) on `l4_lagoon` with its first event window at 20 s, frame times taken from the first frame after the intro card:

  | Size | Frames after 1 s | Average | Maximum | Frames above 33 ms |
  |---|---|---|---|---|
  | 1920x1080 | 22089 | 2.67 ms | 12.51 ms | 0 |
  | 1280x720 | 34970 | 1.69 ms | 10.32 ms | 0 |

  Physics ran at 60 ticks per second throughout. The driver presents faster than the display refresh in the borderless window although vsync is reported on; the 33 ms limit holds with a wide margin either way, so no warm-up or other product change was needed.
- **German clip check:** title, level select (stars, open and locked tiles), settings, credits, the intro card of `l4_lagoon` (four tasks, the most of any level), HUD with four prompts, the "Neustart!" level cue and the "Kokosnüsse im Anflug!" HUD cue at once, pause, result win and result loss with every task missing: 0 problems at both sizes. The overlong German fixture text on the Play button was found (6 problems), so the check is live.
- **Castaway size:** 98 px at 1080p in every level (`l1_beach_camp` to `l5_volcano_cliffs`), minimum 64 px.
- **Observation, not changed:** in L1 the world prompt of the use target near the top edge can sit under the task panel, and right after a restart the "Neustart!" cue and the announcer caption ("Los!") stand on top of each other for about a second. Neither clips a text; both are left for a later layout round.
- **Export:** `python tools/export.py` built `build/TerralonsFunnyIsle.exe` (136 MB, pack embedded, version 1.0.0.0), and its headless smoke start printed `SMOKE OK`. With `APPDATA` pointed at an empty folder it exits with 3 and `export templates for 4.7.2 missing at <path>`.

## Lagoon village (BI-22)

- **Runs:** `python tools/playtest.py --levels l4` at 1920x1080 and 1280x720 (EN) and once in German, each with a progress file that unlocks L4 in the run's own data folder (a level-only run cannot start a locked level); the bot won L4 with 3 stars in all three runs (62.3 s bot time, 197.5 s left of 260 s, 24 % used – unchanged by the dressing). `tools/flat_area_check.py` found no flat window in the 21 in-level frames.
- **First sight:** the start frame already shows a stilt hut on the water, the dock leading to it from the south shore and the rowing dinghy; the timed frames add the west, east and north huts with their docks and the two sailing boats. Every actor (castaway, penguin, ducks, items) draws above the docks and stays visible; the huts sit on water where no actor walks, so the y-sort never hides one. The big wave (north-east beach) and the parrot raid (north-west) happen far from the decor.
- **L1 versus L4:** Beach Camp reads as a camp on sand (tent, campfire, crates, dune grass, no water in the middle), the Lagoon as a village on the water (thatched stilt huts, plank docks, boats on the animated water); they share no theme texture and are told apart at a glance.
- **Observation, not changed:** the start frame still shows the "GO!" chip and the big "GO!" text together (QA-1, release preparation); the pack dinghy is upscaled 4.5× and looks slightly soft next to the crisper huts.

The human first run (20–30 minutes, listening pass for the sounds) stays open: no human is available in this autonomous run.

## Jungle look (BI-21)

`python tools/playtest.py --levels l2,l3 --every 6` at 1920x1080 and with `--size 1280x720`, output below the coding testdata folder (`bi21-playtest-l2l3-<size>`; the data folder was seeded with a progress file that unlocks L2 and L3, because `--levels` alone cannot start a locked level). L2 is main's Farm Meadow (assumption A-J4: BI-27 repeats the comparison after BI-20).

- Shots compared side by side: `07`–`12_l2_farm_meadow_t003`–`t033_en.png` against `17`–`22_l3_jungle_t003`–`t033_en.png` at both sizes. L3 reads as jungle at first sight: deep green tinted grass, ferns and grass tufts everywhere, large leaves and bushes in the grass pockets and a closed wall of trees, creepers and palms on the outer ring; L2 shows bright open grass with a few flowers. They cannot be confused.
- Grass luma (mean sRGB luma of the green pixels between the HUD bands): L2 0.639–0.641, L3 0.374–0.421, 34–42 % darker (required at least 15 %). The `GrassTint` mirror gives a 22 % drop on the bare fill tile; the shots drop more because ferns and leaves add darker greens.
- Contrast against the tinted grass (WCAG): white animal bodies 3.0:1 (L2 1.8:1), the dark outline of the animals and zone markers 3.9:1, the light zone-marker line 3.1:1. The red parrot is close in luma (1.35:1) but separated by hue and its dark drawn outline.
- Canopy fade seen in the shots: the castaway carrying the goat behind a bottom-ring crown (`18_l3_jungle_t009_en.png`) and a frog behind a bush stay visible through the faded sprite; no actor was hidden by more than half.
- `python tools/flat_area_check.py <dir> --glob "*_l3_*_t*.png"`: no hit on the ground; 41 windows at 1920x1080 and 7 at 1280x720 sit inside the flat-shaded crowns of the large foliage-pack trees on the bottom ring (drawn art of a listed pack, not placeholders). L2: no hits.
- Bot: L3 won with 3 stars in 38.4 s (main: 38.1 s), L2 in 36.0 s; the headless bot playthrough and `test_complete_l3_jungle.gd` win as before (no decoration has collision).
- Performance: the windowed perf stage pointed once at `l3_jungle` (about 310 decoration props, about 160 of them polling for the canopy fade) gave 17944 frames, average 3.29 ms, maximum 28.17 ms, none above 33 ms at 1920x1080.

## Volcano Cliffs dressing (BI-23)

- Visual check: `python tools/playtest.py --levels l5` at 1920x1080 and 1280x720 (progress with L1–L4 won seeded into the testdata folder so L5 is open). The in-level shots read as a volcano at first sight: dark textured basalt, scorched ash on the former grass, glowing lava fissures with soft halos on the rock clusters, cliff faces along the south coast and the inlet, warm grey boulders. Penguin, chicken, goat and pig keep their silhouette through the light halo, hat and bucket through the light outline; the shelter and mud pool markers stay readable. `tools/flat_area_check.py` finds no flat window in the L5 shots at either size (the ash field first measured 0.013–0.014, so the ash shade gained a wider luma spread).
- Comparison: L1 and L4 played in the same check stay light sand with the dark item outlines, no animal halo and the teal shadows (the level overrides apply to L5 only); L5 is the only dark level.
- Performance: `smoke.py` perf stage with `--perf-level=l5_volcano_cliffs` (42 particles, ground shader on four layers), 60 s bot run, frame times after 1 s:

  | Size | Frames | Average | Maximum | Frames above 33 ms |
  |---|---|---|---|---|
  | 1920x1080 | 25793 | 2.29 ms | 9.14 ms | 0 |
  | 1280x720 | 24579 | 2.40 ms | 12.51 ms | 0 |

- Bot: L5 is still won with three stars in all six bot runs (plain, hold, inject), 187 s left in the plain runs as before.
- Corner rework (after the review): `python tools/playtest.py --levels l5 --locale en` at 1920x1080 and with `--size 1280x720`, output in the testdata folder `fixer-BI-23/playtest-l5-1080` and `fixer-BI-23/playtest-l5-720` (progress with L1–L4 won seeded). In `05_l5_volcano_cliffs_start_en.png` the south inlet shows no light-blue rectangle at either lower corner any more: the water collision strip of the SE and SW cells (13,20) and (19,20) is closed by the opaque cliff base, the face wraps around both corners into the inlet water, and the inner corners (13,19) and (19,19) are filled with a lighter lip. The south face along the inlet shows no vertical seams. Correction (second rework): those shots still showed a small light-blue pocket between the rounded sand edge and the strip in both corner cells, an arc that floated inside the inner corners and a hard cut where the wrap face ended; the shore art's transparent pixels showed the water there. `tools/flat_area_check.py` finds no flat window in the L5 shots at either size; L5 is won with three stars, 187 s left. Perf stage on L5 again: 1920x1080 30392 frames, average 1.94 ms, maximum 8.62 ms; 1280x720 29885 frames, average 1.97 ms, maximum 9.30 ms; no frame above 33 ms.
- Second corner rework: the visible coast edge now equals the collision edge. The cliff owns the whole 22 px water collision strip with a light rim band on its land side, ground patches (`CornerGround`, sand centre tile pixels under the shared volcanic ground material) close the pockets of the rounded outer shore corners, the inner corners get a quarter-ring rim at the same distance, so it joins the straight rims, the wrap face fades out over 16 px and straight pieces repeat 2 px past both tile ends against filtering seams. `python tools/playtest.py --levels l5 --locale en` at 1920x1080 and with `--size 1280x720` (output `fixer-BI-23/r2d-1080` and `fixer-BI-23/r2-playtest-l5-720`, progress with L1–L4 won seeded), crops of both inlet corners from `05_l5_volcano_cliffs_start_en.png` at three times zoom: no light-blue patch inside the land cells, the inner arcs run into the rim of the S and E/W neighbours, the wrap face fades without a cut or rim stub, no line every 128 px along the inlet face. `tools/flat_area_check.py` finds no flat window in the 7 in-level shots at either size; L5 is won with three stars, 186.8 s left. Perf stage on L5 (`--perf-level=l5_volcano_cliffs`): 1920x1080 30029 frames, average 1.96 ms, maximum 8.54 ms; 1280x720 29217 frames, average 2.02 ms, maximum 9.19 ms; no frame above 33 ms.

## Sky Temple Ruins notes for the release (BI-32)

- At 1920x1080 the eight-row task panel of L10 can cover entities in the top-left corner of the view.
- L10 is the hardest level by task count and event density, not by walking time: the bot needs about 65–69 s and the ×3 human estimate (about 194 s) stays below L8's (see Reading).
- The temple grass patches between the flagstones read as generic grass; the columns, stairs, statues and banners carry the temple look.
- Before L9 was merged (FX-1) the windowed playtest opened L10 by recording a win of the unbuilt L9 in its redirected profile ("UNLOCK AHEAD l9_crystal_caves"); with all ten levels built it plays L9 before L10 and logs no UNLOCK AHEAD line. The playtest fails with "FINISH FAILED" when a level cannot start or is not won, and logs `campaign_complete=true` only for L10.
