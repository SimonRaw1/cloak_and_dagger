class_name Stash
extends RefCounted
## Crafting components you own. Kept between runs (saved to save_path as
## soon as you pick something up, so dying or quitting never loses any).
## `run` counts what was picked up this run, for the game over screen.
## Also the levels of the upgrades crafted at the Camp (GameData.RECIPES).

static var save_path := "user://stash.cfg"
static var counts := {}
static var run := {}
static var crafted := {}  # recipe id -> level crafted
static var _loaded := false


static func load_stash() -> void:
	counts.clear()
	crafted.clear()
	var cf := ConfigFile.new()
	if cf.load(save_path) == OK:
		for id in cf.get_section_keys("components") if cf.has_section("components") else []:
			counts[id] = int(cf.get_value("components", id, 0))
		for id in cf.get_section_keys("crafted") if cf.has_section("crafted") else []:
			if GameData.RECIPES.has(id):
				crafted[id] = mini(int(cf.get_value("crafted", id, 0)), GameData.RECIPES[id]["costs"].size())
	_loaded = true


static func start_run() -> void:
	if not _loaded:
		load_stash()
	run.clear()


static func add(id: String, amount: int) -> void:
	if not _loaded:
		load_stash()
	counts[id] = int(counts.get(id, 0)) + amount
	run[id] = int(run.get(id, 0)) + amount
	save()


static func save() -> void:
	var cf := ConfigFile.new()
	for k in counts:
		cf.set_value("components", k, counts[k])
	for k in crafted:
		cf.set_value("crafted", k, crafted[k])
	cf.save(save_path)


# ------------------------------------------------------------- crafting --

static func level(id: String) -> int:
	if not _loaded:
		load_stash()
	return int(crafted.get(id, 0))


static func max_level(id: String) -> int:
	return GameData.RECIPES[id]["costs"].size()


## What the next level costs ({} once it's at its top level).
static func next_cost(id: String) -> Dictionary:
	var lv := level(id)
	return {} if lv >= max_level(id) else GameData.RECIPES[id]["costs"][lv]


static func can_craft(id: String) -> bool:
	var cost := next_cost(id)
	if cost.is_empty():
		return false
	for c in cost:
		if int(counts.get(c, 0)) < int(cost[c]):
			return false
	return true


## Crafts the next level: uses up its components. False if you can't.
static func craft(id: String) -> bool:
	if not can_craft(id):
		return false
	var cost := next_cost(id)
	for c in cost:
		counts[c] = int(counts[c]) - int(cost[c])
	crafted[id] = level(id) + 1
	save()
	return true


## What undoing the last level gives back: its components, minus half of
## each (rounded down). 1 of something always comes back; of 2 you lose 1.
static func undo_refund(id: String) -> Dictionary:
	var lv := level(id)
	if lv <= 0:
		return {}
	var cost: Dictionary = GameData.RECIPES[id]["costs"][lv - 1]
	var back := {}
	for c in cost:
		back[c] = int(cost[c]) - int(cost[c]) / 2
	return back


## Takes the last level off and gives back undo_refund's components.
static func undo(id: String) -> bool:
	if level(id) <= 0:
		return false
	var back := undo_refund(id)
	for c in back:
		counts[c] = int(counts.get(c, 0)) + int(back[c])
	crafted[id] = level(id) - 1
	if crafted[id] == 0:
		crafted.erase(id)
	save()
	return true


## The total of one stat from every crafted upgrade (e.g. "hp" -> 30.0).
static func craft_total(stat: String) -> float:
	if not _loaded:
		load_stash()
	var t := 0.0
	for id in crafted:
		var r: Dictionary = GameData.RECIPES[id]
		if r["stat"] == stat:
			for i in int(crafted[id]):
				t += float(r["per"][i])
	return t


## "3 Twig, 1 Glass Shard" for what was picked up this run.
static func run_text() -> String:
	var parts := []
	for id in GameData.COMPONENTS:
		if run.has(id):
			parts.append("%d %s" % [run[id], GameData.COMPONENTS[id]["name"]])
	var lines := []
	for i in range(0, parts.size(), 4):  # four to a line, so it never gets too wide
		lines.append(", ".join(parts.slice(i, i + 4)))
	return "\n".join(lines)


## Testing: throws away every component and every crafted upgrade, and saves.
static func reset_all() -> void:
	counts.clear()
	crafted.clear()
	run.clear()
	_loaded = true
	save()
