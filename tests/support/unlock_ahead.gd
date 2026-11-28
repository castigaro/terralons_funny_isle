extends RefCounted
## Pure campaign helpers of the windowed test tools (no autoloads, so a -s script can load it): which wins open a
## level built ahead of an earlier one, and which levels a --levels filter selects.


## Ids before level_id, in campaign order, whose win is still needed to open their successor (unbuilt ones
## included); [] for the first or an unknown level. One snapshot is enough: a win of ids[i] only opens ids[i + 1].
static func wins_needed(ids: Array, level_id: String, is_unlocked: Callable) -> Array:
	var out: Array = []
	for i in maxi(ids.find(level_id), 0):
		if not bool(is_unlocked.call(ids[i + 1])):
			out.append(ids[i])
	return out


## True when the --levels prefixes select id: an empty list selects all, a prefix matches the id or "<prefix>_…",
## so "l1" selects l1_* but not l10_*.
static func selected(id: String, only: Array) -> bool:
	return only.is_empty() or only.any(func(o): return id == String(o) or id.begins_with(String(o) + "_"))
