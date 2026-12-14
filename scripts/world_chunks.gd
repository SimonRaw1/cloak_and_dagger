class_name WorldChunks
extends Node2D
## Builds the parts of the world near you and removes them again once you
## are far away, so a huge map stays fast. The world is cut into square
## chunks (MapLayout.CHUNK px). Campfires and chests are kept as records for
## the whole map; their nodes only exist while their chunk is built, and the
## records remember what happened to them (fuel left, seen, picked up).

const LOAD_RANGE := 1  # chunks each way round yours that are always built
const KEEP_RANGE := 2  # chunks further away than this are removed

var main: Node
var fires_at := {}    # chunk -> Array of {"pos", "fuel", "max", "node"}
var chests_at := {}   # chunk -> Array of {"pos", "luck", "seen", "taken", "node", "chunk"}
var seen_chests: Array = []  # chest records seen in light and not picked up (for the minimap)
## Debris and the components beside it, made the first time a chunk is built
## (so the whole map never has to be filled in at once), then remembered.
var debris_at := {}   # chunk -> Array of {"pos", "kind", "seed", "loot": [component records]}
var seen_rare: Array = []  # rare component records seen in light and not picked up (for the minimap)
var built := {}       # chunk -> Array of nodes made for it
var waiting: Array = []
var pending: Array = []  # [parent, node] not added yet: added a few at a time so nothing stutters
var dying: Array = []    # nodes of removed chunks, freed a few at a time
var paint_jobs: Array = []  # [task id, image, ChunkGround] being painted on a worker thread
## Scenery pieces added per frame. Drawing a piece the first time is slow,
## so a chunk appears over a few frames (well before you can see it).
const ADD_PER_FRAME := 4
const FREE_PER_FRAME := 25
var last_chunk := Vector2i(-99999, -99999)


## Scenery still waiting to be added isn't in the scene, so free it here.
func _exit_tree() -> void:
	for job in paint_jobs:
		WorkerThreadPool.wait_for_task_completion(job[0])
	paint_jobs.clear()
	for pn in pending:
		if is_instance_valid(pn[1]) and not pn[1].is_inside_tree():
			pn[1].free()
	pending.clear()


static func chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - MapLayout.origin.x) / MapLayout.CHUNK), floori((p.y - MapLayout.origin.y) / MapLayout.CHUNK))


func _chunk_count() -> int:
	return int(ceil(float(MapLayout.n) / MapLayout.CHUNK_TILES))


# ------------------------------------------------------- campfires, chests --

## Scatters campfires and chests over the whole map, by each area's density
## (GameData.AREAS). Every open tile rolls for them, so bigger areas get more.
func populate(rng: RandomNumberGenerator) -> void:
	_add_fire(Vector2.ZERO, GameData.WORLD_FIRE_FUEL_MAX)  # the fire you start beside
	var per_tile := MapLayout.TILE * MapLayout.TILE / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	var n := MapLayout.n
	var chest_spots := []
	for ty in n:
		for tx in n:
			var i := ty * n + tx
			if MapLayout.terrain[i] != MapLayout.OPEN:
				continue
			var a: Dictionary = GameData.AREAS[MapLayout.area[i]]
			var corner := MapLayout.origin + Vector2(tx, ty) * MapLayout.TILE
			if rng.randf() < float(a["fires"]) * per_tile:
				var p := corner + Vector2(rng.randf_range(30, 226), rng.randf_range(30, 226))
				if MapLayout.is_open(p, 90.0) and _near(fires_at, p, GameData.WORLD_FIRE_SPACING) == null:
					_add_fire(p, rng.randf_range(GameData.WORLD_FIRE_FUEL_MIN, GameData.WORLD_FIRE_FUEL_MAX))
			if rng.randf() < float(a["chests"]) * per_tile:
				chest_spots.append([corner + Vector2(rng.randf_range(30, 226), rng.randf_range(30, 226)), float(a["luck"])])
	# Chests go in after the fires so they can keep out of campfire light
	for spot in chest_spots:
		var p: Vector2 = spot[0]
		if p.length() < GameData.CHEST_MIN_SPACING or not MapLayout.is_open(p, 60.0):
			continue
		if _near(chests_at, p, GameData.CHEST_MIN_SPACING) != null or _near(fires_at, p, 350.0) != null:
			continue
		add_chest(p, spot[1])


func _add_fire(p: Vector2, fuel: float) -> void:
	var k := chunk_of(p)
	if not fires_at.has(k):
		fires_at[k] = []
	fires_at[k].append({"pos": p, "fuel": fuel, "max": fuel, "node": null})


## A chest on the map (also used for chests that monsters drop).
func add_chest(p: Vector2, luck: float) -> Dictionary:
	var k := chunk_of(p)
	if not chests_at.has(k):
		chests_at[k] = []
	var rec := {"pos": p, "luck": luck, "seen": false, "taken": false, "node": null, "chunk": k}
	chests_at[k].append(rec)
	if built.has(k):
		_spawn_chest(rec)
	return rec


## The record within r of p in one of these tables, or null.
func _near(table: Dictionary, p: Vector2, r: float):
	var c := chunk_of(p)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for rec in table.get(c + Vector2i(dx, dy), []):
				if rec["pos"].distance_to(p) < r:
					return rec
	return null


func mark_seen(rec: Dictionary) -> void:
	if not rec["seen"]:
		rec["seen"] = true
		seen_chests.append(rec)


func mark_taken(rec: Dictionary) -> void:
	rec["taken"] = true
	rec["node"] = null
	seen_chests.erase(rec)


func _spawn_chest(rec: Dictionary) -> void:
	var pk := Pickup.new()
	pk.main = main
	pk.kind = "item"
	pk.position = rec["pos"]
	pk.record = rec
	pk.luck = rec["luck"]
	pk.seen = rec["seen"]
	main.ground_fx.add_child(pk)
	main.pickups.append(pk)
	rec["node"] = pk


# ------------------------------------------------- debris, components --

## Places a chunk's debris, by each area's counts (GameData.DEBRIS), with the
## components lying beside each piece. Seeded by the chunk, so it's the same
## whenever it's made.
func _make_debris(k: Vector2i) -> void:
	var list := []
	debris_at[k] = list
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([MapLayout.world_seed, k.x, k.y, "debris"])
	var per_tile := MapLayout.TILE * MapLayout.TILE / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	var t0 := k * MapLayout.CHUNK_TILES
	for ty in range(t0.y, t0.y + MapLayout.CHUNK_TILES):
		for tx in range(t0.x, t0.x + MapLayout.CHUNK_TILES):
			if MapLayout.terrain_at_tile(tx, ty) != MapLayout.OPEN:
				continue
			var a := MapLayout.area[ty * MapLayout.n + tx]
			var corner := MapLayout.origin + Vector2(tx, ty) * MapLayout.TILE
			for kind in GameData.DEBRIS:
				var d: Dictionary = GameData.DEBRIS[kind]
				if rng.randf() >= float(d["count"][a]) * per_tile:
					continue
				var p := corner + Vector2(rng.randf_range(40, 216), rng.randf_range(40, 216))
				if not MapLayout.is_open(p, 45.0) or p.length() < 260.0:
					continue
				if _near(fires_at, p, float(d.get("dark", 160.0))) != null:
					continue
				var crowded := false
				for o in list:
					if o["pos"].distance_to(p) < 110.0:
						crowded = true
						break
				if crowded:
					continue
				var rec := {"pos": p, "kind": kind, "seed": rng.randi() % 100000, "loot": []}
				for l in d["loot"]:
					if rng.randf() >= float(l[1]):
						continue
					for i in rng.randi_range(int(l[2]), int(l[3])):
						var lp := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(28.0, 55.0)
						if MapLayout.is_open(lp, 8.0):
							rec["loot"].append({"pos": lp, "id": l[0], "seen": false, "taken": false, "node": null})
				list.append(rec)


func mark_seen_comp(rec: Dictionary) -> void:
	if not rec["seen"]:
		rec["seen"] = true
		seen_rare.append(rec)


func mark_comp_taken(rec: Dictionary) -> void:
	rec["taken"] = true
	rec["node"] = null
	seen_rare.erase(rec)


func _spawn_comp(rec: Dictionary) -> void:
	var pk := Pickup.new()
	pk.main = main
	pk.kind = "comp"
	pk.comp = rec["id"]
	pk.position = rec["pos"]
	pk.record = rec
	pk.seen = rec["seen"]
	main.ground_fx.add_child(pk)
	rec["node"] = pk


# ------------------------------------------------------ building chunks --

## Call every frame: builds chunks coming into range (one per frame, nearest
## first) and removes ones left far behind. `now` builds everything in range at once.
func update_around(p: Vector2, now := false) -> void:
	var c := chunk_of(p)
	if c != last_chunk:
		last_chunk = c
		var count := _chunk_count()
		for dy in range(-LOAD_RANGE, LOAD_RANGE + 1):
			for dx in range(-LOAD_RANGE, LOAD_RANGE + 1):
				var k := c + Vector2i(dx, dy)
				if k.x < 0 or k.y < 0 or k.x >= count or k.y >= count:
					continue
				if not built.has(k) and not waiting.has(k):
					waiting.append(k)
		waiting.sort_custom(func(a, b): return (a - c).length_squared() < (b - c).length_squared())
		for k in built.keys():
			if absi(k.x - c.x) > KEEP_RANGE or absi(k.y - c.y) > KEEP_RANGE:
				_remove(k)
	if not waiting.is_empty():
		_build(waiting.pop_front())
		while now and not waiting.is_empty():
			_build(waiting.pop_front())
	# Add the waiting scenery a few pieces at a time (drawing it the first time is the slow part)
	# Ground colours painted on a worker thread: show them once they're done
	for i in range(paint_jobs.size() - 1, -1, -1):
		var job: Array = paint_jobs[i]
		if now or WorkerThreadPool.is_task_completed(job[0]):
			WorkerThreadPool.wait_for_task_completion(job[0])
			paint_jobs.remove_at(i)
			if is_instance_valid(job[2]):
				job[2].tex = ImageTexture.create_from_image(job[1])
				job[2].queue_redraw()
	var added := 0
	while not pending.is_empty() and (now or added < ADD_PER_FRAME):
		var pn: Array = pending.pop_front()
		if is_instance_valid(pn[1]):
			pn[0].add_child(pn[1])
			added += 1
	for i in mini(FREE_PER_FRAME, dying.size()):
		var node = dying.pop_back()
		if is_instance_valid(node):
			node.queue_free()


func _remove(k: Vector2i) -> void:
	for node in built[k]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				dying.append(node)
			else:
				node.free()
	built.erase(k)
	for rec in fires_at.get(k, []):
		var f = rec["node"]
		if f != null and is_instance_valid(f):
			rec["fuel"] = f.fuel
			main.fires.erase(f)
			f.queue_free()
		rec["node"] = null
	for rec in chests_at.get(k, []):
		var pk = rec["node"]
		if pk != null and is_instance_valid(pk):
			main.pickups.erase(pk)
			pk.queue_free()
		rec["node"] = null
	for drec in debris_at.get(k, []):
		for rec in drec["loot"]:
			var pk = rec["node"]
			if pk != null and is_instance_valid(pk):
				pk.queue_free()
			rec["node"] = null


func _build(k: Vector2i) -> void:
	var nodes := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([MapLayout.world_seed, k.x, k.y])
	var t0 := k * MapLayout.CHUNK_TILES
	var base := MapLayout.origin + Vector2(t0) * MapLayout.TILE

	var g := ChunkGround.new()
	g.first_tile = t0
	var px_n := int(MapLayout.CHUNK / ChunkGround.PX)
	var img := Image.create(px_n + 2, px_n + 2, false, Image.FORMAT_RGBA8)
	paint_jobs.append([WorkerThreadPool.add_task(ChunkGround.paint.bind(img, t0)), img, g])
	g.position = base
	g.z_index = -9
	pending.append([self, g])
	nodes.append(g)

	# Grass, twigs and pebbles on the land
	var per := int(MapLayout.CHUNK / GroundChunk.SIZE)
	for sy in per:
		for sx in per:
			var sp := base + Vector2(sx, sy) * GroundChunk.SIZE
			var mid := MapLayout.tile_of(sp + Vector2.ONE * GroundChunk.SIZE * 0.5)
			var tt := MapLayout.terrain_at_tile(mid.x, mid.y)
			var sc := GroundChunk.new()
			sc.chunk_seed = rng.randi()
			if tt == MapLayout.WATER:
				continue
			sc.position = sp
			sc.z_index = -9
			pending.append([self, sc])
			nodes.append(sc)

	# Whatever blocks each tile, drawn as rows of trees, rocks or walls
	for ty in range(t0.y, t0.y + MapLayout.CHUNK_TILES):
		for tx in range(t0.x, t0.x + MapLayout.CHUNK_TILES):
			var tt := MapLayout.terrain_at_tile(tx, ty)
			if tt == MapLayout.OPEN or tt == MapLayout.WATER:
				if tt == MapLayout.OPEN and rng.randf() < 0.1:
					# A lone dead tree or stone on open ground (you can walk past these)
					var p := MapLayout.tile_rect(tx, ty).get_center() + Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
					if _near(fires_at, p, 170.0) == null:
						var tr := DarkTree.new()
						tr.kind = 1 if rng.randf() < 0.7 else 2
						tr.tree_seed = rng.randi() % 100000
						tr.size = rng.randf_range(0.6, 0.95)
						tr.position = p
						pending.append([main.world, tr])
						nodes.append(tr)
				continue
			nodes.append_array(_tile_rows(tx, ty, tt, rng))

	for rec in fires_at.get(k, []):
		var f: Campfire = main.add_world_fire(rec["pos"], rec["fuel"], rec["max"])
		rec["node"] = f
	for rec in chests_at.get(k, []):
		if not rec["taken"]:
			_spawn_chest(rec)
	if not debris_at.has(k):
		_make_debris(k)
	for drec in debris_at[k]:
		var db := Debris.new()
		db.kind = drec["kind"]
		db.dseed = drec["seed"]
		db.position = drec["pos"]
		pending.append([main.world, db])
		nodes.append(db)
		for rec in drec["loot"]:
			if not rec["taken"]:
				_spawn_comp(rec)
	built[k] = nodes


## One blocked tile: a few rows of trees (or rocks, walls), each row one node.
func _tile_rows(tx: int, ty: int, tt: int, rng: RandomNumberGenerator) -> Array:
	var out := []
	var r := MapLayout.tile_rect(tx, ty)
	var step := 52.0
	var rows := 4
	match tt:
		MapLayout.DEAD: step = 62.0
		MapLayout.ROCKS: step = 46.0
		MapLayout.RUIN:
			step = 66.0
			rows = 3
		MapLayout.CLIFF: step = 56.0
	for row in rows:
		var y := r.size.y * (row + 1) / rows - 8.0
		var items := []
		var x := 14.0 + rng.randf_range(0.0, step * 0.5)
		while x < r.size.x - 10.0:
			var kind := 0
			var size := 1.0
			match tt:
				MapLayout.FOREST:
					kind = 0 if rng.randf() < 0.88 else 1
					size = rng.randf_range(1.0, 1.45)
				MapLayout.DEAD:
					kind = 1
					size = rng.randf_range(0.9, 1.3)
				MapLayout.ROCKS:
					kind = 2 if rng.randf() < 0.85 else 1
					size = rng.randf_range(1.0, 1.7)
				MapLayout.RUIN:
					kind = 3 if rng.randf() < 0.8 else 2
					size = rng.randf_range(0.9, 1.25)
				MapLayout.CLIFF:
					kind = 2
					size = rng.randf_range(1.3, 1.9)
			items.append([Vector2(x + rng.randf_range(-8, 8), rng.randf_range(-10, 6)), kind, rng.randi() % 100000, size])
			x += step * rng.randf_range(0.85, 1.15)
		var node := DarkTree.new()
		node.items = items
		node.position = r.position + Vector2(0, y)
		pending.append([main.world, node])
		out.append(node)
	return out


## The flat ground of one chunk. Its colours (areas, the dark ground under
## obstacles, cliffs, water) come from a small picture, PX px per pixel,
## worked out on a background thread (paint) and shown smoothed, so the
## edges between areas are soft and uneven rather than square. Waves and the
## cliff's drop are drawn over it.
class ChunkGround:
	extends Node2D
	const PX := 32.0
	var first_tile := Vector2i.ZERO
	var tex: Texture2D

	## Fills `img` (one pixel more than the chunk all round, so neighbouring
	## chunks blend into each other without a seam). Runs on a worker thread:
	## it only reads the map.
	static func paint(img: Image, first: Vector2i) -> void:
		var per := int(MapLayout.CHUNK / PX)
		var base := Color(0.3, 0.27, 0.18, 0.0)
		for py in per + 2:
			for px in per + 2:
				# Pixel centre, in tiles
				var fx := first.x + (px - 1 + 0.5) * PX / MapLayout.TILE
				var fy := first.y + (py - 1 + 0.5) * PX / MapLayout.TILE
				var tt := MapLayout.terrain_at_tile(floori(fx), floori(fy))
				var c := base
				match tt:
					MapLayout.WATER: c = Color(0.07, 0.12, 0.17, 1.0)
					MapLayout.CLIFF: c = Color(0.27, 0.25, 0.22, 1.0)
					MapLayout.FOREST: c = Color(0.11, 0.12, 0.08, 1.0)
					MapLayout.DEAD: c = Color(0.14, 0.11, 0.08, 1.0)
					MapLayout.ROCKS: c = Color(0.2, 0.19, 0.17, 1.0)
					MapLayout.RUIN: c = Color(0.33, 0.32, 0.29, 1.0)
					_:
						var tint: Color = GameData.AREAS[int(MapLayout.area_f(fx, fy).x)]["tint"]
						if tint.a > 0.0:
							c = tint
				img.set_pixel(px, py, c)

	func _draw() -> void:
		var size := MapLayout.CHUNK
		if tex != null:
			var per := MapLayout.CHUNK / PX
			draw_texture_rect_region(tex, Rect2(0, 0, size, size), Rect2(1, 1, per, per))
		var tile := MapLayout.TILE
		for oy in MapLayout.CHUNK_TILES:
			for ox in MapLayout.CHUNK_TILES:
				var tx := first_tile.x + ox
				var ty := first_tile.y + oy
				var tt := MapLayout.terrain_at_tile(tx, ty)
				var rect := Rect2(Vector2(ox, oy) * tile, Vector2(tile, tile))
				if tt == MapLayout.WATER:
					var s := tx * 7919 + ty * 104729
					for w in 3:
						var p := rect.position + Vector2(40 + absf(Scribble.rnd(w, s)) * 170, 40 + w * 70)
						Scribble.stroke(self, p, p + Vector2(34, 0), s + w, 1.2, Color(0.2, 0.32, 0.4, 0.8))
				elif tt == MapLayout.CLIFF:
					# A dark drop on each side that faces the water
					var dirs := [[Vector2i(-1, 0), Vector2(0, 0), Vector2(0, tile)], [Vector2i(1, 0), Vector2(tile, 0), Vector2(tile, tile)],
						[Vector2i(0, -1), Vector2(0, 0), Vector2(tile, 0)], [Vector2i(0, 1), Vector2(0, tile), Vector2(tile, tile)]]
					for d in dirs:
						if MapLayout.terrain_at_tile(tx + d[0].x, ty + d[0].y) == MapLayout.WATER:
							var a: Vector2 = rect.position + d[1]
							var b: Vector2 = rect.position + d[2]
							var inward := Vector2(-d[0].x, -d[0].y) * 26.0
							draw_colored_polygon(PackedVector2Array([a, b, b + inward, a + inward]), Color(0.16, 0.15, 0.14))
							Scribble.stroke(self, a + inward, b + inward, tx * 31 + ty, 2.4, Scribble.INK, 3.0)
