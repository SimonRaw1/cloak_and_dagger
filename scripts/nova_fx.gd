class_name NovaFx
extends Node2D
## Expanding ring of embers with a quick flash of light.

var max_r := 110.0
var color := Color(1.0, 0.55, 0.2)
var t := 0.0
var dur := 0.35
var light: PointLight2D


func _ready() -> void:
	light = GameData.make_light(max_r * 1.6, Color(1.0, 0.6, 0.3), 1.2)
	add_child(light)


func _process(delta: float) -> void:
	t += delta
	var k := t / dur
	if k >= 1.0:
		queue_free()
		return
	light.energy = 1.2 * (1.0 - k)
	queue_redraw()


func _draw() -> void:
	var k := t / dur
	var r := max_r * (0.3 + 0.7 * k)
	var a := 1.0 - k
	draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(color.r, color.g, color.b, a * 0.8), 6.0 * (1.0 - k) + 1.0, true)
	draw_arc(Vector2.ZERO, r * 0.85, 0, TAU, 40, Color(1.0, 0.9, 0.5, a * 0.4), 2.0, true)
	for i in 12:
		var ang := TAU * i / 12.0 + Scribble.rnd(i, 5) * 0.2
		draw_circle(Vector2.from_angle(ang) * r, 2.5 * a + 0.5, Color(1.0, 0.8, 0.4, a))
