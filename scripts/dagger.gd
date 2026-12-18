class_name Dagger
extends Node2D
## A thrown blade: Thrown Daggers, Fan of Knives knives and Poison Darts.
## Its position is on the ground; it is drawn at hand height.

var main: Node
var runner: SkillRunner
var dir := Vector2.RIGHT
var speed := 560.0
var damage := 10.0
var pierce := 0
var life := 1.1
var tag := "dagger"     # which Whetstone bonus applies: "dagger" or "blade"
var style := "dagger"   # "dagger", "knife" or "dart"
var poison_dps := 0.0
var poison_dur := 0.0
var poison_spread := false
var hit := {}
## Poison Darts: the monster it was thrown at. It steers after it and passes
## through any other monster on the way; if its target dies first it hits
## whatever it meets, like a normal dart.
var target: Enemy = null
## Shared by every dagger of one cast: {"id": sound, "played": bool}. The
## first of them to hit a monster plays the sound; the rest stay quiet.
var cast_sound: Dictionary = {}


func _process(delta: float) -> void:
	if target != null and (not is_instance_valid(target) or target.dead):
		target = null
	if target != null:
		var to_t := target.position - position
		dir = to_t / maxf(to_t.length(), 0.001)
		queue_redraw()
	position += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	for e in main.query_enemies(position, 10.0 if target == null else target.radius + 6.0):
		var id: int = e.get_instance_id()
		if hit.has(id) or (target != null and e != target):
			continue
		hit[id] = true
		if poison_dps > 0.0:
			e.apply_poison(poison_dps, poison_dur, poison_spread)
		if damage > 0.0:
			runner.hit(e, damage, dir * 90.0, tag)
		if not cast_sound.is_empty() and not cast_sound["played"]:
			cast_sound["played"] = true
			main.sfx.play(cast_sound["id"])
		if pierce <= 0:
			queue_free()
			return
		pierce -= 1


func _draw() -> void:
	draw_set_transform(Vector2(0, -24), dir.angle(), Vector2.ONE)
	match style:
		"dart":
			draw_line(Vector2(-8, 0), Vector2(7, 0), Color(0.3, 0.25, 0.2), 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(10, 0), Vector2(6, -2), Vector2(6, 2)]), Color(0.5, 0.95, 0.35))
			draw_line(Vector2(-8, 0), Vector2(-11, -3), Color(0.5, 0.95, 0.35), 1.5)
			draw_line(Vector2(-8, 0), Vector2(-11, 3), Color(0.5, 0.95, 0.35), 1.5)
		"knife":
			var k := PackedVector2Array([Vector2(9, 0), Vector2(-1, -2), Vector2(-1, 2)])
			draw_colored_polygon(k, Color(0.78, 0.8, 0.85))
			k.append(k[0])
			draw_polyline(k, Scribble.INK, 1.2)
			draw_line(Vector2(-1, 0), Vector2(-6, 0), Color(0.25, 0.2, 0.3), 2.5)
		_:
			var blade := PackedVector2Array([Vector2(11, 0), Vector2(-2, -2.5), Vector2(-2, 2.5)])
			draw_colored_polygon(blade, Color(0.85, 0.87, 0.92))
			blade.append(blade[0])
			draw_polyline(blade, Scribble.INK, 1.4)
			draw_line(Vector2(-2, -4.5), Vector2(-2, 4.5), Scribble.INK, 2.0)
			draw_line(Vector2(-2, 0), Vector2(-9, 0), Color(0.35, 0.2, 0.1), 3.0)
