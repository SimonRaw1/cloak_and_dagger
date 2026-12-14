class_name NavField
extends RefCounted
## A "flow field" that tells every monster which way leads to the player
## around forests, rocks, ruins and the cliffs.
##
## It covers a window of SPAN x SPAN squares (CELL px each) centred on the
## player; monsters further out than that just walk straight at you. Squares
## too close to anything blocked are walls. Starting from the player's
## square, the field counts how many steps each open square is from the
## player, and a monster steps to whichever neighbour is closest. It's
## rebuilt when the player moves to a new square (at most REBUILD times a
## second): about five thousand squares.

const CELL := 64.0
const CLEARANCE := 18.0   # how far a square's centre must be from anything blocked
const REBUILD := 4.0      # most rebuilds per second
const SPAN := 72          # squares across the window (about 4,600 px)
const FAR := 1 << 30

var origin := Vector2.ZERO
var w := SPAN
var h := SPAN
var blocked := PackedByteArray()
var dist := PackedInt32Array()
var last_cell := Vector2i(-99999, -99999)
var cooldown := 0.0


func _init() -> void:
	blocked.resize(w * h)
	dist.resize(w * h)
	dist.fill(FAR)


func center(x: int, y: int) -> Vector2:
	return origin + Vector2(x + 0.5, y + 0.5) * CELL


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - origin.x) / CELL), floori((p.y - origin.y) / CELL))


## Rebuilds the field around the player when they reach a new square.
func update(player_pos: Vector2, delta: float) -> void:
	cooldown -= delta
	var g := Vector2i(floori(player_pos.x / CELL), floori(player_pos.y / CELL))  # square on the whole map
	if g == last_cell or cooldown > 0.0:
		return
	last_cell = g
	cooldown = 1.0 / REBUILD
	# Move the window so the player is in its middle, and mark what's blocked
	origin = Vector2(g.x - SPAN / 2, g.y - SPAN / 2) * CELL
	# Squares line up inside map tiles and their centres sit more than
	# CLEARANCE from a tile's edge, so a square is blocked exactly when its tile is.
	var tn := MapLayout.n
	var terr := MapLayout.terrain
	var per := int(MapLayout.TILE / CELL)
	var gx0 := int(round((origin.x - MapLayout.origin.x) / CELL))
	var gy0 := int(round((origin.y - MapLayout.origin.y) / CELL))
	for y in h:
		var ty := floori(float(gy0 + y) / per)
		for x in w:
			var tx := floori(float(gx0 + x) / per)
			var b := 1
			if tx >= 0 and ty >= 0 and tx < tn and ty < tn and terr[ty * tn + tx] == MapLayout.OPEN:
				b = 0
			blocked[y * w + x] = b
	var c := cell_of(player_pos)
	var idx := c.y * w + c.x
	dist.fill(FAR)
	dist[idx] = 0
	var queue := PackedInt32Array([idx])
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var d := dist[i] + 1
		var x := i % w
		# Four neighbours: left, right, up, down
		if x > 0 and blocked[i - 1] == 0 and dist[i - 1] > d:
			dist[i - 1] = d
			queue.append(i - 1)
		if x < w - 1 and blocked[i + 1] == 0 and dist[i + 1] > d:
			dist[i + 1] = d
			queue.append(i + 1)
		if i >= w and blocked[i - w] == 0 and dist[i - w] > d:
			dist[i - w] = d
			queue.append(i - w)
		if i < (h - 1) * w and blocked[i + w] == 0 and dist[i + w] > d:
			dist[i + w] = d
			queue.append(i + w)


## Which way to walk from p to get closer to the player along open ground.
## Zero if there's no better square (already next to the player, or lost).
func direction(p: Vector2) -> Vector2:
	var c := cell_of(p)
	if c.x < 1 or c.y < 1 or c.x >= w - 1 or c.y >= h - 1:
		return Vector2.ZERO
	var i := c.y * w + c.x
	var best := dist[i] if blocked[i] == 0 else FAR
	var best_cell := Vector2i(-1, -1)
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var j: int = i + dy * w + dx
			if blocked[j] == 1:
				continue
			# Don't cut a corner past a blocked square
			if dx != 0 and dy != 0 and (blocked[i + dx] == 1 or blocked[i + dy * w] == 1):
				continue
			if dist[j] < best:
				best = dist[j]
				best_cell = c + Vector2i(dx, dy)
	if best_cell.x < 0:
		return Vector2.ZERO
	return (center(best_cell.x, best_cell.y) - p).normalized()
