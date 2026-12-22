class_name MapLayout
extends RefCounted
## The world: a huge island made at random for each run, with a rocky cliff
## and water all round. It is a grid of square tiles (TILE px); each tile is
## open ground or something you can't walk through, and belongs to an area
## (GameData.AREAS). Areas meet along soft, uneven edges (only the ground
## colour changes), with the odd clump of trees or rocks along them, and
## every open tile can be reached from the start, in the middle of the map.
##
## What blocks the way is worked out on a finer grid of cells (CELL px, four
## to a tile side), so clumps of trees and rocks get rounded, uneven edges:
## a cell is blocked where the blocked tiles round it, blended smoothly, plus
## a little noise, add up to more than half. Out on open ground some cells
## are lone trees or rocks (each area's "scatter"). Old camps and ruins are
## sites dotted inside the areas (GameData.SITES); ruins have broken walls.
## Cells are only worked out when something first asks about them.
##
## Only the numbers live here. WorldChunks builds what you see, near you.

const TILE := 256.0
const CHUNK_TILES := 8
const CHUNK := TILE * CHUNK_TILES
const CELL := 64.0
const CELLS_PER_TILE := 4
const LONE := 16      # flag on a cell: a lone tree or rock, not part of a clump
const UNKNOWN := 255  # a cell not worked out yet

enum { OPEN, FOREST, ROCKS, RUIN, DEAD, CLIFF, WATER, MOON }
const OBSTACLE_KIND := {"forest": FOREST, "rocks": ROCKS, "ruin": RUIN, "dead": DEAD, "moon": MOON}

static var n := 0                   # tiles across (and down)
static var origin := Vector2.ZERO   # world position of tile (0, 0)'s corner
static var terrain := PackedByteArray()
static var area := PackedByteArray()
static var land_half := 0.0         # px from the middle to the edge of the land
static var world_seed := 0
## How far generate() has got, 0 to 1 (the loading screen reads this from
## its own thread, so generate() can run in the background)
static var progress := 0.0
# Kept so the exact area at any point can be worked out later (for the soft
# ground colours between areas): area centres, their types and the noise
# that bends the edges.
static var _seeds := PackedVector2Array()
static var _types := PackedByteArray()
static var _grow := PackedFloat32Array()  # each area centre's size pull (AREAS "grow")
static var _reach := PackedByteArray()    # grid cells to search round each cell (2 near a big area)
static var _m := 0
static var _rt := 1.0
static var _warp: FastNoiseLite
static var _ragged: FastNoiseLite
static var _amp := 0.0
static var cn := 0                      # cells across (and down)
static var cells := PackedByteArray()   # terrain of each cell (| LONE), or UNKNOWN
static var _shape: FastNoiseLite        # makes the edges of clumps uneven
static var ruin_cells := {}             # cell -> true: a piece of ruin wall
static var site_tiles := {}             # tile -> true: inside an old camp or ruin site
static var sites: Array = []            # {"pos", "kind"} for each old camp and ruin


## Makes a new world. walk_minutes sets its size (see GameData.WORLD_WALK_MINUTES).
static func generate(seed_value: int, walk_minutes: float = GameData.WORLD_WALK_MINUTES) -> void:
	progress = 0.0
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
	var common_w := 0.0
	for a in GameData.AREAS:
		total_w += float(a["weight"])
		if not a.get("rare", false):
			common_w += float(a["weight"])
	var mid := n * 0.5
	var cg := int(mid / rt)
	for gy in m:
		for gx in m:
			seeds[gy * m + gx] = Vector2((gx + rng.randf_range(0.15, 0.85)) * rt, (gy + rng.randf_range(0.15, 0.85)) * rt)
			var t := _pick_area(rng, total_w, false)
			# Rare areas never come near the start: roll a common one instead
			if GameData.AREAS[t].get("rare", false) and maxi(absi(gx - cg), absi(gy - cg)) <= GameData.RARE_AREA_KEEP_OUT:
				t = _pick_area(rng, common_w, true)
			types[gy * m + gx] = t
	# You always start in a clearing
	seeds[cg * m + cg] = Vector2(mid, mid)
	types[cg * m + cg] = 0

	_seeds = seeds
	_types = types
	_m = m
	# Big areas (Moonlit rocks) push their edges out further; points near one
	# look two grid cells round instead of one so they can find it
	_grow.resize(m * m)
	_reach.resize(m * m)
	_reach.fill(1)
	for k in m * m:
		_grow[k] = float(GameData.AREAS[types[k]].get("grow", 1.0))
	for k in m * m:
		if _grow[k] > 1.0:
			var kx := k % m
			var ky := k / m
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var x := kx + ox
					var y := ky + oy
					if x >= 0 and y >= 0 and x < m and y < m:
						_reach[y * m + x] = 2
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
		progress = 0.0 + 0.4 * float(ty) / float(n)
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
		progress = 0.4 + 0.05 * float(ty) / float(n)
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
		progress = 0.45 + 0.15 * float(ty) / float(n)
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

	progress = 0.6
	_connect(c * n + c)
	progress = 0.9

	cn = n * CELLS_PER_TILE
	cells.resize(cn * cn)
	cells.fill(UNKNOWN)
	_shape = _noise(rng, 0.3)
	_place_sites(rng)
	progress = 1.0


# ---------------------------------------------------------------- sites --

## Old camps and ruins: each area rolls for them by its counts (GameData.SITES).
## A site clears the trees and rocks off its own ground, keeps away from the
## cliffs and keeps apart from other sites.
static func _place_sites(rng: RandomNumberGenerator) -> void:
	sites.clear()
	site_tiles.clear()
	ruin_cells.clear()
	var per_tile := TILE * TILE / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	var found := []
	for ty in n:
		for tx in n:
			var i := ty * n + tx
			if terrain[i] != OPEN:
				continue
			for kind in GameData.SITES:
				if rng.randf() < float(GameData.SITES[kind]["count"][area[i]]) * per_tile:
					found.append([Vector2i(tx, ty), kind])
	for f in found:
		var t: Vector2i = f[0]
		var d: Dictionary = GameData.SITES[f[1]]
		var r := int(d["size"])
		var pos := tile_rect(t.x, t.y).get_center()
		if pos.length() < 2500.0:
			continue
		var ok := true
		var gap := int(d.get("gap", 2))  # tiles kept clear between this and other sites
		for oy in range(-r - gap, r + gap + 1):
			for ox in range(-r - gap, r + gap + 1):
				var tt := t + Vector2i(ox, oy)
				var raw := _raw(tt.x, tt.y)
				if site_tiles.has(tt) or (absi(ox) <= r + 1 and absi(oy) <= r + 1 and (raw == CLIFF or raw == WATER)):
					ok = false
					break
			if not ok:
				break
		if not ok:
			continue
		for oy in range(-r, r + 1):
			for ox in range(-r, r + 1):
				site_tiles[t + Vector2i(ox, oy)] = true
				terrain[(t.y + oy) * n + t.x + ox] = OPEN
		sites.append({"pos": pos, "kind": f[1], "radius": (r + 0.5) * TILE})
		if f[1] == "ruin":
			_make_ruin(rng, t * CELLS_PER_TILE + Vector2i(2, 2), r * CELLS_PER_TILE)


## The broken walls of one or two old buildings round cell c. Every wall has
## a doorway two cells wide, and bits have crumbled away.
static func _make_ruin(rng: RandomNumberGenerator, c: Vector2i, reach: int) -> void:
	for room in rng.randi_range(1, 2):
		var w := rng.randi_range(5, 9)
		var h := rng.randi_range(4, 7)
		var x0 := c.x + rng.randi_range(-reach + 2, reach - 2 - w)
		var y0 := c.y + rng.randi_range(-reach + 2, reach - 2 - h)
		var sides := [[Vector2i(x0, y0), Vector2i(1, 0), w], [Vector2i(x0, y0 + h), Vector2i(1, 0), w + 1],
			[Vector2i(x0, y0 + 1), Vector2i(0, 1), h - 1], [Vector2i(x0 + w, y0), Vector2i(0, 1), h]]
		for sd in sides:
			var length: int = sd[2]
			var door := rng.randi_range(1, maxi(1, length - 3))
			for k in length:
				if k >= door and k < door + 2:
					continue
				if rng.randf() < 0.15:
					continue
				ruin_cells[sd[0] + sd[1] * k] = true


# ---------------------------------------------------------------- cells --

static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - origin.x) / CELL), floori((p.y - origin.y) / CELL))


static func cell_rect(cx: int, cy: int) -> Rect2:
	return Rect2(origin + Vector2(cx, cy) * CELL, Vector2(CELL, CELL))


## A cell's terrain, with LONE added for a lone tree or rock.
static func cell_at(cx: int, cy: int) -> int:
	if cx < 0 or cy < 0 or cx >= cn or cy >= cn:
		return WATER
	var i := cy * cn + cx
	var v := cells[i]
	if v == UNKNOWN:
		v = _work_cell(cx, cy)
		cells[i] = v
	return v


static func cell_terrain(cx: int, cy: int) -> int:
	return cell_at(cx, cy) & 15


static func cell_blocked(cx: int, cy: int) -> bool:
	return (cell_at(cx, cy) & 15) != OPEN


## How far each blocked cell's solid part is pulled in from the sides that
## face open ground, so what stops you fits what's drawn there: [sides, top,
## bottom] in px. Trees and rocks stand near the bottom of their cell and
## rise up over the cell above, so the top comes in furthest. Rocks are wide,
## so their sides barely move. Sides against another blocked cell stay put,
## so clumps have no gaps inside.
const INSETS := {FOREST: [8.0, 22.0, 6.0], DEAD: [14.0, 22.0, 8.0], ROCKS: [3.0, 14.0, 4.0],
	MOON: [4.0, 16.0, 4.0], RUIN: [0.0, 16.0, 4.0]}


## A blocked cell's insets [left, right, top, bottom] given which of its
## sides face open ground. `pinch` marks corners where this cell touches
## another blocked cell only corner to corner (1 top-left, 2 top-right,
## 4 bottom-left, 8 bottom-right): the two sides at that corner keep no
## inset, so the two cells meet and close the gap. Otherwise you could
## squeeze through it, but monsters can't follow (too big, and their path
## map only goes side to side between cells).
static func insets_for(t: int, open_l: bool, open_r: bool, open_t: bool, open_b: bool, pinch := 0) -> Array:
	var ins = INSETS.get(t)
	if ins == null:
		return [0.0, 0.0, 0.0, 0.0]
	var l: float = ins[0] if open_l and pinch & 5 == 0 else 0.0
	var r: float = ins[0] if open_r and pinch & 10 == 0 else 0.0
	var tp: float = ins[1] if open_t and pinch & 3 == 0 else 0.0
	var b: float = ins[2] if open_b and pinch & 12 == 0 else 0.0
	return [l, r, tp, b]


## Which corners of a cell are pinch points (see insets_for), from whether
## its eight neighbours are blocked: [left, right, up, down, up-left,
## up-right, down-left, down-right].
static func pinch_mask(l: bool, r: bool, u: bool, d: bool, ul: bool, ur: bool, dl: bool, dr: bool) -> int:
	var m := 0
	if ul and not l and not u: m |= 1
	if ur and not r and not u: m |= 2
	if dl and not l and not d: m |= 4
	if dr and not r and not d: m |= 8
	return m


## The solid part of a blocked cell: its square, pulled in on the sides that
## face open ground (INSETS). What actually stops you and monsters.
static func solid_rect(cx: int, cy: int) -> Rect2:
	var r := cell_rect(cx, cy)
	var t := cell_at(cx, cy) & 15
	if not INSETS.has(t):
		return r
	var bl := cell_blocked(cx - 1, cy)
	var br := cell_blocked(cx + 1, cy)
	var bu := cell_blocked(cx, cy - 1)
	var bd := cell_blocked(cx, cy + 1)
	var pinch := pinch_mask(bl, br, bu, bd, cell_blocked(cx - 1, cy - 1), cell_blocked(cx + 1, cy - 1), cell_blocked(cx - 1, cy + 1), cell_blocked(cx + 1, cy + 1))
	var i := insets_for(t, not bl, not br, not bu, not bd, pinch)
	return Rect2(r.position + Vector2(i[0], i[2]), r.size - Vector2(i[0] + i[1], i[2] + i[3]))


static func _obst(tx: int, ty: int) -> int:
	var t := _raw(tx, ty)
	return t if t == FOREST or t == ROCKS or t == RUIN or t == DEAD or t == MOON else 0


static func _work_cell(cx: int, cy: int) -> int:
	var tx := cx / CELLS_PER_TILE
	var ty := cy / CELLS_PER_TILE
	var t := _raw(tx, ty)
	if t == WATER or t == CLIFF:
		return t
	if ruin_cells.has(Vector2i(cx, cy)):
		return RUIN
	# Blend the blocked tiles round this cell (tile centres), then add noise
	var fx := (cx + 0.5) / CELLS_PER_TILE - 0.5
	var fy := (cy + 0.5) / CELLS_PER_TILE - 0.5
	var x0 := floori(fx)
	var y0 := floori(fy)
	var ax := fx - x0
	var ay := fy - y0
	var corners := [[_obst(x0, y0), (1.0 - ax) * (1.0 - ay)], [_obst(x0 + 1, y0), ax * (1.0 - ay)],
		[_obst(x0, y0 + 1), (1.0 - ax) * ay], [_obst(x0 + 1, y0 + 1), ax * ay]]
	var b := 0.0
	var best := 0
	var best_w := 0.0
	for co in corners:
		if co[0] != 0:
			b += co[1]
			if co[1] > best_w:
				best_w = co[1]
				best = co[0]
	if b > 0.0:
		if b + _shape.get_noise_2d(cx, cy) * SHAPE_NOISE > 0.5 and not _kept_open(cx, cy, tx, ty, t):
			return best
		return OPEN
	# Lone trees and rocks, on a spaced-out lattice so there's always room to pass
	if cx % 3 != 0 or cy % 3 != 0:
		return OPEN
	var a: Dictionary = GameData.AREAS[area[ty * n + tx]]
	var chance := float(a["scatter"]) * CELL * CELL * 9.0 / (GameData.DENSITY_SQUARE * GameData.DENSITY_SQUARE)
	if _hash01(cx, cy) >= chance:
		return OPEN
	var pos := origin + (Vector2(cx, cy) + Vector2(0.5, 0.5)) * CELL
	if pos.length() < 700.0:
		return OPEN
	# Well clear of clumps, cliffs and sites
	var t0 := tile_of(pos - Vector2(192, 192))
	var t1 := tile_of(pos + Vector2(192, 192))
	for yy in range(t0.y, t1.y + 1):
		for xx in range(t0.x, t1.x + 1):
			if _raw(xx, yy) != OPEN or site_tiles.has(Vector2i(xx, yy)):
				return OPEN
	return OBSTACLE_KIND[a["scatter_kind"]] | LONE


## How strongly noise bends the edges of clumps (0 = blocky, 0.5 = very ragged).
const SHAPE_NOISE := 0.45


## Cells that always stay open, so ragged clumps never cut a way through:
## the middle of each open tile, and a path two cells wide from there
## towards each open tile next to it.
static func _kept_open(cx: int, cy: int, tx: int, ty: int, t: int) -> bool:
	if t != OPEN:
		return false
	var lx := cx - tx * CELLS_PER_TILE
	var ly := cy - ty * CELLS_PER_TILE
	var mx := lx == 1 or lx == 2
	var my := ly == 1 or ly == 2
	if mx and my:
		return true
	if my and lx == 0 and _raw(tx - 1, ty) == OPEN:
		return true
	if my and lx == 3 and _raw(tx + 1, ty) == OPEN:
		return true
	if mx and ly == 0 and _raw(tx, ty - 1) == OPEN:
		return true
	if mx and ly == 3 and _raw(tx, ty + 1) == OPEN:
		return true
	return false


static func _hash01(cx: int, cy: int) -> float:
	var h := (cx * 73856093) ^ (cy * 19349663) ^ (world_seed * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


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
	var r := 1
	if gx >= 0 and gy >= 0 and gx < _m and gy < _m:
		r = _reach[gy * _m + gx]
	for oy in range(-r, r + 1):
		var cy := gy + oy
		if cy < 0 or cy >= _m:
			continue
		for ox in range(-r, r + 1):
			var cx := gx + ox
			if cx < 0 or cx >= _m:
				continue
			var k := cy * _m + cx
			# Distance shrunk by the area's size pull, so big areas reach further
			var d := _seeds[k].distance_to(w) / _grow[k]
			if d < d1:
				d2 = d1
				d1 = d
				best = k
			elif d < d2:
				d2 = d
	return Vector2(_types[best], d2 - d1)


## A random area type by weight. common_only: leave out the rare ones.
static func _pick_area(rng: RandomNumberGenerator, total: float, common_only: bool) -> int:
	var x := rng.randf() * total
	var last := 0
	for i in GameData.AREAS.size():
		if common_only and GameData.AREAS[i].get("rare", false):
			continue
		last = i
		x -= float(GameData.AREAS[i]["weight"])
		if x <= 0.0:
			return i
	return last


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
	_flood(start, reach, true)
	progress = 0.72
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
		if head % 8192 == 0:
			progress = 0.72 + 0.12 * float(head) / float(total)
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
		if i % 8192 == 0:
			progress = 0.84 + 0.06 * float(i) / float(total)
		if terrain[i] != OPEN or reach[i] == 1 or parent[i] == -1:
			continue
		var j := i
		while reach[j] == 0 and parent[j] != j:
			terrain[j] = OPEN
			j = parent[j]
		_flood(i, reach)


static func _flood(start: int, reach: PackedByteArray, track := false) -> void:
	var total := n * n
	var queue := PackedInt32Array([start])
	reach[start] = 1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if track and head % 8192 == 0:
			progress = 0.6 + 0.12 * float(head) / float(total)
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
	var x0 := floori((p.x - margin - origin.x) / CELL)
	var x1 := floori((p.x + margin - origin.x) / CELL)
	var y0 := floori((p.y - margin - origin.y) / CELL)
	var y1 := floori((p.y + margin - origin.y) / CELL)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if not cell_blocked(cx, cy):
				continue
			var r := solid_rect(cx, cy)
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
		var x0 := floori((p.x - r - origin.x) / CELL)
		var x1 := floori((p.x + r - origin.x) / CELL)
		var y0 := floori((p.y - r - origin.y) / CELL)
		var y1 := floori((p.y + r - origin.y) / CELL)
		for cy in range(y0, y1 + 1):
			for cx in range(x0, x1 + 1):
				if not cell_blocked(cx, cy):
					continue
				var rect := solid_rect(cx, cy)
				var c := p.clamp(rect.position, rect.end)
				if c == p:
					# Inside the cell: push out through the nearest side that leads somewhere open
					var best_d := INF
					var best_p := p
					if not cell_blocked(cx - 1, cy) and p.x - rect.position.x < best_d:
						best_d = p.x - rect.position.x
						best_p = Vector2(rect.position.x - r, p.y)
					if not cell_blocked(cx + 1, cy) and rect.end.x - p.x < best_d:
						best_d = rect.end.x - p.x
						best_p = Vector2(rect.end.x + r, p.y)
					if not cell_blocked(cx, cy - 1) and p.y - rect.position.y < best_d:
						best_d = p.y - rect.position.y
						best_p = Vector2(p.x, rect.position.y - r)
					if not cell_blocked(cx, cy + 1) and rect.end.y - p.y < best_d:
						best_d = rect.end.y - p.y
						best_p = Vector2(p.x, rect.end.y + r)
					p = best_p
				elif p.distance_squared_to(c) < r * r:
					p = c + (p - c).normalized() * r
	return p


## Where a dash (Shadow Step) from `a` toward `b` should land: `b` if a
## circle of radius `r` fits there, otherwise the furthest point back along
## the line that has room. resolve() alone can't be trusted here: it only
## pushes out through an open side, so a point deep in a rock pile, grove or
## water stays stuck inside. Falls back to `a` if nothing on the line fits.
static func dash_target(a: Vector2, b: Vector2, r: float) -> Vector2:
	var d := a.distance_to(b)
	var steps := maxi(1, int(ceil(d / 6.0)))
	for k in range(steps, 0, -1):
		var p := a.lerp(b, float(k) / steps)
		if is_open(p, r + 1.0):
			return p
	return a


## True if a circle of radius `margin` can travel in a straight line from a
## to b without touching anything blocked (used to decide whether a monster
## can charge straight at you or has to path round).
static func segment_clear(a: Vector2, b: Vector2, margin := 0.0) -> bool:
	var steps := maxi(1, int(ceil(a.distance_to(b) / 48.0)))
	for k in steps + 1:
		if not is_open(a.lerp(b, float(k) / steps), margin):
			return false
	return true
