class_name Fountain
extends Node2D
## An old round stone fountain, drawn flat on the ground. Nobody can walk
## through it (MapLayout blocks the whole circle).

var radius := 380.0
var t := 0.0
var last_seed := -1
var main: Node


func _process(delta: float) -> void:
	t += delta
	if main and main.boil_seed != last_seed:
		last_seed = main.boil_seed
		queue_redraw()


func _draw() -> void:
	var s := last_seed
	var r := radius
	draw_colored_polygon(Scribble.ellipse(Vector2(0, 10), r + 10, r + 10, 48, 0, 0.0), Color(0, 0, 0, 0.35))
	# Stone rim
	Scribble.shape(self, Scribble.ellipse(Vector2.ZERO, r, r, 48, 3, 0.015), Color(0.42, 0.41, 0.4), s, 4.0, 1.5)
	for i in 24:
		var a := TAU * i / 24.0
		Scribble.stroke(self, Vector2.from_angle(a) * (r - 30), Vector2.from_angle(a) * r, s + i, 1.6, Scribble.INK, 1.0)
	# Dark still water
	Scribble.shape(self, Scribble.ellipse(Vector2.ZERO, r - 30, r - 30, 44, 7, 0.01), Color(0.1, 0.16, 0.2), s + 50, 3.0, 1.0)
	for i in 5:
		var rr := (r - 60) * (0.3 + 0.15 * i) + sin(t * 0.8 + i) * 6.0
		draw_arc(Vector2.ZERO, rr, 0, TAU, 40, Color(0.35, 0.45, 0.5, 0.12), 2.0, true)
	# Middle basin and a worn statue
	Scribble.shape(self, Scribble.ellipse(Vector2.ZERO, 70, 70, 20, 9, 0.05), Color(0.45, 0.44, 0.42), s + 60, 3.0, 1.0)
	Scribble.shape(self, Scribble.ellipse(Vector2.ZERO, 46, 46, 16, 10, 0.05), Color(0.14, 0.2, 0.24), s + 61, 2.0, 0.8)
	Scribble.shape(self, PackedVector2Array([Vector2(-12, 8), Vector2(12, 8), Vector2(8, -40), Vector2(14, -58),
		Vector2(0, -72), Vector2(-14, -58), Vector2(-8, -40)]), Color(0.5, 0.5, 0.47), s + 62, 2.4, 1.0)
