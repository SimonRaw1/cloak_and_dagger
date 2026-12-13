class_name BurnPatch
extends Node2D
## A patch of burning oil: hurts monsters standing in it and gives light.
## You are safe from darkness while standing in its glow.

var main: Node
var duration := 3.0
var dps := 10.0
var radius := 60.0
var light_radius := 150.0
var t := 0.0
var tick := 0.0
var light: PointLight2D
var last_seed := -1


func _ready() -> void:
	light = GameData.make_light(light_radius, Color(1.0, 0.55, 0.25), 1.0)
	add_child(light)
	main.patches.append(self)


func _exit_tree() -> void:
	main.patches.erase(self)


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	var fade := clampf((duration - t) / 0.6, 0.0, 1.0)
	light.energy = fade
	modulate.a = fade
	tick -= delta
	if tick <= 0.0:
		tick = 0.25
		for e in main.query_enemies(position, radius):
			e.take_damage(dps * 0.25, Vector2.ZERO)
	if main.boil_seed != last_seed:
		last_seed = main.boil_seed
		queue_redraw()


func _draw() -> void:
	var s := last_seed * 17
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, radius, radius * 0.4, 16, 3, 0.15), Color(0.12, 0.08, 0.05, 0.8))
	for i in 7:
		var p := Vector2(Scribble.rnd(i, 1) * radius * 0.7, Scribble.rnd(i, 2) * radius * 0.25)
		var h := 8.0 + absf(Scribble.rnd(i, s)) * 10.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(-4, 0), p + Vector2(0, -h), p + Vector2(4, 0)]), Color(1.0, 0.5, 0.12))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-2, 0), p + Vector2(0, -h * 0.55), p + Vector2(2, 0)]), Color(1.0, 0.9, 0.5))
