class_name MapLayout
extends RefCounted
## The world: a huge island made at random for each run, with a rocky cliff
## and water all round. It is a grid of square tiles (TILE px); each tile is
## open ground or something you can't walk through, and belongs to an area
## (GameData.AREAS). Areas meet along soft, uneven edges (only the ground
## colour changes), with the odd clump of trees or rocks along them, and
## every open tile can be reached from the start, in the middle of the map.
##
## Only the numbers live here. WorldChunks builds what you see, near you.

const TILE := 256.0
const CHUNK_TILES := 8
const CHUNK := TILE * CHUNK_TILES

enum { OPEN, FOREST, ROCKS, RUIN, DEAD, CLIFF, WATER }
const OBSTACLE_KIND := {"forest": FOREST, "rocks": ROCKS, "ruin": RUIN, "dead": DEAD}

static var n := 0                   # tiles across (and down)
static var origin := Vector2.ZERO   # world position of tile (0, 0)'s corner
static var terrain := PackedByteArray()
static var area := PackedByteArray()
static var land_half := 0.0         # px from the middle to the edge of the land
static var world_seed := 0
# Kept so the exact area at any point can be worked out later (for the soft
# ground colours between areas): area centres, their types and the noise
# that bends the edges.
static var _seeds := PackedVector2Array()
static var _types := PackedByteArray()
static var _m := 0
static var _rt := 1.0
static var _warp: FastNoiseLite
static var _ragged: FastNoiseLite
static var _amp := 0.0


## Makes a new world. walk_minutes sets its size (see GameData.WORLD_WALK_MINUTES).
static func generate(seed_value: int, walk_minutes: float = GameData.WORLD_WALK_MINUTES) -> void:
	world_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	land_half = walk_minutes * 60.0 * 170.0 * 0.5
	var half := land_half * 1.06 + TILE * 6.0  # room for the water beyond the cliffs
	n = int(ceil(half * 2.0 / TILE))
	origin = Vector2(-n * TILE * 0.5, -n * TILE * 0.5)
	var total := n * n
	terrain.resize(total)
	terrain.fill(OPEN)
	area.resize(total)
	area.fill(0)

	# Area centres on a jittered grid, each given a random area type
	var rt := maxf(4.0, GameData.WORLD_AREA_SIZE / TILE)
	var m := int(ceil(n / rt))
	var seeds := PackedVector2Array()
	seeds.resize(m * m)
	var types := PackedByteArray()
	types.resize(m * m)
	var total_w := 0.0
	for a in GameData.AREAS:
		total_w += float(a["weight"])
	for gy in m:
		for gx in m:
			seeds[gy * m + gx] = Vector2((gx + rng.randf_range(0.15, 0.85)) * rt, (gy + rng.randf_range(0.15, 0.85)) * rt)
			var x := rng.randf() * total_w
			var t := 0
			for i in GameData.AREAS.size():
				x -= float(GameData.AREAS[i]["weight"])
				if x <= 0.0:
					t = i
					break
			types[gy * m + gx] = t
	# You always start in a clearing
	var mid := n * 0.5
	var cg := int(mid / rt)
	seeds[cg * m + cg] = Vector2(mid, mid)
	types[cg * m + cg] = 0

	_seeds = seeds
	_types = types
	_m = m
	_rt = rt
	_warp = _noise(rng, 1.0 / (rt * 0.9))
	_ragged = _noise(rng, 0.6)
	_amp = rt * 0.35
	var border_clumps := _noise(rng, 0.35)
	var clumps := _noise(rng, 0.45)
	var coast := _noise(rng, 6.0 / n)

	# Each tile: water past the coast, otherwise the area at its centre.
	# Tiles where two areas meet are noted, for the odd clump of trees or rocks.
	var edge := PackedByteArray()
	edge.resize(total)
	for ty in n:
		for tx in n:
			var i := ty * n + tx
			var fx := tx + 0.5
			var fy := ty + 0.5
			var ux := absf(fx - mid) * TILE / land_half
			var uy := absf(fy - mid) * TILE / land_half
			var sq := pow(ux * ux * ux * ux + uy * uy * uy * uy, 0.25)  # a square with rounded corners
			if sq > 1.0 + coast.get_noise_2d(fx, fy) * 0.04:
				terrain[i] = WATER
				continue
			var at := area_f(fx, fy)
			area[i] = int(at.x)
			if at.y < 1.6:
				edge[i] = 1

	# Obstacles inside areas: each area type blocks its own share of ground
	var sample := PackedFloat32Array()
	for k in 4000:
		sample.append(clumps.get_noise_2d(rng.randf() * n, rng.randf() * n))
	sample.sort()
	var cuts := []
	for a in GameData.AREAS:
		cuts.append(sample[clampi(int((1.0 - float(a["blocked"]) / 100.0) * sample.size()), 0, sample.size() - 1)])
	var edge_cut: float = sample[clampi(int((1.0 - GameData.WORLD_BORDER_CLUMPS) * sample.size()), 0, sample.size() - 1)]
	for ty in n:
		for tx in n:
			var i := ty * n + tx
			if terrain[i] == WATER:
				continue
			if edge[i] == 1 and border_clumps.get_noise_2d(tx + 0.5, ty + 0.5) > edge_cut:
				# Now and then a clump of trees or rocks where two areas meet
				terrain[i] = FOREST if clumps.get_noise_2d(ty * 0.7, tx * 0.7) > 0.0 else ROCKS
				continue
			var a: Dictionary = GameData.AREAS[area[i]]
			if clumps.get_noise_2d(tx + 0.5, ty + 0.5) > float(cuts[area[i]]):
				terrain[i] = OBSTACLE_KIND[a["obstacle"]]

	# Open ground round the start
	var c := int(mid)
	for ty in range(c - 7, c + 8):
		for tx in range(c - 7, c + 8):
			if Vector2(tx - c, ty - c).length() <= 7.0 and terrain[ty * n + tx] != WATER:
				terrain[ty * n + tx] = OPEN

	# Cliffs: land next to the water
	for ty in n:
		for tx in n:
			var i := ty * n + tx
			if terrain[i] == WATER:
				continue
			var by_water := false
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					if _raw(tx + ox, ty + oy) == WATER:
						by_water = true
			if by_water:
				terrain[i] = CLIFF

	_connect(c * n + c)


## The area at a point given in tiles (fractions allowed): x is its type
## (index into GameData.AREAS), y is how near the edge with the next area it
## is (in tiles; small = right on the edge). Two layers of noise bend the
## edges: big slow curves, plus a ragged wobble so they're uneven.
static func area_f(fx: float, fy: float) -> Vector2:
	var wx := fx + _warp.get_noise_2d(fx, fy) * _amp + _ragged.get_noise_2d(fx, fy) * 0.45
	var wy := fy + _warp.get_noise_2d(fx + 913.0, fy - 377.0) * _amp + _ragged.get_noise_2d(fx - 311.0, fy + 529.0) * 0.45
	var gx := int(wx / _rt)
	var gy := int(wy / _rt)
	var d1 := INF
	var d2 := INF
	var best := 0
	var w := Vector2(wx, wy)
	for oy in range(-1, 2):
		var cy := gy + oy
		if cy < 0 or cy >= _m:
			continue
		for ox in range(-1, 2):
			var cx := gx + ox
			if cx < 0 or cx >= _m:
				continue
			var k := cy * _m + cx
			var d := _seeds[k].distance_squared_to(w)
			if d < d1:
				d2 = d1
				d1 = d
				best = k
			elif d < d2:
				d2 = d
	return Vector2(_types[best], sqrt(d2) - sqrt(d1))


static func _noise(rng: RandomNumberGenerator, freq: float) -> FastNoiseLite:
	var nz := FastNoiseLite.new()
	nz.seed = rng.randi()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX
	nz.fractal_type = FastNoiseLite.FRACTAL_NONE
	nz.frequency = freq
	return nz


static func _raw(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= n or ty >= n:
		return WATER
	return terrain[ty * n + tx]


## Makes sure every open tile can be walked to from the start: any open
## pocket that can't be reached gets a path cut through to the rest.
static func _connect(start: int) -> void:
	var total := n * n
	var reach := PackedByteArray()
	reach.resize(total)
	_flood(start, reach)
	# From everything reachable, spread through anything that isn't water or
	# cliff, remembering the way back
	var parent := PackedInt32Array()
	parent.resize(total)
	parent.fill(-1)
	var queue := PackedInt32Array()
	for i in total:
		if reach[i] == 1:
			parent[i] = i
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % n
		for j in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
			if j < 0 or j >= total or parent[j] != -1:
				continue
			var t := terrain[j]
			if t == WATER or t == CLIFF:
				continue
			parent[j] = i
			queue.append(j)
	for i in total:
		if terrain[i] != OPEN or reach[i] == 1 or parent[i] == -1:
			continue
		var j := i
		while reach[j] == 0 and parent[j] != j:
			terrain[j] = OPEN
			j = parent[j]
		_flood(i, reach)


static func _flood(start: int, reach: PackedByteArray) -> void:
	var total := n * n
	var queue := PackedInt32Array([start])
	reach[start] = 1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % n
		for j in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
			if j < 0 or j >= total or reach[j] == 1 or terrain[j] != OPEN:
				continue
			reach[j] = 1
			queue.append(j)


# ------------------------------------------------------------- lookups --

static func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - origin.x) / TILE), floori((p.y - origin.y) / TILE))


static func tile_rect(tx: int, ty: int) -> Rect2:
	return Rect2(origin + Vector2(tx, ty) * TILE, Vector2(TILE, TILE))


static func terrain_at_tile(tx: int, ty: int) -> int:
	return _raw(tx, ty)


static func blocked_tile(tx: int, ty: int) -> bool:
	return _raw(tx, ty) != OPEN


## The area type (index into GameData.AREAS) at a point.
static func area_at(p: Vector2) -> int:
	var t := tile_of(p)
	if t.x < 0 or t.y < 0 or t.x >= n or t.y >= n:
		return 0
	return area[t.y * n + t.x]


## A box around the whole world, water included.
static func bounds() -> Rect2:
	return Rect2(origin, Vector2(n, n) * TILE)


static func random_point(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rng.randf_range(-land_half, land_half), rng.randf_range(-land_half, land_half))


## True if a circle of `margin` at p is fully on open, walkable ground.
static func is_open(p: Vector2, margin := 0.0) -> bool:
	var x0 := floori((p.x - margin - origin.x) / TILE)
	var x1 := floori((p.x + margin - origin.x) / TILE)
	var y0 := floori((p.y - margin - origin.y) / TILE)
	var y1 := floori((p.y + margin - origin.y) / TILE)
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			if not blocked_tile(tx, ty):
				continue
			var r := tile_rect(tx, ty)
			if r.has_point(p):
				return false
			var cl := p.clamp(r.position, r.end)
			if p.distance_squared_to(cl) < margin * margin:
				return false
	return true


## Moves a circle of radius r at p to the nearest spot where it doesn't
## overlap anything blocked. Sliding along walls comes from this.
static func resolve(p: Vector2, r: float) -> Vector2:
	for pass_i in 2:
		var x0 := floori((p.x - r - origin.x) / TILE)
		var x1 := floori((p.x + r - origin.x) / TILE)
		var y0 := floori((p.y - r - origin.y) / TILE)
		var y1 := floori((p.y + r - origin.y) / TILE)
		for ty in range(y0, y1 + 1):
			for tx in range(x0, x1 + 1):
				if not blocked_tile(tx, ty):
					continue
				var rect := tile_rect(tx, ty)
				var c := p.clamp(rect.position, rect.end)
				if c == p:
					# Inside the tile: push out through the nearest side that leads somewhere open
					var best_d := INF
					var best_p := p
					if not blocked_tile(tx - 1, ty) and p.x - rect.position.x < best_d:
						best_d = p.x - rect.position.x
						best_p = Vector2(rect.position.x - r, p.y)
					if not blocked_tile(tx + 1, ty) and rect.end.x - p.x < best_d:
						best_d = rect.end.x - p.x
						best_p = Vector2(rect.end.x + r, p.y)
					if not blocked_tile(tx, ty - 1) and p.y - rect.position.y < best_d:
						best_d = p.y - rect.position.y
						best_p = Vector2(p.x, rect.position.y - r)
					if not blocked_tile(tx, ty + 1) and rect.end.y - p.y < best_d:
						best_d = rect.end.y - p.y
						best_p = Vector2(p.x, rect.end.y + r)
					p = best_p
				elif p.distance_squared_to(c) < r * r:
					p = c + (p - c).normalized() * r
	return p


## True if a circle of radius `margin` can travel in a straight line from a
## to b without touching anything blocked (used to decide whether a monster
## can charge straight at you or has to path round).
static func segment_clear(a: Vector2, b: Vector2, margin := 0.0) -> bool:
	var steps := maxi(1, int(ceil(a.distance_to(b) / 48.0)))
	for k in steps + 1:
		if not is_open(a.lerp(b, float(k) / steps), margin):
			return false
	return true
