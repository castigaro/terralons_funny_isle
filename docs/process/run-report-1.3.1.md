# Run report – Release 1.3.1

## Wishes of this round

Two findings of the user's playthrough of the published 1.3.0, fixed directly in the session (a process round was started and stopped after its triage step; its changes were discarded):

- QA-6: black squares during events in L9/L10 and an earlier level.
- QA-7: goal zones that are only an empty frame, so the player has to try them out (e.g. "Pig to the kitchen" in L10).

## Changes

- QA-6: `EventEffects._particles()` gives every particle pack texture (white on opaque black) the additive material, which covers the goat stampede dust, the barrage and impact puffs and the wave foam in all levels; feedback particles, castaway dust and level decor already blended additively. `tests/levels/test_particle_blend.gd` triggers every event of every level and fails on any node that draws a black-backed texture without additive blending (it failed in all ten levels before the fix).
- QA-7: `data/art/zone_props.json` maps 17 goal zones to a prop or a fence; `ZoneMarker` draws it inside the zone frame (decoration only, no collision). Props as approved by the user in a mock: fence square for goat zones, nest for parrots, snowflake for penguins, cooking pot for the pig's kitchen and galley, crates for hens, bell, dinghy, steam puff, mine cart. `tools/derive_zone_props.gd` builds the nest and dinghy from the excluded pirate pack ship folders and draws the snowflake and the mine cart (`assets/graphics/zone-props-derived/`). Level scenes stay byte-identical, so the frozen-level hashes are untouched. `tests/levels/test_zone_props.gd` checks every entry.

## Release QA

- `python tools/run_tests.py` on 8f8cce6: syntax 64, import 1, gdscript 184, bot 1 (all ten levels won with 3 stars), python 371, smoke 16, validators 9, hygiene 2 – ALL TESTS PASSED.
- Zone captures (`tools/capture_level.py --focus`) of all 17 zones show the props inside their frames; mid-event captures of the L9 and L10 stampedes, the L7 barrage and the L4 wave show light dust and no black squares.
- Export: `python tools/export.py` built `build/TerralonsFunnyIsle.exe` (1.3.1, 137.4 MB), `SMOKE OK`.

## Open points

- The windowed bot playtest (`tools/playtest.py`) was not repeated; the headless bot stage covers solvability, and gameplay is unchanged.
