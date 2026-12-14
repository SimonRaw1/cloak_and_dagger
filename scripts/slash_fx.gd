class_name SlashFx
extends Node2D
## Short-lived marks: the Backstab slash on a monster ("slash"), and the
## smear of shadow Shadow Step leaves where you blinked ("step").

var mode := "slash"
var flip := 1.0
var a := Vector2.ZERO  # step: start and end, in world space
var b := Vector2.ZERO
var t := 0.0
var dur := 0.3


func _process(delta: float) -> void:
	t += delta
	if t >= dur:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := t / dur
	var al := 1.0 - k
	if mode == "step":
		var d := (b - a)
		var n := d.normalized().orthogonal()
		for i in 3:
			var o := n * (float(i) - 1.0) * 7.0 + Vector2(0, -30)
			draw_line(a + o + d * k * 0.5, b + o, Color(0.35, 0.25, 0.55, al * 0.7), 5.0 - i, true)
		return
	# Two quick crossing cuts
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var p0 := Vector2(-14 * flip, -12 * s)
		var p1 := Vector2(14 * flip, 12 * s)
		draw_line(p0, p0.lerp(p1, minf(1.0, k * 3.0)), Color(1.0, 0.95, 0.9, al), 3.0, true)
		draw_line(p0, p0.lerp(p1, minf(1.0, k * 3.0)), Color(0.8, 0.1, 0.1, al * 0.7), 1.2, true)
