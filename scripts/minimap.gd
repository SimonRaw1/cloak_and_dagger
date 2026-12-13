class_name Minimap
extends Control
## A small map in the corner. It only shows the land you can walk on and
## where you are: no fires, items or monsters, so you still have to explore.

const SIZE := 170.0

var main: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var p: Player = main.player
	if p == null:
		return
	var pad := 8.0
	var area := SIZE - pad * 2.0
	var w := GameData.WORLD_HALF
	# Frame
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.05, 0.04, 0.04, 0.8))
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.55, 0.45, 0.32), false, 2.0)
	# The land you can walk on, edged by the forest wall
	var land := Rect2(Vector2(pad, pad), Vector2(area, area))
	draw_rect(land, Color(0.22, 0.2, 0.15))
	draw_rect(land, Color(0.1, 0.16, 0.1), false, 3.0)
	# You: a dot with a small mark showing which way you face
	var k := (p.position + Vector2(w, w)) / (w * 2.0)
	var pos := Vector2(pad, pad) + k * area
	draw_circle(pos, 5.0, Color(0, 0, 0, 0.6))
	draw_circle(pos, 3.5, Color(1.0, 0.85, 0.5))
	draw_line(pos, pos + Vector2(7.0 * p.facing, 0), Color(1.0, 0.85, 0.5), 2.0)
