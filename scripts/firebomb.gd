class_name Firebomb
extends Node2D
## A lobbed flask of oil. Bursts on landing and leaves a burning patch.

var main: Node
var start := Vector2.ZERO
var target := Vector2.ZERO
var damage := 18.0
var patch_time := 3.0
var patch_dps := 10.0
var t := 0.0
var dur := 0.6
var height := 0.0


func _process(delta: float) -> void:
	t += delta
	var k := minf(t / dur, 1.0)
	position = start.lerp(target, k)
	height = sin(k * PI) * 90.0
	queue_redraw()
	if k >= 1.0:
		_explode()


func _explode() -> void:
	for e in main.query_enemies(target, 75.0):
		e.take_damage(damage, (e.position - target).normalized() * 120.0)
	var patch := BurnPatch.new()
	patch.main = main
	patch.duration = patch_time
	patch.dps = patch_dps
	patch.position = target
	main.ground_fx.add_child(patch)
	var fx := NovaFx.new()
	fx.max_r = 75.0
	fx.color = Color(1.0, 0.35, 0.1)
	fx.position = target
	main.ground_fx.add_child(fx)
	queue_free()


func _draw() -> void:
	draw_set_transform(Vector2(0, -height), t * 12.0, Vector2.ONE)
	Scribble.shape(self, Scribble.ellipse(Vector2.ZERO, 5, 6, 8, 1, 0.05), Color(0.35, 0.5, 0.35), 2, 1.5, 0.3)
	draw_rect(Rect2(-2, -10, 4, 4), Color(0.45, 0.3, 0.2))
	draw_circle(Vector2(0, -12), 2.0, Color(1.0, 0.8, 0.3))
