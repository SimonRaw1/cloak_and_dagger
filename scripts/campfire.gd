class_name Campfire
extends Node2D
## A fire: lights the dark, like a torch that stays in one place.
## Monsters are not stopped by it; it only protects you from the darkness.
## Getting close to any lit fire restokes your torch to full.
## World campfires have a ring of stones; fires you place are stick bundles
## that are a little smaller and burn out sooner.

var main: Node
var placed := false  # true for fires the player builds from a fire kit
var max_fuel := 500.0
var fuel := 500.0
var base_radius := 280.0
var light: PointLight2D
var t := 0.0
var last_seed := -1
var aura_tick := 0.0
var burn_tick := 0.0


func _ready() -> void:
	t = randf() * 10.0
	light = GameData.make_light(base_radius, Color(1.0, 0.62, 0.32), 1.3)
	light.position = Vector2(0, -14)
	light.visible = fuel > 0.0
	add_child(light)


func is_lit() -> bool:
	return fuel > 0.0


func ratio() -> float:
	return clampf(fuel / max_fuel, 0.0, 1.0)


## The fire stays big for most of its life, then shrinks quickly near the end.
func get_light_radius() -> float:
	if fuel <= 0.0:
		return 0.0
	return base_radius * (0.5 + 0.5 * sqrt(ratio()))


func _process(delta: float) -> void:
	t += delta
	if fuel > 0.0:
		fuel -= delta
		if fuel <= 0.0:
			_burn_out()
		else:
			var flick := 1.0 + sin(t * 11.0) * 0.03 + sin(t * 5.3) * 0.03
			light.texture_scale = get_light_radius() * flick / 128.0
			# Ember Pouch: fires you place burn monsters near them
			if placed and main.player.fire_aura > 0.0:
				aura_tick -= delta
				if aura_tick <= 0.0:
					aura_tick = 0.5
					for e in main.query_enemies(position, 90.0):
						e.take_damage(main.player.fire_aura * 0.5, Vector2.ZERO)
			# Flint and Steel "Fire burns": fires you place hurt monsters in their light
			if placed and main.player.fire_burn > 0.0:
				burn_tick -= delta
				if burn_tick <= 0.0:
					burn_tick = 0.5
					for e in main.query_enemies(position, get_light_radius() * GameData.LIGHT_REACH):
						e.take_damage(main.player.fire_burn * 0.5, Vector2.ZERO)
	if main.boil_seed != last_seed:
		last_seed = main.boil_seed
		queue_redraw()


func _burn_out() -> void:
	fuel = 0.0
	light.visible = false
	main.fires.erase(self)
	for i in GameData.FIRE_ASH:  # Ash, for crafting
		main.drop_component("ash", position + Vector2(18 + i * 10, 12))
	if placed:
		var tw := create_tween()
		tw.tween_interval(8.0)
		tw.tween_property(self, "modulate:a", 0.0, 2.0)
		tw.tween_callback(queue_free)


func _draw() -> void:
	var s := last_seed * 13 + int(position.x)
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 30, 10, 14, 0, 0.0), Color(0, 0, 0, 0.35))
	if not placed:
		for i in 8:  # ring of stones
			var a := TAU * i / 8.0
			var c := Vector2(cos(a) * 24.0, sin(a) * 9.0)
			Scribble.shape(self, Scribble.ellipse(c, 6, 4, 7, i * 3 + int(position.y), 0.2), Color(0.42, 0.41, 0.4), s + i, 1.8, 0.6)
	# Logs / sticks
	var wood := Color(0.36, 0.24, 0.14)
	if not placed:
		Scribble.shape(self, PackedVector2Array([Vector2(-16, -2), Vector2(14, -9), Vector2(16, -4), Vector2(-14, 3)]), wood, s + 20, 2.0)
		Scribble.shape(self, PackedVector2Array([Vector2(-14, -9), Vector2(16, -2), Vector2(14, 3), Vector2(-16, -4)]), wood, s + 21, 2.0)
	else:
		for i in 4:
			var x := -9.0 + i * 6.0
			Scribble.stroke(self, Vector2(x, 2), Vector2(x * 0.3, -16), s + 22 + i, 3.0, wood)
		Scribble.stroke(self, Vector2(-8, -5), Vector2(8, -5), s + 26, 2.0, Color(0.6, 0.15, 0.1))
	if fuel <= 0.0:
		draw_colored_polygon(Scribble.ellipse(Vector2(0, -3), 14, 5, 10, s, 0.2), Color(0.3, 0.3, 0.3))
		return
	# Flames: full size when the fire is fresh, shrinking steadily as its
	# fuel runs down, to a small flicker just before it goes out.
	var size := 0.25 + 0.75 * ratio()
	if placed:
		size *= 0.75
	for layer in 3:
		var col: Color = [Color(0.9, 0.3, 0.08), Color(1.0, 0.6, 0.15), Color(1.0, 0.92, 0.55)][layer]
		var k := (1.0 - layer * 0.28) * size
		var pts := PackedVector2Array()
		var n := 9
		for i in n:
			var a := PI + PI * float(i) / float(n - 1)  # upper half arc
			var r := 14.0 * k
			var up := 1.0 + absf(Scribble.rnd(i, s + layer)) * 1.4
			pts.append(Vector2(cos(a) * r, -6.0 + sin(a) * r * up * 1.6))
		pts.append(Vector2(10.0 * k, -4.0))
		pts.append(Vector2(-10.0 * k, -4.0))
		draw_colored_polygon(pts, col)
