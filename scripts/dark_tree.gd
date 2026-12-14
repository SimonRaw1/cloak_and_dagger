class_name DarkTree
extends Node2D
## Scenery: spiky evergreens, bare dead trees, boulders and broken stone
## walls. Drawn once; the origin is the base so they depth-sort with
## characters. With `items`, one node draws a whole row of them (each
## [offset, kind, seed, size]), which keeps big forests cheap.

var kind := 0  # 0 = evergreen, 1 = dead tree, 2 = boulder, 3 = broken stone wall, 4 = moon rock
var tree_seed := 0
var size := 1.0
var items: Array = []


func _draw() -> void:
	if items.is_empty():
		_one(kind, tree_seed)
		return
	for it in items:
		draw_set_transform(it[0])
		size = it[3]
		_one(it[1], it[2])
	draw_set_transform(Vector2.ZERO)


func _one(k: int, s: int) -> void:
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 26 * size, 8 * size, 12, 0, 0.0), Color(0, 0, 0, 0.3))
	match k:
		0: _evergreen(s)
		1: _dead(s)
		2: _boulder(s)
		3: _ruin(s)
		4: _moon_rock(s)


func _ruin(s: int) -> void:
	var z := size
	var h := (30.0 + absf(Scribble.rnd(1, s)) * 34.0) * z
	var w := 30.0 * z
	Scribble.shape(self, PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w, -h * 0.7), Vector2(w * 0.35, -h),
		Vector2(-w * 0.25, -h * 0.78), Vector2(-w, -h * 0.9)]), Color(0.47, 0.45, 0.41), s, 2.2)
	for i in 3:
		var y := -h * (0.22 + 0.22 * i)
		Scribble.stroke(self, Vector2(-w + 3, y), Vector2(w - 3, y), s + i, 1.2)
	Scribble.stroke(self, Vector2(-w * 0.2, -h * 0.22), Vector2(-w * 0.2, -h * 0.44), s + 7, 1.0)
	Scribble.stroke(self, Vector2(w * 0.4, -h * 0.44), Vector2(w * 0.4, -h * 0.62), s + 8, 1.0)


func _evergreen(s: int) -> void:
	var z := size
	Scribble.shape(self, PackedVector2Array([Vector2(-4, 0) * z, Vector2(4, 0) * z, Vector2(3, -20) * z, Vector2(-3, -20) * z]),
		Color(0.28, 0.19, 0.12), s, 2.0)
	var green := Color(0.16, 0.24, 0.17).lerp(Color(0.2, 0.22, 0.14), absf(Scribble.rnd(1, s)))
	for tier in 4:
		var base_y := (-14.0 - tier * 22.0) * z
		var w := (32.0 - tier * 7.0) * z
		var top := base_y - 34.0 * z
		var pts := PackedVector2Array([Vector2(0, top)])
		var teeth := 5
		for i in teeth + 1:  # jagged lower edge, right side then left
			var x := w - (2.0 * w) * float(i) / teeth
			var y := base_y + (5.0 * z if i % 2 == 0 else -2.0 * z)
			pts.append(Vector2(x, y))
		var spread := PackedVector2Array([pts[0], Vector2(w * 0.55, base_y - 16 * z)])
		spread.append_array(pts.slice(1))
		spread.append(Vector2(-w * 0.55, base_y - 16 * z))
		Scribble.shape(self, spread, green.darkened(tier * 0.04), s + tier * 11, 2.4, 1.2)


func _dead(s: int) -> void:
	var z := size
	var trunk := Color(0.25, 0.2, 0.17)
	Scribble.shape(self, PackedVector2Array([
		Vector2(-6, 0) * z, Vector2(6, 0) * z, Vector2(3, -50) * z, Vector2(1, -90) * z, Vector2(-2, -88) * z, Vector2(-3, -50) * z,
	]), trunk, s, 2.2)
	for i in 6:
		var y := (-35.0 - i * 9.0) * z
		var side := 1.0 if i % 2 == 0 else -1.0
		var blen := (28.0 - i * 3.0) * z
		var end := Vector2(side * blen, y - 14.0 * z + Scribble.rnd(i, s) * 6.0)
		Scribble.stroke(self, Vector2(0, y), end, s + i, 2.6 - i * 0.25, Scribble.INK, 2.0)
		Scribble.stroke(self, end, end + Vector2(side * 8.0, -9.0) * z, s + i + 20, 1.4, Scribble.INK, 1.0)


## A dark purple rock with sharp, crystal-like faces and a pale moonlit edge.
func _moon_rock(s: int) -> void:
	var z := size
	var h := (30.0 + absf(Scribble.rnd(2, s)) * 16.0) * z
	var pts := PackedVector2Array([Vector2(-20, 0) * z, Vector2(-22 * z, -h * 0.45), Vector2(-8 * z, -h), Vector2(4 * z, -h * 0.8),
		Vector2(14 * z, -h * 0.95), Vector2(22, -10) * z, Vector2(19, 0) * z])
	Scribble.shape(self, pts, Color(0.25, 0.19, 0.36), s, 2.2)
	Scribble.stroke(self, Vector2(-8 * z, -h), Vector2(-4 * z, -h * 0.35), s + 1, 1.3)
	Scribble.stroke(self, Vector2(-7 * z, -h * 0.94), Vector2(3 * z, -h * 0.78), s + 2, 1.8, Color(0.7, 0.72, 0.95, 0.8))
	Scribble.stroke(self, Vector2(14 * z, -h * 0.9), Vector2(20, -12) * z, s + 3, 1.5, Color(0.6, 0.62, 0.9, 0.6))


func _boulder(s: int) -> void:
	var z := size
	Scribble.shape(self, Scribble.ellipse(Vector2(0, -12) * z, 22 * z, 15 * z, 12, s, 0.12), Color(0.38, 0.37, 0.36), s + 1, 2.4)
	Scribble.stroke(self, Vector2(-8, -18) * z, Vector2(2, -10) * z, s + 2, 1.4)
	Scribble.stroke(self, Vector2(6, -22) * z, Vector2(12, -16) * z, s + 3, 1.2)
