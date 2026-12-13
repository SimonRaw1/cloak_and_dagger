class_name GlowEyes
extends Node2D
## Glowing eyes that ignore lighting, so monsters can be glimpsed in the dark
## even when their bodies cannot.

var color := Color.RED
var points: Array = []
var size := 2.0


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m


func _draw() -> void:
	for p in points:
		draw_circle(p, size * 2.2, Color(color.r, color.g, color.b, 0.15))
		draw_circle(p, size, color)
