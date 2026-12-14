class_name Moonbeam
extends Node2D
## A shaft of moonlight in the Moonlit rocks. Standing in its pool of light
## (GameData.MOONBEAM_RADIUS) keeps the dark from hurting you, like a fire,
## but it never refills your torch.

var main: Node
var light: PointLight2D
var t := 0.0
var redraw_t := 0.0


func _ready() -> void:
	t = randf() * 10.0
	z_index = 2  # the shaft falls over everything under it
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m
	light = GameData.make_light(GameData.MOONBEAM_RADIUS * 1.35, Color(0.62, 0.68, 1.0), 0.9)
	light.material = null
	add_child(light)
	main.moonbeams.append(self)


func _exit_tree() -> void:
	main.moonbeams.erase(self)


func _process(delta: float) -> void:
	t += delta
	light.energy = 0.85 + sin(t * 1.3) * 0.08
	redraw_t -= delta
	if redraw_t <= 0.0:
		redraw_t = 0.08
		queue_redraw()


func _draw() -> void:
	var r := GameData.MOONBEAM_RADIUS
	# The pool on the ground
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, r * 0.75, r * 0.28, 24, 0, 0.0), Color(0.75, 0.8, 1.0, 0.1))
	# The shaft, slanting down from the sky
	var top := Vector2(-160, -900)
	for k in 2:
		var w := 26.0 + k * 22.0
		var a := 0.06 - k * 0.025
		draw_colored_polygon(PackedVector2Array([top + Vector2(-w * 0.6, 0), top + Vector2(w * 0.6, 0), Vector2(w * 1.6, 0), Vector2(-w * 1.6, 0)]), Color(0.75, 0.8, 1.0, a))
	# Motes drifting down through it
	for i in 7:
		var f := fposmod(t * 0.08 + i / 7.0, 1.0)
		var p := top.lerp(Vector2.ZERO, f) + Vector2(sin(t * 0.7 + i * 2.1) * 14.0, 0)
		draw_circle(p, 1.6, Color(0.9, 0.92, 1.0, 0.6 * sin(f * PI)))


## Little twinkles of moonlight on the ground (one node per chunk).
class Sparkles:
	extends Node2D
	var points: Array = []  # [position, speed, phase]
	var t := 0.0
	var redraw_t := 0.0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m

	func _process(delta: float) -> void:
		t += delta
		redraw_t -= delta
		if redraw_t <= 0.0:
			redraw_t = 0.06
			queue_redraw()

	func _draw() -> void:
		for pt in points:
			var a := pow(maxf(0.0, sin(t * pt[1] + pt[2])), 6.0)
			if a < 0.05:
				continue
			var p: Vector2 = pt[0]
			var c := Color(0.85, 0.88, 1.0, a)
			draw_line(p - Vector2(4, 0), p + Vector2(4, 0), c, 1.0)
			draw_line(p - Vector2(0, 4), p + Vector2(0, 4), c, 1.0)
			draw_circle(p, 1.2, c)
