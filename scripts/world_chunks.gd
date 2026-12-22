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
var beams_at := {}    # chunk -> Array of {"pos"}: moon beams (Moonlit rocks)
var chests_at := {}   # chunk -> Array of {"pos", "luck", "seen", "taken", "node", "chunk"}
var seen_chests: Array = []  # chest records seen in light and not picked up (for the minimap)
## Debris and the components beside it, made the first time a chunk is built
## (so the whole map never has to be filled in at once), then remembered.
var debris_at := {}   # chunk -> Array of {"pos", "kind", "seed", "loot": [component records]}
var debris_made := {}  # chunk -> true once its own debris has been placed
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
## How far populate() has got, 0 to 1, for the loading screen.
static var populate_progress := 0.0

func populate(rng: RandomNumberGenerator) -> void:
	populate_progress = 0.0
	_add_fire(Vector2.ZERO, GameData.WORLD_FIRE_FUEL_MAX)  # the fire you start beside
	var per_tile := MapLayout.TILE * MapLayout.TILE / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	var n := MapLayout.n
	var chest_spots := []
	for ty in n:
		populate_progress = 0.85 * float(ty) / float(n)
		for tx in n:
			var i := ty * n + tx
			if MapLayout.terrain[i] != MapLayout.OPEN:
				continue
			var a: Dictionary = GameData.AREAS[MapLayout.area[i]]
			var corner := MapLayout.origin + Vector2(tx, ty) * MapLayout.TILE
			if rng.randf() < float(a.get("beams", 0.0)) * per_tile:
				var bp := corner + Vector2(rng.randf_range(30, 226), rng.randf_range(30, 226))
				if MapLayout.is_open(bp, 60.0) and _near(beams_at, bp, GameData.MOONBEAM_SPACING) == null:
					var bk := chunk_of(bp)
					if not beams_at.has(bk):
						beams_at[bk] = []
					beams_at[bk].append({"pos": bp})
			# Each density square picks its own chest count in the area's range
			var sq := Vector2i(int(floor(corner.x / GameData.DENSITY_SQUARE)), int(floor(corner.y / GameData.DENSITY_SQUARE)))
			var pick := MapLayout._hash01(sq.x * 7919 + MapLayout.area[i] * 104729, sq.y * 6271 + 31)
			var chest_n: float = lerpf(float(a["chests"][0]), float(a["chests"][1]), pick)
			if rng.randf() < chest_n * per_tile:
				chest_spots.append([corner + Vector2(rng.randf_range(30, 226), rng.randf_range(30, 226)), float(a["luck"])])
	_place_fires(rng)
	_place_moonsilver(rng)
	_populate_sites(rng)
	populate_progress = 0.95
	# Chests go in after the fires so they can keep out of campfire light
	for spot in chest_spots:
		var p: Vector2 = spot[0]
		if p.length() < GameData.CHEST_MIN_SPACING or not MapLayout.is_open(p, 60.0):
			continue
		if _near(chests_at, p, GameData.CHEST_MIN_SPACING) != null or _near(fires_at, p, 350.0) != null:
			continue
		add_chest(p, spot[1])
	populate_progress = 1.0


## Moonsilver isn't lying on the ground in the Moonlit rocks: Marble
## Sentinels carry it. Every Moonlit rocks area (each separate patch of it)
## gets one Sentinel, and a 20% chance (GameData.MOONSILVER_SECOND_CHANCE)
## of a second. Each patrols its whole patch, keeping at least
## GameData.SENTINEL_EDGE_GAP px in from its edge, and always drops a
## Moonsilver when killed. Main spawns them (sentinel_homes).
var sentinel_homes: Array = []  # {"home": Vector2, "deep": Array of patrol points}
func _place_moonsilver(rng: RandomNumberGenerator) -> void:
	sentinel_homes.clear()
	var n := MapLayout.n
	# Which patch of Moonlit rocks each tile belongs to
	var patch := {}
	var count := 0
	for i in n * n:
		if MapLayout.area[i] != MOONLIT or patch.has(i):
			continue
		var stack := [i]
		patch[i] = count
		while not stack.is_empty():
			var j: int = stack.pop_back()
			var x := j % n
			var y := j / n
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nx: int = x + d[0]
				var ny: int = y + d[1]
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var o := ny * n + nx
				if MapLayout.area[o] == MOONLIT and not patch.has(o):
					patch[o] = count
					stack.append(o)
		count += 1
	# How many tiles in from its patch's edge each tile is (0 = on the edge)
	var depth := {}
	var queue: Array = []
	for i in patch:
		var x: int = i % n
		var y: int = i / n
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = x + d[0]
			var ny: int = y + d[1]
			if nx < 0 or ny < 0 or nx >= n or ny >= n or patch.get(ny * n + nx, -1) != patch[i]:
				depth[i] = 0
				queue.append(i)
				break
	var head := 0
	while head < queue.size():
		var j: int = queue[head]
		head += 1
		var x := j % n
		var y := j / n
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var o: int = (y + d[1]) * n + (x + d[0])
			if patch.has(o) and not depth.has(o):
				depth[o] = depth[j] + 1
				queue.append(o)
	# Open ground far enough in from the edge for a Sentinel to walk on.
	# A tile `k` in is about k * TILE + TILE / 2 px from the edge.
	var need := int(ceil((GameData.SENTINEL_EDGE_GAP - MapLayout.TILE * 0.5) / MapLayout.TILE))
	var deep := {}  # patch -> patrol points (a scrap of Moonlit rocks too thin to have any gets no Sentinel)
	for i in patch:
		if MapLayout.terrain[i] != MapLayout.OPEN:
			continue
		var id: int = patch[i]
		var c := MapLayout.origin + Vector2((i % n) + 0.5, (i / n) + 0.5) * MapLayout.TILE
		if depth[i] >= need:
			if not deep.has(id):
				deep[id] = []
			deep[id].append(c)
	for id in count:
		var pts: Array = deep.get(id, [])
		if pts.size() < GameData.SENTINEL_MIN_TILES:
			continue
		var want := 1 + (1 if rng.randf() < GameData.MOONSILVER_SECOND_CHANCE else 0)
		for b in want:
			sentinel_homes.append({"home": pts[rng.randi() % pts.size()], "deep": pts})


## What's at each old camp and ruin (GameData.SITES): debris, chests with
## the site's luck, sometimes a campfire.
func _populate_sites(rng: RandomNumberGenerator) -> void:
	for site in MapLayout.sites:
		var d: Dictionary = GameData.SITES[site["kind"]]
		var c: Vector2 = site["pos"]
		var reach: float = site["radius"] * 0.8
		var spot := func(margin: float) -> Variant:
			for i in 20:
				var p := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * reach
				if MapLayout.is_open(p, margin):
					return p
			return null
		if rng.randf() < float(d["fire"]):
			var fp = spot.call(90.0)
			if fp != null and _near(fires_at, fp, GameData.WORLD_FIRE_SPACING) == null:
				_add_fire(fp, rng.randf_range(GameData.WORLD_FIRE_FUEL_MIN, GameData.WORLD_FIRE_FUEL_MAX))
		for i in rng.randi_range(int(d["chests"][0]), int(d["chests"][1])):
			var cp = spot.call(40.0)
			if cp != null:
				add_chest(cp, float(d["luck"]))
		var kinds: Dictionary = d["debris"].duplicate()
		if rng.randf() < float(d["glint"]):
			kinds["glint"] = [1, 1]
		for kind in kinds:
			for i in rng.randi_range(int(kinds[kind][0]), int(kinds[kind][1])):
				var dp = spot.call(40.0)
				if dp != null:
					var k := chunk_of(dp)
					if not debris_at.has(k):
						debris_at[k] = []
					debris_at[k].append(_debris_record(dp, kind, rng))


## Campfires, spread evenly rather than dropped at random (random drops clump
## together and leave long empty stretches). Each area type lays its own grid
## over the map, sized so it gets its "fires" per density square: one fire in
## each grid square, at a random spot in the middle part of it, kept only if
## that spot is in this area. If the spot is blocked (a tree, rocks), nearby
## open ground in the same area is tried instead of giving up.
func _place_fires(rng: RandomNumberGenerator) -> void:
	var lo := MapLayout.origin
	var hi := MapLayout.origin + Vector2.ONE * MapLayout.n * MapLayout.TILE
	for ai in GameData.AREAS.size():
		var per: float = GameData.AREAS[ai]["fires"]
		if per <= 0.0:
			continue
		var s: float = GameData.DENSITY_SQUARE / sqrt(per)
		var off := Vector2(rng.randf() * s, rng.randf() * s)
		var y := lo.y - off.y
		while y < hi.y:
			var x := lo.x - off.x
			while x < hi.x:
				var p := Vector2(x + rng.randf_range(0.15, 0.85) * s, y + rng.randf_range(0.15, 0.85) * s)
				if _area_at(p) == ai:
					var spot = _open_near(p, ai, s * 0.3, rng)
					if spot != null and _near(fires_at, spot, GameData.WORLD_FIRE_SPACING) == null:
						_add_fire(spot, rng.randf_range(GameData.WORLD_FIRE_FUEL_MIN, GameData.WORLD_FIRE_FUEL_MAX))
				x += s
			y += s


## The area type at a point, or -1 off the map / on water or cliffs.
func _area_at(p: Vector2) -> int:
	var t := MapLayout.tile_of(p)
	var n := MapLayout.n
	if t.x < 0 or t.y < 0 or t.x >= n or t.y >= n:
		return -1
	var i := t.y * n + t.x
	if MapLayout.terrain[i] == MapLayout.WATER or MapLayout.terrain[i] == MapLayout.CLIFF:
		return -1
	return MapLayout.area[i]


## `p` if a campfire fits there, else the first of a few tries within
## `reach` of it that fits and is still in area `ai`; null if none do.
func _open_near(p: Vector2, ai: int, reach: float, rng: RandomNumberGenerator):
	for k in 24:
		var q := p if k == 0 else p + Vector2.from_angle(rng.randf() * TAU) * reach * sqrt(rng.randf())
		if MapLayout.is_open(q, 90.0) and _area_at(q) == ai:
			return q
	return null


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
	debris_made[k] = true
	if not debris_at.has(k):
		debris_at[k] = []
	var list: Array = debris_at[k]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([MapLayout.world_seed, k.x, k.y, "debris"])
	var per_tile := MapLayout.TILE * MapLayout.TILE / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	var t0 := k * MapLayout.CHUNK_TILES
	for ty in range(t0.y, t0.y + MapLayout.CHUNK_TILES):
		for tx in range(t0.x, t0.x + MapLayout.CHUNK_TILES):
			if MapLayout.terrain_at_tile(tx, ty) != MapLayout.OPEN or MapLayout.site_tiles.has(Vector2i(tx, ty)):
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
					if o["pos"].distance_to(p) < 130.0:
						crowded = true
						break
				if crowded:
					continue
				var rec := _debris_record(p, kind, rng)
				list.append(rec)


## One piece of debris, with the components lying beside it (if it has any).
func _debris_record(p: Vector2, kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var d: Dictionary = GameData.DEBRIS[kind]
	var rec := {"pos": p, "kind": kind, "seed": rng.randi() % 100000, "loot": []}
	if rng.randf() >= float(d.get("find", 1.0)):
		return rec
	for l in d["loot"]:
		if rng.randf() >= float(l[1]):
			continue
		for i in rng.randi_range(int(l[2]), int(l[3])):
			var lp := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 70.0)
			if MapLayout.is_open(lp, 8.0):
				rec["loot"].append({"pos": lp, "id": l[0], "seen": false, "taken": false, "node": null})
	return rec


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
	# The cells' terrain is worked out here (not on the worker thread, which only reads)
	var c0 := t0 * MapLayout.CELLS_PER_TILE - Vector2i(2, 2)
	var side := MapLayout.CHUNK_TILES * MapLayout.CELLS_PER_TILE + 4
	var cell_t := PackedByteArray()
	cell_t.resize(side * side)
	for cy in side:
		for cx in side:
			cell_t[cy * side + cx] = MapLayout.cell_at(c0.x + cx, c0.y + cy)
	g.cells = cell_t
	paint_jobs.append([WorkerThreadPool.add_task(ChunkGround.paint.bind(img, t0, cell_t)), img, g])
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

	# Whatever blocks each cell: a tree, rock or piece of wall per cell, a
	# row of cells (ROW_CELLS long) to a node so they sort by height
	var per_side := MapLayout.CHUNK_TILES * MapLayout.CELLS_PER_TILE
	var cc0 := t0 * MapLayout.CELLS_PER_TILE
	for cy in range(cc0.y, cc0.y + per_side):
		for sx in range(0, per_side, ROW_CELLS):
			var items := []
			for cx in range(cc0.x + sx, cc0.x + sx + ROW_CELLS):
				var v := MapLayout.cell_at(cx, cy)
				var tt := v & 15
				if tt == MapLayout.OPEN or tt == MapLayout.WATER:
					continue
				items.append(_cell_item(cx - cc0.x - sx, tt, (v & MapLayout.LONE) != 0, rng))
			if items.is_empty():
				continue
			var node := DarkTree.new()
			node.items = items
			node.position = MapLayout.cell_rect(cc0.x + sx, cy).position + Vector2(0, MapLayout.CELL - 10.0)
			pending.append([main.world, node])
			nodes.append(node)

	for rec in beams_at.get(k, []):
		var mb := Moonbeam.new()
		mb.main = main
		mb.position = rec["pos"]
		pending.append([main.world, mb])
		nodes.append(mb)
	# Twinkles of moonlight on the ground in the Moonlit rocks
	var sp := Moonbeam.Sparkles.new()
	for ty in range(t0.y, t0.y + MapLayout.CHUNK_TILES):
		for tx in range(t0.x, t0.x + MapLayout.CHUNK_TILES):
			if MapLayout.terrain_at_tile(tx, ty) == MapLayout.WATER or MapLayout.area[ty * MapLayout.n + tx] != MOONLIT:
				continue
			for i in 4:
				var lp := Vector2(tx - t0.x + rng.randf(), ty - t0.y + rng.randf()) * MapLayout.TILE
				sp.points.append([lp, rng.randf_range(0.6, 1.6), rng.randf() * TAU])
	if sp.points.is_empty():
		sp.free()
	else:
		sp.position = base
		sp.z_index = -8
		pending.append([self, sp])
		nodes.append(sp)
	for rec in fires_at.get(k, []):
		var f: Campfire = main.add_world_fire(rec["pos"], rec["fuel"], rec["max"])
		rec["node"] = f
	for rec in chests_at.get(k, []):
		if not rec["taken"]:
			_spawn_chest(rec)
	if not debris_made.has(k):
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


const ROW_CELLS := 8
const MOONLIT := 4  # index of Moonlit rocks in GameData.AREAS


## What's drawn for one blocked cell, x cells along its row: [offset, kind,
## seed, size] for DarkTree. Lone trees and rocks are drawn a bit bigger.
func _cell_item(x: int, tt: int, lone: bool, rng: RandomNumberGenerator) -> Array:
	var kind := 0
	var size := 1.0
	match tt:
		MapLayout.FOREST:
			kind = 0 if rng.randf() < 0.9 else 1
			size = rng.randf_range(1.05, 1.5)
		MapLayout.DEAD:
			kind = 1
			size = rng.randf_range(0.95, 1.35)
		MapLayout.ROCKS:
			kind = 2 if rng.randf() < 0.9 else 1
			size = rng.randf_range(1.1, 1.8)
		MapLayout.RUIN:
			kind = 3
			size = rng.randf_range(1.0, 1.2)
		MapLayout.CLIFF:
			kind = 2
			size = rng.randf_range(1.3, 1.9)
		MapLayout.MOON:
			kind = 4
			size = rng.randf_range(1.0, 1.6)
	if lone:
		size *= 1.15
	var jit := 4.0 if tt == MapLayout.RUIN else 12.0
	return [Vector2((x + 0.5) * MapLayout.CELL + rng.randf_range(-jit, jit), rng.randf_range(-jit, jit * 0.5)), kind, rng.randi() % 100000, size]


## The flat ground of one chunk. Its colours (areas, the dark ground under
## obstacles, cliffs, water) come from a small picture, PX px per pixel,
## worked out on a background thread (paint) and shown smoothed, so the
## edges between areas are soft and uneven rather than square. Waves and the
## cliff's drop are drawn over it.
class ChunkGround:
	extends Node2D
	const PX := 32.0
	const OBST_GROUND := {MapLayout.FOREST: Color(0.11, 0.12, 0.08, 1.0), MapLayout.DEAD: Color(0.14, 0.11, 0.08, 1.0),
		MapLayout.ROCKS: Color(0.2, 0.19, 0.17, 1.0), MapLayout.MOON: Color(0.12, 0.09, 0.18, 1.0), MapLayout.RUIN: Color(0.33, 0.32, 0.29, 1.0)}
	var first_tile := Vector2i.ZERO
	var tex: Texture2D
	var cells := PackedByteArray()  # the chunk's cells with two more all round (see _build)
	const FLOOR := Color(0.02, 0.02, 0.015, 0.6)  # the dark floor where you can't walk

	## Fills `img` (one pixel more than the chunk all round, so neighbouring
	## chunks blend into each other without a seam). Runs on a worker thread:
	## it only reads the map.
	static func paint(img: Image, first: Vector2i, cell_t: PackedByteArray) -> void:
		# cell_t: the chunk's cells with two more all round (for the blending)
		var side := MapLayout.CHUNK_TILES * MapLayout.CELLS_PER_TILE + 4
		var k := int(MapLayout.CELL / PX)
		var per := int(MapLayout.CHUNK / PX)
		var base := Color(0.3, 0.27, 0.18, 0.0)
		for py in per + 2:
			for px in per + 2:
				# Pixel centre, in tiles
				var fx := first.x + (px - 1 + 0.5) * PX / MapLayout.TILE
				var fy := first.y + (py - 1 + 0.5) * PX / MapLayout.TILE
				var ci := ((py - 1 + k) / k + 1) * side + (px - 1 + k) / k + 1
				var v := cell_t[ci]
				var tt := v & 15
				if tt == MapLayout.WATER:
					img.set_pixel(px, py, Color(0.07, 0.12, 0.17, 1.0))
					continue
				if tt == MapLayout.CLIFF:
					img.set_pixel(px, py, Color(0.27, 0.25, 0.22, 1.0))
					continue
				var c := base
				var tint: Color = GameData.AREAS[int(MapLayout.area_f(fx, fy).x)]["tint"]
				if tint.a > 0.0:
					c = tint
				# Dark ground under clumps of trees, rocks and walls, blended over
				# the cells round this one so it fades out softly (lone trees and
				# rocks have plain ground round them)
				var w := 0.0
				var oc := Color(0, 0, 0, 0)
				for dy in [-side, 0, side]:
					for dx in [-1, 0, 1]:
						var u := cell_t[ci + dy + dx]
						var ut := u & 15
						if (u & MapLayout.LONE) != 0 or ut == MapLayout.OPEN or ut == MapLayout.WATER or ut == MapLayout.CLIFF:
							continue
						w += 1.0 / 9.0
						oc = OBST_GROUND.get(ut, oc)
				if w > 0.0:
					c = c.lerp(oc, minf(1.0, w * 1.3))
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
		_draw_blocked()

	## Where you can't walk: every cell of a clump of trees, rocks, walls or
	## cliffs gets a dark floor over its solid part (MapLayout.solid_rect),
	## lined with small stones wherever it meets walkable ground, so a gap that
	## looks passable but isn't is plain to see. Lone trees and rocks get none.
	func _draw_blocked() -> void:
		var side := MapLayout.CHUNK_TILES * MapLayout.CELLS_PER_TILE + 4
		var cell := MapLayout.CELL
		var cell0 := first_tile * MapLayout.CELLS_PER_TILE
		var edges := []
		# Everything is gathered first and drawn in a few big batches: one
		# draw call per stone made whole chunks far too slow to draw
		var floor_pts := PackedVector2Array()
		var floor_idx := PackedInt32Array()
		for y in range(2, side - 2):
			for x in range(2, side - 2):
				if not _clump(x, y, side):
					continue  # open ground, water, or a lone tree or rock (left plain)
				var t := cells[y * side + x] & 15
				var at := Vector2(x - 2, y - 2) * cell
				var i := _ins(x, y, side)
				var r := Rect2(at + Vector2(i[0], i[2]), Vector2(cell - i[0] - i[1], cell - i[2] - i[3]))
				if t != MapLayout.CLIFF:
					var b0 := floor_pts.size()
					floor_pts.append_array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
					floor_idx.append_array([b0, b0 + 1, b0 + 2, b0, b0 + 2, b0 + 3])
				var sd := (cell0.x + x) * 92821 + (cell0.y + y) * 68917
				# Sides that face open ground
				if _open(x - 1, y, side):
					edges.append([r.position, Vector2(r.position.x, r.end.y), Vector2(1, 0), sd + 1])
				if _open(x + 1, y, side):
					edges.append([Vector2(r.end.x, r.position.y), r.end, Vector2(-1, 0), sd + 2])
				if _open(x, y - 1, side):
					edges.append([r.position, Vector2(r.end.x, r.position.y), Vector2(0, 1), sd + 3])
				if _open(x, y + 1, side):
					edges.append([Vector2(r.position.x, r.end.y), r.end, Vector2(0, -1), sd + 4])
				# Steps: where a neighbour in the clump is pulled in further than
				# this cell at their shared side, the bit of this cell's side
				# left showing faces open ground too
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					if not _clump(x + d[0], y + d[1], side):
						continue
					var nb := _ins(x + d[0], y + d[1], side)
					var inward := Vector2(-d[0], -d[1])
					if d[1] == 0:  # left/right neighbour: compare top and bottom insets
						var ex := at.x + (cell if d[0] == 1 else 0.0)
						if nb[2] > i[2]:
							edges.append([Vector2(ex, at.y + i[2]), Vector2(ex, at.y + nb[2]), inward, sd + 5 + d[0]])
						if nb[3] > i[3]:
							edges.append([Vector2(ex, at.y + cell - nb[3]), Vector2(ex, at.y + cell - i[3]), inward, sd + 8 + d[0]])
					else:  # up/down neighbour: compare left and right insets
						var ey := at.y + (cell if d[1] == 1 else 0.0)
						if nb[0] > i[0]:
							edges.append([Vector2(at.x + i[0], ey), Vector2(at.x + nb[0], ey), inward, sd + 11 + d[1]])
						if nb[1] > i[1]:
							edges.append([Vector2(at.x + cell - nb[1], ey), Vector2(at.x + cell - i[1], ey), inward, sd + 14 + d[1]])
		var ci := get_canvas_item()
		if not floor_pts.is_empty():
			var fc := PackedColorArray()
			fc.resize(floor_pts.size())
			fc.fill(FLOOR)
			RenderingServer.canvas_item_add_triangle_array(ci, floor_idx, floor_pts, fc)
		if edges.is_empty():
			return
		# A soft shadow along every edge, then the stones over it
		var shadow := PackedVector2Array()
		var st_pts := PackedVector2Array()
		var st_cols := PackedColorArray()
		var st_idx := PackedInt32Array()
		var outline := PackedVector2Array()
		var shine := PackedVector2Array()
		for e in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var inward: Vector2 = e[2]
			var sd: int = e[3]
			shadow.append_array([a + inward * 3.0, b + inward * 3.0])
			var n := maxi(1, int(round(a.distance_to(b) / 12.8)))
			for i in n + 1:
				var f := (float(i) + Scribble.rnd(i, sd) * 0.25) / n
				var c := a.lerp(b, clampf(f, 0.0, 1.0)) + inward * (5.0 + Scribble.rnd(i + 20, sd) * 2.0)
				var rx := 5.0 + Scribble.rnd(i + 40, sd) * 1.5
				var ry := 3.8 + Scribble.rnd(i + 60, sd) * 1.0
				var g := 0.36 + Scribble.rnd(i + 80, sd) * 0.06
				var col := Color(g, g * 0.96, g * 0.9)
				var b0 := st_pts.size()
				st_pts.append(c)
				st_cols.append(col)
				for k in 7:
					var ang := TAU * k / 7.0 + Scribble.rnd(i * 7 + k, sd) * 0.3
					var wob := 1.0 + Scribble.rnd(i * 7 + k + 99, sd) * 0.18
					st_pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry) * wob)
					st_cols.append(col)
				for k in 7:
					st_idx.append_array([b0, b0 + 1 + k, b0 + 1 + (k + 1) % 7])
					outline.append_array([st_pts[b0 + 1 + k], st_pts[b0 + 1 + (k + 1) % 7]])
				shine.append_array([c + Vector2(-rx * 0.45, -ry * 0.35), c + Vector2(rx * 0.1, -ry * 0.55)])
		draw_multiline(shadow, Color(0, 0, 0, 0.45), 7.0)
		RenderingServer.canvas_item_add_triangle_array(ci, st_idx, st_pts, st_cols)
		draw_multiline(outline, Scribble.INK, 1.4)
		draw_multiline(shine, Color(1, 1, 1, 0.18), 1.2)

	func _open(x: int, y: int, side: int) -> bool:
		return (cells[y * side + x] & 15) == MapLayout.OPEN

	## Part of a clump: blocked, not water, not a lone tree or rock.
	func _clump(x: int, y: int, side: int) -> bool:
		var v := cells[y * side + x]
		var t := v & 15
		return t != MapLayout.OPEN and t != MapLayout.WATER and (v & MapLayout.LONE) == 0

	## The cell's insets [left, right, top, bottom] (MapLayout.INSETS), so the
	## floor and stones line up with what actually stops you.
	func _ins(x: int, y: int, side: int) -> Array:
		if x <= 0 or y <= 0 or x >= side - 1 or y >= side - 1:
			return [0.0, 0.0, 0.0, 0.0]
		var ol := _open(x - 1, y, side)
		var o_r := _open(x + 1, y, side)
		var ou := _open(x, y - 1, side)
		var od := _open(x, y + 1, side)
		var pinch := MapLayout.pinch_mask(not ol, not o_r, not ou, not od, not _open(x - 1, y - 1, side), not _open(x + 1, y - 1, side), not _open(x - 1, y + 1, side), not _open(x + 1, y + 1, side))
		return MapLayout.insets_for(cells[y * side + x] & 15, ol, o_r, ou, od, pinch)
