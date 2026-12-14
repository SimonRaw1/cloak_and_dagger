class_name Stash
extends RefCounted
## Crafting components you own. Kept between runs (saved to save_path as
## soon as you pick something up, so dying or quitting never loses any).
## `run` counts what was picked up this run, for the game over screen.

static var save_path := "user://stash.cfg"
static var counts := {}
static var run := {}
static var _loaded := false


static func load_stash() -> void:
	counts.clear()
	var cf := ConfigFile.new()
	if cf.load(save_path) == OK:
		for id in cf.get_section_keys("components") if cf.has_section("components") else []:
			counts[id] = int(cf.get_value("components", id, 0))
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
	var cf := ConfigFile.new()
	for k in counts:
		cf.set_value("components", k, counts[k])
	cf.save(save_path)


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
