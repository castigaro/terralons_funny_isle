extends "res://tests/support/level_case.gd"
## Every entry of data/art/zone_props.json (QA-7) names a zone marker of its level and puts a prop or a fence inside
## the marker's frame.


func test_every_zone_prop_is_drawn_inside_its_zone_frame() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ZoneMarker.PROPS_FILE))
	var levels: Dictionary = data["levels"]
	var campaign: Campaign = Campaign.load_file("res://data/campaign.json")["campaign"]
	for level_name: String in levels:
		await open_level(String(campaign.entry(level_name)["scene"]))
		var markers := {}
		for node in level.find_children("*", "Node2D", true, false):
			if node is ZoneMarker:
				markers[(node as ZoneMarker).zone_id] = node
		for zone: String in levels[level_name]:
			var marker := markers.get(zone) as ZoneMarker
			check(marker != null, "%s: zone marker of %s" % [level_name, zone])
			if marker == null:
				continue
			var frame := marker.marker_rect()
			var decor := marker.get_children().filter(func(c: Node) -> bool: return c.name.begins_with("Decor"))
			var expected := 4 if String(levels[level_name][zone]) == "fence" else 1
			check(decor.size() == expected, "%s/%s: %d decor nodes, expected %d" % [level_name, zone, decor.size(), expected])
			for node: Sprite2D in decor:
				check(node.texture != null, "%s/%s: %s has a texture" % [level_name, zone, node.name])
				var centre := node.global_position if node.centered else node.global_position + node.get_rect().size * node.global_scale / 2.0
				check(frame.has_point(centre), "%s/%s: %s lies inside the frame" % [level_name, zone, node.name])
		level.queue_free()
		await frames(1)
