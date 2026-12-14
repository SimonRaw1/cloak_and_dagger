class_name Debris
extends Node2D
## A piece of debris on the ground (GameData.DEBRIS): fallen branches, a
## grass clump, a stone pile, a dead stump, an abandoned camp, rubble or a
## silver glint. You can walk over it. The crafting components it has lie
## on the ground beside it (Pickup, kind "comp"), placed by WorldChunks.

var kind := "branches"
var dseed := 0
var glint: GlowEyes


func _ready() -> void:
	if kind == "glint":
		glint = GlowEyes.new()
		glint.color = Color(0.8, 0.88, 1.0)
		glint.points = [Vector2(0, -4)]
		glint.size = 2.2
		add_child(glint)


## How much bigger than its basic drawing each kind is shown, so debris
## stands out on the ground.
const SCALE := {"branches": 1.5, "grass": 1.5, "stones": 1.6, "stump": 1.7, "camp": 1.7, "rubble": 1.9, "glint": 1.0}


func _draw() -> void:
	var s := dseed
	var ink := Scribble.INK
	var z: float = SCALE.get(kind, 1.0)
	draw_set_transform(Vector2.ZERO, 0, Vector2(z, z))
	match kind:
		"branches":
			var wood := Color(0.36, 0.25, 0.15)
			for i in 3:
				var a := Scribble.rnd(i, s) * 0.6 + (i - 1) * 0.5
				var c := Vector2(Scribble.rnd(i + 5, s) * 10.0, -2.0 + i * 3.0)
				var d := Vector2.from_angle(a) * (20.0 + absf(Scribble.rnd(i + 9, s)) * 8.0)
				Scribble.stroke(self, c - d, c + d, s + i, 3.0, wood)
				Scribble.stroke(self, c + d * 0.3, c + d * 0.3 + Vector2(6, -7), s + i + 20, 1.6, wood)
		"grass":
			for i in 11:
				var x := -14.0 + i * 2.8
				var top := Vector2(x * 1.4 + Scribble.rnd(i, s) * 5.0, -18.0 - absf(Scribble.rnd(i + 3, s)) * 10.0)
				Scribble.stroke(self, Vector2(x, 0), top, s + i, 1.6, Color(0.55, 0.52, 0.28))
		"stones":
			draw_colored_polygon(Scribble.ellipse(Vector2(0, 0), 22, 7, 10, 0, 0.0), Color(0, 0, 0, 0.3))
			var spots := [Vector2(-10, -3), Vector2(8, -2), Vector2(-1, -9), Vector2(12, -9), Vector2(-14, -10)]
			for i in spots.size():
				var r := 6.0 + absf(Scribble.rnd(i, s)) * 3.0
				Scribble.shape(self, Scribble.ellipse(spots[i], r, r * 0.7, 8, s + i, 0.2), Color(0.42, 0.41, 0.39).lightened(i * 0.03), s + i, 1.8, 0.6)
		"stump":
			draw_colored_polygon(Scribble.ellipse(Vector2(0, 0), 20, 7, 10, 0, 0.0), Color(0, 0, 0, 0.35))
			var bark := Color(0.24, 0.18, 0.13)
			Scribble.shape(self, PackedVector2Array([Vector2(-12, 0), Vector2(-10, -22), Vector2(-3, -17), Vector2(2, -26), Vector2(10, -19), Vector2(12, 0)]), bark, s, 2.2, 0.6)
			Scribble.stroke(self, Vector2(-12, 0), Vector2(-24, 4), s + 1, 3.0, bark)
			Scribble.stroke(self, Vector2(12, 0), Vector2(22, 5), s + 2, 3.0, bark)
			draw_circle(Vector2(3, -8), 2.5, Color(0.85, 0.55, 0.15, 0.8))  # a bead of resin
		"camp":
			# A cold fire ring and a torn bedroll
			for i in 7:
				var a := TAU * i / 7.0
				Scribble.shape(self, Scribble.ellipse(Vector2(cos(a) * 18.0, sin(a) * 7.0), 4, 3, 6, s + i, 0.2), Color(0.36, 0.35, 0.33), s + i, 1.4, 0.5)
			draw_colored_polygon(Scribble.ellipse(Vector2(0, -1), 10, 4, 8, s, 0.2), Color(0.22, 0.22, 0.22))
			Scribble.shape(self, PackedVector2Array([Vector2(26, -10), Vector2(58, -14), Vector2(62, 4), Vector2(30, 8)]), Color(0.38, 0.3, 0.22), s + 30, 2.0, 0.6)
			Scribble.stroke(self, Vector2(34, -4), Vector2(56, -6), s + 31, 1.2, ink)
			# A sagging lean-to of sticks and torn cloth behind the fire
			var cloth := Color(0.5, 0.42, 0.3)
			Scribble.shape(self, PackedVector2Array([Vector2(-46, -6), Vector2(-20, -40), Vector2(4, -12), Vector2(-14, -8)]), cloth, s + 40, 2.0, 0.7)
			Scribble.stroke(self, Vector2(-50, -2), Vector2(-18, -46), s + 41, 2.6, Color(0.36, 0.25, 0.15))
			Scribble.stroke(self, Vector2(-20, -44), Vector2(8, -8), s + 42, 2.6, Color(0.36, 0.25, 0.15))
			Scribble.stroke(self, Vector2(-30, -22), Vector2(-14, -14), s + 43, 1.0, ink)
			# A broken crate
			Scribble.shape(self, PackedVector2Array([Vector2(-58, 10), Vector2(-40, 10), Vector2(-40, -6), Vector2(-58, -5)]), Color(0.45, 0.32, 0.18), s + 44, 1.8, 0.5)
			Scribble.stroke(self, Vector2(-58, 2), Vector2(-40, 2), s + 45, 1.0, ink)
		"rubble":
			draw_colored_polygon(Scribble.ellipse(Vector2(0, 0), 26, 8, 10, 0, 0.0), Color(0, 0, 0, 0.3))
			var blocks := [Rect2(-22, -12, 16, 11), Rect2(-4, -9, 14, 9), Rect2(8, -16, 15, 14), Rect2(-12, -20, 12, 9)]
			for i in blocks.size():
				var r: Rect2 = blocks[i]
				var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 2), r.end, r.position + Vector2(-1, r.size.y)])
				Scribble.shape(self, pts, Color(0.46, 0.44, 0.4), s + i, 1.8, 0.6)
			# The stump of a broken pillar
			Scribble.shape(self, PackedVector2Array([Vector2(-34, -2), Vector2(-20, -2), Vector2(-21, -30), Vector2(-26, -36), Vector2(-33, -28)]), Color(0.52, 0.5, 0.46), s + 9, 2.0, 0.5)
			Scribble.stroke(self, Vector2(-31, -20), Vector2(-23, -20), s + 10, 1.0, ink)
		"glint":
			draw_colored_polygon(Scribble.ellipse(Vector2(0, 0), 8, 3, 8, 0, 0.0), Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
