# Vision – Terralon's Funny Isle 2

Terralon's Funny Isle 2 is a hectic, single-player, keyboard-first slapstick action game for Windows (Godot 4.7.2, offline, EN/DE). A castaway runs, dashes, grabs, carries and throws animals and items across five handcrafted, fully visible tropical island levels (1 Beach Camp, 2 Farm Meadow, 3 Jungle, 4 Lagoon, 5 Volcano Cliffs) against a 3–5 minute timer, while data-driven funny tasks and seeded slapstick events keep things going wrong. Every action and failure gets a visible, audible, funny reaction; stars, instant retries and deterministic events give replay value.

The backlog keeps v1's island, castaway, tasks, EN/DE support and proven tooling (test runner, play/export scripts, i18n, Balance autoload, data-folder override) and replaces turn-based survival, fog of war and placeholder art with real-time action, polished CC0 art and full audio.

Release 1 = all must requirements of R-1..R-72; the cheap should/could items R-17, R-34, R-58, R-69, R-70, R-72 are included; gamepad, key rebinding, extra levels and online features stay out (non-goals; extra levels lifted in 1.3.0).

## Refinement changes

BI-1 split into foundation/tooling (BI-1) and asset import/validator (BI-13); BI-12 split into bot playthrough (BI-12) and windowed smoke, performance, clip check and export (BI-14); BI-10/BI-11 made clear with a default task/event allocation; vague criteria quantified with balance defaults; missing requirement details added (R-10 latency, R-54 sliders also in pause, R-55 language switch on title, R-41 screenshot sequence).

## PO assumptions

- The target repo may be empty, so BI-1 initialises Git on main if needed (done in project setup).
- Restart key R, hint key H, finish key Enter or F; announcer runs on the Effects bus; the bot drives the game through the same input actions as the player.
- "Reference machine" for performance means the development machine; "returns to normal within a few seconds" defaults to at most 3 s; "readable at 1280x720" means animals and items at least 24 px on their shorter side at that resolution.
- The concrete per-level task/event allocation in BI-10/BI-11 is a default the implementer may swap within the example pools if a sprite is missing, documented in the level JSON.

## Suggested build order (4 parallel worktrees)

BI-1 first; then BI-13, BI-3, BI-2 in parallel; then BI-5, BI-4, BI-8, BI-9; then BI-6, BI-7, BI-10; then BI-11, BI-12, BI-14.

## Release 1.1.0 – Finished-look release

Release 1.1.0 makes the game look and read finished without touching gameplay: a readable display font with full EN/DE glyphs, one clean result screen, a HUD 3-star target a player understands at a glance, a live island scene behind every menu, and textured ground without flat placeholder shapes. Difficulty, timers, tasks and events stay as in 1.0.0 until human player feedback is in. Per-theme level items BI-20 to BI-23 and BI-24 stay open (6-item cap).

PO assumptions: (1) no external services, so no new packs are downloaded; missing elements (barn, huts, lava) are composed or derived from existing CC0 sprites by a tool script and recorded in assets/SOURCES.md; (2) readability is verified by tools/playtest.py screenshots at 1920x1080 plus a 1280x720 pass and the windowed clip stage; (3) level scene files are per-level, so theme items can run in parallel after BI-19; (4) the release is 1.1.0 with a local v1.1.0 tag.

## Release 1.2.0 – Finished Look

Release 1.1.0 gave the game a finished HUD and result flow. Release 1.2.0 finishes the look: textured ground with edges and no placeholder shapes, a live island scene behind the menus, and five levels that each read as their theme at first sight (camp on the beach, farm, dense jungle, lagoon village, dark volcano with lava glow), plus a clean single start cue and a clean credits screen. Difficulty, timers, tasks, events, layout and gameplay positions stay exactly as they are. Every release ships as a fresh exported exe whose smoke run loads every level and fails on any missing sprite or resource, so a bug like the 1.1.0 missing-animals exe cannot ship again.

Assumptions: (1) the run_tests hygiene failure of the BI-19 merge was most likely caused by the user playing in parallel and is verified rather than assumed; (2) BI-24 (clean exit warnings), the difficulty curve, own L4/L5 music and a new castaway sprite stay out of scope; (3) only assets from packs listed in assets/SOURCES.md or new CC0 packs without account are used, each recorded in SOURCES.md and credits; (4) BI-26, QA-1, QA-2 and BI-27 ride along in the release preparation; BI-25 is superseded by BI-27.

## Release 1.3.0 – Ten islands

The user lifted the former non-goal "extra levels". Release 1.3.0 doubles the campaign from five to ten levels: after 5 Volcano Cliffs come 6 Mangrove Marsh, 7 Shipwreck Cove, 8 Bamboo Hot Springs, 9 Crystal Caves and 10 Sky Temple Ruins. Each new level has its own clearly different island theme and adds exactly one new gag to the data-driven pool: the crab (animal, L6), the barrel barrage (event, L7), the geyser burst (event, L8), the banana peel (item, L9) and the wind gust (event, L10). Difficulty ramps steadily from L5 (250 s, 4 tasks, 3 events) to L10, the hardest level; every timer stays within 180–300 s and the bot wins every level with 3 stars under worst-case event timing. L1–L5 stay unchanged in layout, tasks, timers, difficulty and art. The level select shows all ten levels on one screen; unlock stays sequential and 1.2.x saves stay valid. Options and help adds reset progress, a fullscreen/window switch (F11 everywhere, remembered) and a Controls screen generated from the real input map, and closes BI-24. Non-goals stay: gamepad, key rebinding, online features, own music per level, a new castaway sprite. The round ends with a local v1.3.0-rc1 tag and a fresh exported exe whose smoke run covers all ten levels.

PO assumptions for 1.3.0: (1) Themes and gags are picked by the PO as above; an implementer may swap a gag for another of the same kind if no CC0 sprite or sound is available, provided it stays unique across L6–L10 and is documented in the level JSON. (2) Default allocation: L6 5 tasks/3 events, L7 5/4, L8 6/4, L9 6/5, L10 7/5 with the shortest event intervals; timers may be raised within 180–300 s so the bot still reaches 3 stars. (3) The six-item cap holds, so BI-24 rides along inside BI-33. (4) "Readable at 1280x720" keeps the 1.0.0 meaning. (5) Version bump, CHANGELOG, visual pass over all ten levels, fresh export and the rc1 tag belong to the release stage after all six items are merged. (6) Tests run with a redirected data folder below terralons_funny_isle.testdata and not several Godot suites at once.

Continuation (second round of 1.3.0): BI-28, BI-29, BI-30 and BI-33 are merged; BI-31 (L9, banana peel) and BI-32 (L10, wind gust, campaign-complete line) run in parallel and independent of each other, with L9 fixed at 6 tasks and 5 events and L10 at 7 or more tasks and the shortest event intervals; the item merged second adds the L9 < L10 comparison test and the L9 -> L10 unlock link. BI-34 prepares the release; BI-35 to BI-37 are open follow-ups.
