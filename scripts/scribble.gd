class_name Scribble
extends RefCounted
## Drawing helpers for a scratchy, hand-inked look: muted fills with thick dark
## outlines that wobble a little. Changing the seed every few frames makes the
## lines "boil", like hand-drawn animation.

const INK := Color(0.06, 0.05, 0.05)


## Repeatable pseudo-random number in [-1, 1] for an index and a seed.
static func rnd(i: int, s: int) -> float:
	var h: int = (i * 73856093) ^ (s * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(absi(h) % 10007) / 10007.0 * 2.0 - 1.0


## Points around a lumpy ellipse. `jit` is how lumpy (0.1 = 10%).
static func ellipse(c: Vector2, rx: float, ry: float, n: int, s: int, jit: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		var j := 1.0 + rnd(i, s) * jit
		pts.append(c + Vector2(cos(a) * rx * j, sin(a) * ry * j))
	return pts


## Nudges every point a little.
static func wobble(pts: PackedVector2Array, s: int, amt: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		out.append(pts[i] + Vector2(rnd(i, s), rnd(i + 977, s)) * amt)
	return out


## Filled shape with a wobbly ink outline.
static func shape(ci: CanvasItem, pts: PackedVector2Array, fill: Color, s: int, width := 2.5, amt := 1.0) -> void:
	ci.draw_colored_polygon(pts, fill)
	var o := wobble(pts, s, amt)
	o.append(o[0])
	ci.draw_polyline(o, INK, width, true)


## A single slightly bent ink stroke.
static func stroke(ci: CanvasItem, a: Vector2, b: Vector2, s: int, width := 2.0, col := INK, amt := 1.0) -> void:
	var m := (a + b) * 0.5 + Vector2(rnd(1, s), rnd(2, s)) * amt
	ci.draw_polyline(PackedVector2Array([a, m, b]), col, width, true)


## An open line through several points, wobbled.
static func line(ci: CanvasItem, pts: PackedVector2Array, s: int, width := 2.0, col := INK, amt := 0.8) -> void:
	ci.draw_polyline(wobble(pts, s, amt), col, width, true)
