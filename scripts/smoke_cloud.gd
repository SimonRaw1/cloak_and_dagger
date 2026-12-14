class_name SmokeCloud
extends Node2D
## Smoke Bomb's cloud. Monsters inside lose track of you and run out of it;
## with the damage upgrade, each monster that touches it is hurt once.

var main: Node
var radius := 130.0
var duration := 2.0
var flee := 1.0   # how fast monsters run out, times their normal speed
var touch := 0.0  # damage to each monster that touches the smoke
var t := 0.0
var touched := {}


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	for e in main.query_enemies(position, radius):
		e.flee_from = position
		e.flee_t = 0.25
		e.flee_mult = flee
		var id: int = e.get_instance_id()
		if touch > 0.0 and not touched.has(id):
			touched[id] = true
			e.take_damage(touch, Vector2.ZERO)
	modulate.a = clampf((duration - t) / 0.5, 0.0, 1.0) * clampf(t / 0.15, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	for i in 14:
		var ang := TAU * i / 14.0 + t * 0.3 * (1.0 if i % 2 == 0 else -1.0)
		var r := radius * (0.35 + 0.45 * absf(Scribble.rnd(i, 7)))
		var p := Vector2.from_angle(ang) * r
		p.y *= 0.55
		draw_circle(p + Vector2(0, -20), radius * 0.38, Color(0.55, 0.56, 0.6, 0.22))
	draw_circle(Vector2(0, -20), radius * 0.5, Color(0.6, 0.6, 0.65, 0.25))
