class_name BladeTrail
extends Node2D
## Shadow Step's trail of blades: hurts (and can slow) monsters standing on it.

var main: Node
var runner: SkillRunner
var a := Vector2.ZERO
var b := Vector2.ZERO
var dps := 2.0
var duration := 2.0
var slow := 0.0
var t := 0.0
var tick := 0.0


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	tick -= delta
	if tick <= 0.0:
		tick = 0.25
		var seen := {}
		var steps := int(ceil(a.distance_to(b) / 20.0))
		for k in steps + 1:
			for e in main.query_enemies(a.lerp(b, float(k) / maxf(1.0, float(steps))), 18.0):
				var id: int = e.get_instance_id()
				if seen.has(id):
					continue
				seen[id] = true
				if slow > 0.0:
					e.apply_slow(slow, 1.5)
				runner.hit(e, dps * 0.25, Vector2.ZERO, "blade")
	modulate.a = clampf((duration - t) / 0.4, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var d := b - a
	var n := int(d.length() / 14.0)
	var dir := d.normalized()
	for i in n + 1:
		var p := a + dir * (float(i) * 14.0) + dir.orthogonal() * Scribble.rnd(i, 3) * 6.0
		var ang := dir.angle() + Scribble.rnd(i, 9) * 0.8
		var tip := p + Vector2.from_angle(ang - PI * 0.5) * 8.0
		draw_line(p, tip, Color(0.55, 0.45, 0.8), 2.0, true)
		draw_line(p, tip, Scribble.INK, 0.8, true)
