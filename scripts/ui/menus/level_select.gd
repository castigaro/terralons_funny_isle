extends MenuScreen
## Level select: one tile per campaign level with number, title and on its right best stars above the best time (won
## levels) or "Not won yet", a lock above "Locked"
## (not unlocked yet; the tile stays focusable but starts nothing) or "Coming soon" (scene not built yet). The tiles
## fill a grid of tile_columns columns column by column (levels 1–5 left, 6–10 right for ten levels), so every level
## fits on one screen without scrolling. Arrow keys move within a column and across to the same row; Tab follows the
## level order. Initial focus is the first unlocked level that is not won yet. Esc goes back.

signal level_chosen(level_id: String)
signal back_pressed

const ICON_BACK := "res://assets/ui/ui-pack/PNG/Yellow/Default/arrow_basic_w.png"
const ICON_LOCKED := "res://assets/ui/ui-pack/PNG/Yellow/Default/icon_cross.png"
const STAR_FULL := "res://assets/ui/ui-pack/PNG/Yellow/Default/star.png"
const STAR_EMPTY := "res://assets/ui/ui-pack/PNG/Yellow/Default/star_outline.png"

var back_button: Button
## level id -> {button, state: "open"|"locked"|"soon", note: Label}
var tiles := {}
var _row: GridContainer
var _note_left := 0.0
var _flashing: Label
## Level ids per column, top to bottom.
var _grid: Array = []


func _build() -> void:
	var box := make_panel()
	box.add_child(make_label("menu.level_select.title", {}, MenuTheme.VARIATION_HEADING))
	_row = GridContainer.new()
	_row.name = "Tiles"
	_row.columns = maxi(int(cfg.get("tile_columns", 1)), 1)
	_row.add_theme_constant_override("v_separation", int(cfg.get("tile_separation", 0)))
	_row.add_theme_constant_override("h_separation", int(cfg.get("tile_column_gap", 0)))
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_row)
	back_button = make_button("menu.back", ICON_BACK)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(back_pressed.emit)
	box.add_child(back_button)
	rebuild()


## Builds the tiles from the Progress autoload (campaign order, unlocks and best values).
func rebuild() -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_texts = _texts.filter(_is_live_text)
	tiles.clear()
	var campaign: Campaign = Progress.campaign()
	var model: ProgressModel = Progress.model()
	var ids: Array = campaign.ids()
	var columns := _row.columns
	var rows := ceili(float(ids.size()) / float(columns))
	_grid.clear()
	for c in columns:
		_grid.append(ids.slice(c * rows, mini((c + 1) * rows, ids.size())))
	for r in rows:
		for c in columns:
			var column: Array = _grid[c]
			if r < column.size():
				_row.add_child(_make_tile(campaign.entry(column[r]), _state_of(campaign, model, column[r]), model))
			else:
				var gap := Control.new()
				gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_row.add_child(gap)
	_wire_focus(ids)
	_first_focus = null
	var target := model.first_open_id()
	if tiles.has(target):
		_first_focus = tiles[target]["button"]
	elif not tiles.is_empty():
		_first_focus = tiles[campaign.first_id()]["button"]
	else:
		_first_focus = back_button


func _state_of(campaign: Campaign, model: ProgressModel, level_id: String) -> String:
	if not campaign.entry(level_id)["available"]:
		return "soon"
	if not model.is_unlocked(level_id):
		return "locked"
	return "open"


## Explicit focus neighbours: up/down within a column (the bottom tile leads to Back), left/right to the same row of
## the other column (or stay), Tab and Shift+Tab in level order, then Back. Back's up neighbour is the bottom tile of
## the column focused last.
func _wire_focus(ids: Array) -> void:
	for c in _grid.size():
		var column: Array = _grid[c]
		for r in column.size():
			var tile: Button = tiles[column[r]]["button"]
			tile.focus_neighbor_top = tile.get_path_to(_tile_at(c, r - 1, tile))
			tile.focus_neighbor_bottom = tile.get_path_to(_tile_at(c, r + 1, back_button))
			tile.focus_neighbor_left = tile.get_path_to(_tile_at(c - 1, r, tile))
			tile.focus_neighbor_right = tile.get_path_to(_tile_at(c + 1, r, tile))
			tile.focus_entered.connect(_on_tile_focused.bind(c))
	for i in ids.size():
		var tile: Button = tiles[ids[i]]["button"]
		var next: Control = tiles[ids[i + 1]]["button"] if i + 1 < ids.size() else back_button
		tile.focus_next = tile.get_path_to(next)
		next.focus_previous = next.get_path_to(tile)
	back_button.focus_neighbor_left = back_button.get_path_to(back_button)
	back_button.focus_neighbor_right = back_button.get_path_to(back_button)
	back_button.focus_neighbor_bottom = back_button.get_path_to(back_button)
	if not ids.is_empty():
		back_button.focus_next = back_button.get_path_to(tiles[ids[0]]["button"])
		tiles[ids[0]]["button"].focus_previous = tiles[ids[0]]["button"].get_path_to(back_button)
	_on_tile_focused(0)


func _tile_at(column: int, row: int, fallback: Control) -> Control:
	if column < 0 or column >= _grid.size():
		return fallback
	var ids: Array = _grid[column]
	if row < 0 or row >= ids.size():
		return fallback
	return tiles[ids[row]]["button"]


func _on_tile_focused(column: int) -> void:
	if column >= _grid.size() or (_grid[column] as Array).is_empty():
		return
	var bottom: Button = tiles[(_grid[column] as Array).back()]["button"]
	back_button.focus_neighbor_top = back_button.get_path_to(bottom)


func _is_live_text(entry: Array) -> bool:
	var node: Variant = entry[0]
	return is_instance_valid(node) and (node as Node).is_inside_tree()


func _make_tile(entry: Dictionary, state: String, model: ProgressModel) -> Button:
	var level_id := String(entry["id"])
	var tile := Button.new()
	tile.name = "Tile_" + level_id
	tile.theme_type_variation = MenuTheme.VARIATION_TILE
	tile.focus_mode = Control.FOCUS_ALL
	tile.custom_minimum_size = Vector2(float(cfg.get("tile_width", 0)), float(cfg.get("tile_height", 0)))
	wire_button(tile)
	tile.pressed.connect(_on_tile_pressed.bind(level_id))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad := int(cfg.get("tile_padding", 0))
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, pad)
	tile.add_child(margin)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(row)
	var number := Label.new()
	number.theme_type_variation = MenuTheme.VARIATION_ACCENT
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.custom_minimum_size.x = float(cfg.get("tile_number_width", 0))
	number.text = str(entry["number"])
	row.add_child(number)
	var title := Label.new()
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if String(entry["title_key"]) != "":
		bind_text(title, String(entry["title_key"]))
	else:
		bind_text(title, "menu.level_number", {"n": entry["number"]})
	row.add_child(title)
	var side := VBoxContainer.new()
	side.name = "Side"
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.custom_minimum_size.x = float(cfg.get("tile_note_width", 0))
	side.add_theme_constant_override("separation", 0)
	row.add_child(side)
	var note := Label.new()
	note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if state == "open":
		side.add_child(_star_row(model.best_stars(level_id)))
		if model.is_won(level_id) and model.best_time(level_id) > 0.0:
			bind_text(note, "menu.best_time", {"time": FlowRules.format_time(model.best_time(level_id))})
		else:
			bind_text(note, "menu.new_level")
	else:
		var icon := TextureRect.new()
		icon.name = "Locked"
		icon.texture = load(ICON_LOCKED)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.custom_minimum_size = Vector2(float(cfg.get("star_px", 0)) * float(Stars.MAX_STARS),
				float(cfg.get("star_px", 0)))
		icon.size_flags_horizontal = Control.SIZE_SHRINK_END
		side.add_child(icon)
		bind_text(note, "menu.locked" if state == "locked" else "menu.coming_soon")
		tile.modulate.a = float(cfg.get("locked_alpha", 1.0))
	side.add_child(note)
	_ignore_mouse(margin)
	tiles[level_id] = {"button": tile, "state": state, "note": note, "title": title,
			"stars": model.best_stars(level_id) if state == "open" else -1}
	_apply_tooltip(tiles[level_id])
	return tile


## The star count as words on the tile tooltip (the accessible name surface of a button), open tiles only.
func _apply_tooltip(tile: Dictionary) -> void:
	if int(tile["stars"]) >= 0:
		(tile["button"] as Button).tooltip_text = I18n.t("menu.stars_a11y", {"n": tile["stars"], "max": Stars.MAX_STARS})


func refresh_texts() -> void:
	super.refresh_texts()
	for level_id in tiles:
		_apply_tooltip(tiles[level_id])


func _star_row(count: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Stars"
	row.alignment = BoxContainer.ALIGNMENT_END
	var px := float(cfg.get("star_px", 0))
	for i in Stars.MAX_STARS:
		var star := TextureRect.new()
		star.name = "Star%d" % i
		star.texture = load(STAR_FULL if i < count else STAR_EMPTY)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.custom_minimum_size = Vector2(px, px)
		row.add_child(star)
	return row


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)


func _on_tile_pressed(level_id: String) -> void:
	var tile: Dictionary = tiles.get(level_id, {})
	if tile.is_empty():
		return
	if tile["state"] == "open":
		level_chosen.emit(level_id)
		return
	_flash(tile["note"])


## Pulses the Locked/Coming soon note so a press on a closed tile visibly does nothing.
func _flash(note: Label) -> void:
	_flashing = note
	_note_left = float(cfg.get("locked_label_s", 0))
	note.modulate = ArtPalette.color("ui_accent")


func _tick(delta: float) -> void:
	if _flashing == null:
		return
	_note_left -= delta
	if _note_left <= 0.0:
		if is_instance_valid(_flashing):
			_flashing.modulate = Color.WHITE
		_flashing = null


func is_flashing() -> bool:
	return _flashing != null


func tile_button(level_id: String) -> Button:
	return tiles[level_id]["button"] if tiles.has(level_id) else null


func tile_state(level_id: String) -> String:
	return String(tiles[level_id]["state"]) if tiles.has(level_id) else ""


## Level ids per grid column, top to bottom (tests).
func tile_grid() -> Array:
	return _grid.duplicate(true)


func handle_input(event: InputEvent) -> bool:
	if is_back(event):
		back_pressed.emit()
		return true
	return false


func overflow_sample() -> void:
	rebuild()
