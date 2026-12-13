class_name GroundChunk
extends Node2D
## A square of ground scatter (grass tufts, twigs, pebbles, toadstools),
## drawn once. The world is tiled with these.

const SIZE := 520.0

var chunk_seed := 0


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed
	for i in 70:
		var p := Vector2(rng.randf() * SIZE, rng.randf() * SIZE)
		var roll := rng.randf()
		if roll < 0.55:  # grass tuft
			var col := Color(0.32, 0.33, 0.2).lerp(Color(0.4, 0.34, 0.2), rng.randf())
			for b in 3:
				var tip := p + Vector2((b - 1) * 4.0 + rng.randf_range(-2, 2), -rng.randf_range(7, 13))
				draw_line(p + Vector2((b - 1) * 2.0, 0), tip, col, 1.6, true)
		elif roll < 0.75:  # twig
			var a := rng.randf() * TAU
			var e := p + Vector2.from_angle(a) * rng.randf_range(8, 16)
			draw_line(p, e, Color(0.3, 0.22, 0.14), 1.8, true)
			draw_line((p + e) * 0.5, (p + e) * 0.5 + Vector2.from_angle(a + 0.8) * 5.0, Color(0.3, 0.22, 0.14), 1.2, true)
		elif roll < 0.92:  # pebble
			Scribble.shape(self, Scribble.ellipse(p, rng.randf_range(3, 6), rng.randf_range(2, 4), 7, i, 0.15),
				Color(0.4, 0.39, 0.37), i, 1.2, 0.3)
		else:  # toadstool
			draw_line(p, p + Vector2(0, -6), Color(0.8, 0.78, 0.7), 2.0)
			Scribble.shape(self, Scribble.ellipse(p + Vector2(0, -7), 5, 3, 8, i, 0.1), Color(0.6, 0.2, 0.15), i, 1.2, 0.3)
