extends "res://tests/support/level_case.gd"
## BONUS and MUST tags (BI-36): in English and German at 1280x720 and 1920x1080 the end of the tag text keeps at least
## 8 screen pixels to the task title, in the HUD task rows and in the task rows of the intro card (the screen that
## lists tasks before and after play; the result screen itself shows no task rows). L6 has two bonus tasks.

const L6 := "res://scenes/levels/l6_mangrove_marsh.tscn"
const L6_DATA := "res://data/levels/l6_mangrove_marsh.json"
const INTRO := "res://scenes/ui/menus/intro_card.tscn"
const SIZES := [Vector2(1280, 720), Vector2(1920, 1080)]
const BASE_WIDTH := 1920.0
const MIN_GAP_PX := 8.0


static func _text_end(label: Label) -> float:
	var w := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size("font_size")).x
	return (label.get_global_transform() * Vector2(w, 0.0)).x


static func _text_start(label: Label) -> float:
	return (label.get_global_transform() * Vector2.ZERO).x


func test_hud_tag_keeps_a_gap_to_the_title() -> void:
	await open_level(L6)
	var hud := level.hud()
	var bonus_rows := 0
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		for view in SIZES:
			hud.set_layout_size(view)
			await frames(1)
			for node in hud.panel("TaskPanel").find_children("NameLabel", "Label", true, false):
				var title := node as Label
				var tag := title.get_parent().get_node("TagLabel") as Label
				var gap := _text_start(title) - _text_end(tag)
				check(gap >= MIN_GAP_PX, "HUD %s %dx%d: '%s' %.1f px after '%s' (>= %.0f)" % [loc, view.x, view.y,
						title.text, gap, tag.text, MIN_GAP_PX])
				if tag.text == I18n.t("hud.optional"):
					bonus_rows += 1
	check_eq(bonus_rows, 8, "two bonus rows checked per locale and size")
	I18n.set_locale("en")


func test_intro_card_tag_keeps_a_gap_to_the_title() -> void:
	var tasks: Array = JSON.parse_string(FileAccess.get_file_as_string(L6_DATA))["tasks"]
	var card: MenuScreen = (load(INTRO) as PackedScene).instantiate()
	add_node(card)
	await frames(1)
	card.call("clear_tasks")
	for task in tasks:
		card.call("add_task_row", HudModel.task_title_key(task), bool(task.get("required", false)))
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		await frames(1)
		for row in card.get("task_rows"):
			var marker := (row as Node).get_child(1) as Label
			var title := (row as Node).get_child(2) as Label
			var base_gap := _text_start(title) - _text_end(marker)
			for view in SIZES:
				var gap: float = base_gap * float(view.x) / BASE_WIDTH
				check(gap >= MIN_GAP_PX, "intro %s %dx%d: '%s' %.1f px after '%s' (>= %.0f)" % [loc, view.x, view.y,
						title.text, gap, marker.text, MIN_GAP_PX])
	I18n.set_locale("en")
	check(tasks.size() == 5, "all L6 tasks listed")
	card.queue_free()
