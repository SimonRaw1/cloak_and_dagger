class_name Minimap
extends Control
## A small map in the corner showing the land around you (VIEW px across),
## moving with you. It shows what blocks the way, the cliffs and water, fires
## you built while they burn, and chests you have seen in any light until
## you pick them up (and rare crafting components the same way, as small
## coloured dots, except Moonsilver). Chests off the edge of the minimap get a gold arrow on
## the edge pointing at them (the nearest MAX_ARROWS). Campfires show as
## flames (dim once burnt out). Monsters are never shown.

const SIZE := 170.0
const VIEW := 4000.0     # world px across the minimap
var heading := 0.0       # the way the player arrow points (radians): last way you moved
const MAX_ARROWS := 5
const GOLD := Color(1.0, 0.82, 0.3)

var main: Node
const IMG_CELLS := 96        # the ground picture covers this many cells across
const REDRAW_MOVE := 600.0   # redraw it after moving this far (px)
var _img: Image
var _img_tex: ImageTexture
var _img_mid := Vector2.ZERO
var _img_origin := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _redraw_ground(at: Vector2) -> void:
	var c0 := MapLayout.cell_of(at) - Vector2i(IMG_CELLS / 2, IMG_CELLS / 2)
	_img_origin = MapLayout.cell_rect(c0.x, c0.y).position
	_img_mid = at
	if _img == null:
		_img = Image.create(IMG_CELLS, IMG_CELLS, false, Image.FORMAT_RGB8)
	var base := Color(0.24, 0.21, 0.15)
	var tints := []
	for a in GameData.AREAS:
		var tint: Color = a["tint"]
		tints.append(base.lerp(Color(tint.r, tint.g, tint.b), tint.a))
	for y in IMG_CELLS:
		for x in IMG_CELLS:
			var cx := c0.x + x
			var cy := c0.y + y
			var v := MapLayout.cell_at(cx, cy)
			var col: Color
			match v & 15:
				MapLayout.WATER: col = Color(0.08, 0.16, 0.24)
				MapLayout.CLIFF: col = Color(0.32, 0.3, 0.27)
				MapLayout.FOREST: col = Color(0.1, 0.17, 0.1)
				MapLayout.DEAD: col = Color(0.17, 0.14, 0.1)
				MapLayout.ROCKS: col = Color(0.3, 0.3, 0.3)
				MapLayout.MOON: col = Color(0.3, 0.24, 0.42)
				MapLayout.RUIN: col = Color(0.5, 0.48, 0.44)
				_:
					col = base
			if (v & 15) == MapLayout.OPEN or (v & MapLayout.LONE) != 0:
				var tx := cx / MapLayout.CELLS_PER_TILE
				var ty := cy / MapLayout.CELLS_PER_TILE
				if tx >= 0 and ty >= 0 and tx < MapLayout.n and ty < MapLayout.n:
					col = tints[MapLayout.area[ty * MapLayout.n + tx]]
			_img.set_pixel(x, y, col)
	if _img_tex == null:
		_img_tex = ImageTexture.create_from_image(_img)
	else:
		_img_tex.update(_img)


func _process(_delta: float) -> void:
	queue_redraw()


## A small flame mark for a campfire.
func _draw_flame(at: Vector2, lit: bool) -> void:
	var outer := PackedVector2Array([at + Vector2(0, -6.5), at + Vector2(4.2, 0.5), at + Vector2(2.6, 3.8),
		at + Vector2(-2.6, 3.8), at + Vector2(-4.2, 0.5)])
	var shape := PackedVector2Array([at + Vector2(0, -5), at + Vector2(3, 0.5), at + Vector2(1.8, 2.8),
		at + Vector2(-1.8, 2.8), at + Vector2(-3, 0.5)])
	draw_colored_polygon(outer, Color(0, 0, 0, 0.65))
	if lit:
		draw_colored_polygon(shape, Color(1.0, 0.45, 0.1))
		draw_circle(at + Vector2(0, 0.8), 1.4, Color(1.0, 0.9, 0.45))
	else:
		draw_colored_polygon(shape, Color(0.4, 0.33, 0.28))


func _draw() -> void:
	var p: Player = main.player
	if p == null:
		return
	var pad := 6.0
	var inner := Rect2(Vector2(pad, pad), Vector2(SIZE - pad * 2.0, SIZE - pad * 2.0))
	var sc := inner.size.x / VIEW
	var mid := inner.get_center()
	var to_map := func(v: Vector2) -> Vector2: return mid + (v - p.position) * sc
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.06, 0.09, 0.06, 0.85))

	# The ground: a small picture of the cells round you, one pixel each,
	# redrawn when you've moved far enough, shown smoothed
	var half := VIEW * 0.5
	if _img_tex == null or p.position.distance_to(_img_mid) > REDRAW_MOVE:
		_redraw_ground(p.position)
	var corner := (p.position - Vector2(half, half) - _img_origin) / MapLayout.CELL
	draw_texture_rect_region(_img_tex, inner, Rect2(corner, Vector2(VIEW, VIEW) / MapLayout.CELL))

	# Campfires round you: a little flame, dim once burnt out
	var c0 := WorldChunks.chunk_of(p.position - Vector2(half, half))
	var c1 := WorldChunks.chunk_of(p.position + Vector2(half, half))
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			for rec in main.chunks.fires_at.get(Vector2i(cx, cy), []):
				var fpos: Vector2 = rec["pos"]
				if absf(fpos.x - p.position.x) >= half or absf(fpos.y - p.position.y) >= half:
					continue
				var fuel: float = rec["fuel"]
				var node = rec["node"]
				if node != null and is_instance_valid(node):
					fuel = node.fuel
				_draw_flame(to_map.call(fpos), fuel > 0.0)

	# Fires you built, while they're lit
	for f in main.fires:
		if f.placed and f.is_lit() and absf(f.position.x - p.position.x) < half and absf(f.position.y - p.position.y) < half:
			var fp: Vector2 = to_map.call(f.position)
			draw_circle(fp, 3.5, Color(0, 0, 0, 0.6))
			draw_circle(fp, 2.5, Color(1.0, 0.5, 0.15))

	# Rare crafting components you've seen, until you pick them up
	for rec in main.chunks.seen_rare:
		if rec["id"] == "moonsilver":
			continue  # left off the map: finding it in the moon beams is the point
		var d2: Vector2 = rec["pos"] - p.position
		if absf(d2.x) < half and absf(d2.y) < half:
			var rp: Vector2 = to_map.call(rec["pos"])
			draw_circle(rp, 3.2, Color(0, 0, 0, 0.6))
			draw_circle(rp, 2.2, GameData.COMPONENTS[rec["id"]]["color"])

	# Chests you've seen: a gold square if in view, otherwise an arrow on the edge
	var off := []
	for rec in main.chunks.seen_chests:
		var cpos: Vector2 = rec["pos"]
		var d := cpos - p.position
		if absf(d.x) < half and absf(d.y) < half:
			var cp: Vector2 = to_map.call(cpos)
			draw_rect(Rect2(cp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(cp - Vector2(2.5, 2.5), Vector2(5, 5)), GOLD)
		else:
			off.append(d)
	off.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
	for i in mini(MAX_ARROWS, off.size()):
		var dir: Vector2 = off[i].normalized()
		# Where that direction meets the edge of the minimap, a little inside it
		var reach := (inner.size.x * 0.5 - 7.0) / maxf(absf(dir.x), absf(dir.y))
		var tip := mid + dir * reach
		var side := dir.orthogonal()
		var tri := PackedVector2Array([tip + dir * 5.0, tip - dir * 4.0 + side * 4.5, tip - dir * 4.0 - side * 4.5])
		draw_colored_polygon(PackedVector2Array([tri[0] + dir * 1.5, tri[1] - dir + side, tri[2] - dir - side]), Color(0, 0, 0, 0.7))
		draw_colored_polygon(tri, GOLD)

	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.55, 0.45, 0.32), false, 2.0)
	# You, always in the middle: an arrow pointing the way you're heading
	if p.velocity.length() > 10.0:
		heading = p.velocity.angle()
	var fwd := Vector2.from_angle(heading)
	var side := fwd.orthogonal()
	var arrow := PackedVector2Array([mid + fwd * 8.0, mid - fwd * 5.5 + side * 6.0, mid - fwd * 2.5, mid - fwd * 5.5 - side * 6.0])
	var shadow := PackedVector2Array()
	for q in arrow:
		shadow.append(mid + (q - mid) * 1.35 + Vector2(0.5, 0.8))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.75))
	draw_colored_polygon(arrow, Color(1.0, 0.85, 0.5))
	arrow.append(arrow[0])
	draw_polyline(arrow, Color(0.25, 0.15, 0.05), 1.2, true)
