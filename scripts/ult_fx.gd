class_name UltFx
extends Node2D
## Effects for the Rogue ultimates:
##   "rain":  one dagger falling from the sky; it hurts monsters where it lands
##   "cloud": Toxic Cloud, poisoning every monster inside it
##   "night": Nightfall's dark ring that follows the player
##   "zone":  Dagger Rain's circle on the ground, fixed where it was cast

var main: Node
var runner: SkillRunner
var mode := "rain"
var damage := 25.0
var radius := 200.0
var duration := 6.0
var t := 0.0
var tick := 0.0


func _ready() -> void:
	# Dagger Rain keeps going where you cast it, even once that spot is dark,
	# so its circle and daggers glow faintly instead of being shaded black
	if mode == "zone" or mode == "rain":
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m


func _process(delta: float) -> void:
	t += delta
	match mode:
		"rain":
			if t >= 0.22:
				main.sfx.play("dagger_rain")
				for e in main.query_enemies(position, 26.0):
					runner.hit(e, damage, Vector2.ZERO, "dagger")
				queue_free()
				return
		"cloud":
			if t >= duration:
				queue_free()
				return
			tick -= delta
			if tick <= 0.0:
				tick = 0.5
				for e in main.query_enemies(position, radius):
					e.apply_poison(damage * main.player.dagger_mult, 1.0, false)
			modulate.a = clampf((duration - t) / 0.6, 0.0, 1.0) * clampf(t / 0.3, 0.0, 1.0)
		"zone":
			if t >= duration:
				queue_free()
				return
			modulate.a = clampf((duration - t) / 0.3, 0.0, 1.0) * clampf(t / 0.15, 0.0, 1.0)
		"night":
			position = main.player.position
			if t >= duration:
				queue_free()
				return
			modulate.a = clampf((duration - t) / 0.4, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	match mode:
		"rain":
			var k := t / 0.22
			var y := lerpf(-260.0, -10.0, k)
			draw_line(Vector2(0, y - 16), Vector2(0, y), Color(0.85, 0.87, 0.92), 3.0)
			draw_line(Vector2(-4, y - 16), Vector2(4, y - 16), Scribble.INK, 2.0)
			draw_arc(Vector2.ZERO, 10.0 * k, 0, TAU, 16, Color(0, 0, 0, 0.3 * k), 2.0)
		"zone":
			# A faint steel-blue disc with a ring that slowly turns
			draw_circle(Vector2.ZERO, radius, Color(0.6, 0.65, 0.8, 0.08))
			for i in 12:
				var a0 := TAU * i / 12.0 + t * 0.6
				draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / 24.0, 6, Color(0.82, 0.86, 0.95, 0.55), 2.0)
			draw_arc(Vector2.ZERO, radius * 0.97, 0, TAU, 48, Color(0.75, 0.8, 0.92, 0.18), 1.0)
		"cloud":
			for i in 16:
				var ang := TAU * i / 16.0 + t * 0.25 * (1.0 if i % 2 == 0 else -1.0)
				var p := Vector2.from_angle(ang) * radius * (0.3 + 0.5 * absf(Scribble.rnd(i, 11)))
				p.y *= 0.55
				draw_circle(p + Vector2(0, -16), radius * 0.32, Color(0.4, 0.75, 0.25, 0.2))
		"night":
			var r: float = main.player.light_reach()
			draw_arc(Vector2.ZERO, r, 0, TAU, 64, Color(0.35, 0.2, 0.65, 0.55), 6.0, true)
			draw_circle(Vector2.ZERO, r, Color(0.2, 0.1, 0.35, 0.12))
