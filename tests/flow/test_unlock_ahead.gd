extends TestCase
## UnlockAhead: wins that open a level built ahead of an earlier one, and the --levels prefix filter of the playtest.

const UnlockAhead := preload("res://tests/support/unlock_ahead.gd")
const IDS := ["l1_a", "l2_b", "l3_c", "l9_crystal_caves", "l10_sky_temple_ruins"]


func test_first_and_unknown_levels_need_nothing() -> void:
	var m := ProgressModel.defaults(IDS)
	check_eq(UnlockAhead.wins_needed(IDS, "l1_a", m.is_unlocked), [], "first level")
	check_eq(UnlockAhead.wins_needed(IDS, "zzz", m.is_unlocked), [], "unknown level")


func test_only_the_unbuilt_predecessor_is_needed() -> void:
	var m := ProgressModel.defaults(IDS)
	for id in ["l1_a", "l2_b", "l3_c"]:
		m.record_win(id, 3, 60.0)
	check_eq(UnlockAhead.wins_needed(IDS, "l10_sky_temple_ruins", m.is_unlocked), ["l9_crystal_caves"], "only L9")


func test_fresh_profile_needs_every_predecessor_in_order() -> void:
	var m := ProgressModel.defaults(IDS)
	check_eq(UnlockAhead.wins_needed(IDS, "l10_sky_temple_ruins", m.is_unlocked),
			["l1_a", "l2_b", "l3_c", "l9_crystal_caves"], "all before L10")


func test_unlocked_level_needs_nothing() -> void:
	var m := ProgressModel.defaults(IDS)
	for id in ["l1_a", "l2_b", "l3_c", "l9_crystal_caves"]:
		m.record_win(id, 3, 60.0)
	check_eq(UnlockAhead.wins_needed(IDS, "l10_sky_temple_ruins", m.is_unlocked), [], "already open")


func test_recording_the_needed_wins_unlocks_the_level() -> void:
	var m := ProgressModel.defaults(IDS)
	m.record_win("l1_a", 3, 60.0)
	for id in UnlockAhead.wins_needed(IDS, "l10_sky_temple_ruins", m.is_unlocked):
		m.record_win(id, 3, 60.0)
	check_true(m.is_unlocked("l10_sky_temple_ruins"), "L10 open")


func test_level_filter_matches_whole_prefixes() -> void:
	check_true(UnlockAhead.selected("l10_sky_temple_ruins", []), "empty selects all")
	check_true(UnlockAhead.selected("l1_a", ["l1"]), "l1 selects l1_*")
	check_false(UnlockAhead.selected("l10_sky_temple_ruins", ["l1"]), "l1 does not select l10")
	check_true(UnlockAhead.selected("l10_sky_temple_ruins", ["l10"]), "l10 selects l10_*")
	check_true(UnlockAhead.selected("l3_c", ["l1", "l3"]), "list")
	check_true(UnlockAhead.selected("l3_c", ["l3_c"]), "full id")
