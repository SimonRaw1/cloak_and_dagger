class_name RazorWake
extends Node2D
## Razor Wake: a mat of spikes thrown out behind you, lying across your path
## so whatever chases you has to cross it. `position` is its middle; it runs
## `length` px side to side (across `dir`, the way back) and `width` px deep.
## It unrolls quickly from the middle out, then hurts every monster whose
## body is on it, 4 times a second, and with the Barbed card slows them too.

const UNROLL := 0.18  # s to roll all the way out
const TICK := 0.25

var main: Node
var runner: SkillRunner
var dir := Vector2.LEFT
var length := 220.0
var width := 40.0
var dps := 9.0
var duration := 4.0
var slow := 0.0
var t := 0.0
var tick := UNROLL  # first hit once it has rolled out


func _ready() -> void:
	rotation = dir.orthogonal().angle()  # its long side runs across your path


## How far it has rolled out so far (px).
func _reach() -> float:
	return length * clampf(t / UNROLL, 0.0, 1.0)


## Monsters whose body overlaps the mat as it lies now.
func on_mat() -> Array:
	var out := []
	var reach := _reach()
	for e in main.query_enemies(position, reach * 0.5 + width):
		var local: Vector2 = (e.position - position).rotated(-rotation)
		var r: float = e.radius
		if absf(local.x) <= reach * 0.5 + r and absf(local.y) <= width * 0.5 + r:
			out.append(e)
	return out


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	tick -= delta
	if tick <= 0.0:
		tick = TICK
		for e in on_mat():
			if slow > 0.0:
				e.apply_slow(slow, TICK + 0.1)
			runner.hit(e, dps * TICK, Vector2.ZERO, "blade")
	modulate.a = clampf((duration - t) / 0.4, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var reach := _reach()
	var hw := width * 0.5
	# The mat: dark woven strip with a frayed ink edge
	var h := reach * 0.5
	var mat := PackedVector2Array([Vector2(-h, -hw), Vector2(h, -hw), Vector2(h, hw), Vector2(-h, hw)])
	draw_colored_polygon(mat, Color(0.16, 0.12, 0.1, 0.9))
	mat.append(mat[0])
	draw_polyline(mat, Scribble.INK, 1.6)
	draw_line(Vector2(-h, -hw + 3), Vector2(h, -hw + 3), Color(0.3, 0.24, 0.2), 1.0)
	draw_line(Vector2(-h, hw - 3), Vector2(h, hw - 3), Color(0.3, 0.24, 0.2), 1.0)
	# Rows of spikes standing up from it
	var rows := maxi(2, int(width / 14.0))
	var cols := int(length / 13.0)
	for i in cols:
		for j in rows:
			var p := Vector2(-length * 0.5 + 7.0 + i * 13.0 + (6.0 if j % 2 == 1 else 0.0), -hw + width * (j + 0.5) / rows)
			if absf(p.x) > h - 3.0:
				continue
			var tip := p + Vector2(Scribble.rnd(i * 7 + j, 5) * 1.5, -6.0).rotated(-rotation)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-2.2, 0).rotated(-rotation), p + Vector2(2.2, 0).rotated(-rotation), tip]), Color(0.78, 0.8, 0.85))
			draw_line(p, tip, Scribble.INK, 0.8)
