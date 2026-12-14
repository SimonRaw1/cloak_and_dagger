class_name Minimap
extends Control
## A small map in the corner. It shows the land you can walk on, where you
## are, fires you built yourself while they burn, and chests you have seen in
## any light until you pick them up. Campfires and monsters are never shown,
## so you still have to explore.

const SIZE := 170.0

var main: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var p: Player = main.player
	if p == null:
		return
	var pad := 8.0
	var area := SIZE - pad * 2.0
	var b := MapLayout.bounds()
	var sc := area / maxf(b.size.x, b.size.y)
	var off := Vector2(pad, pad) + (Vector2(area, area) - b.size * sc) * 0.5
	var to_map := func(v: Vector2) -> Vector2: return off + (v - b.position) * sc
	# Frame, with the forest all round
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.06, 0.09, 0.06, 0.85))
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.55, 0.45, 0.32), false, 2.0)
	# The land you can walk on
	var land := PackedVector2Array()
	for v in MapLayout.outline():
		land.append(to_map.call(v))
	draw_colored_polygon(land, Color(0.24, 0.21, 0.15))
	var edge := land.duplicate()
	edge.append(land[0])
	draw_polyline(edge, Color(0.12, 0.2, 0.12), 2.0)
	# Places you can't walk through
	for o in MapLayout.obstacles():
		var col := Color(0.1, 0.17, 0.1) if o["kind"] == "grove" else Color(0.3, 0.3, 0.3)
		if o.has("rect"):
			var r: Rect2 = o["rect"]
			draw_rect(Rect2(to_map.call(r.position), r.size * sc), col)
		else:
			draw_circle(to_map.call(o["center"]), o["radius"] * sc, Color(0.25, 0.3, 0.35))
	# Fires you built, while they're lit
	for f in main.fires:
		if f.placed and f.is_lit():
			var fp: Vector2 = to_map.call(f.position)
			draw_circle(fp, 3.5, Color(0, 0, 0, 0.6))
			draw_circle(fp, 2.5, Color(1.0, 0.5, 0.15))
	# Chests you've seen and not picked up yet
	for pk in main.pickups:
		if is_instance_valid(pk) and pk.kind == "item" and pk.seen:
			var cp: Vector2 = to_map.call(pk.position)
			draw_rect(Rect2(cp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(cp - Vector2(2.5, 2.5), Vector2(5, 5)), Color(1.0, 0.82, 0.3))
	# You: a dot with a small mark showing which way you face
	var pos: Vector2 = to_map.call(p.position)
	draw_circle(pos, 5.0, Color(0, 0, 0, 0.6))
	draw_circle(pos, 3.5, Color(1.0, 0.85, 0.5))
	draw_line(pos, pos + Vector2(7.0 * p.facing, 0), Color(1.0, 0.85, 0.5), 2.0)
