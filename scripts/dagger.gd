class_name Dagger
extends Node2D
## A thrown dagger. Its position is on the ground; it is drawn at hand height.

var main: Node
var dir := Vector2.RIGHT
var speed := 560.0
var damage := 10.0
var pierce := 0
var life := 1.1
var hit := {}


func _process(delta: float) -> void:
	position += dir * speed * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	for e in main.query_enemies(position, 10.0):
		var id: int = e.get_instance_id()
		if hit.has(id):
			continue
		hit[id] = true
		e.take_damage(damage, dir * 90.0)
		if pierce <= 0:
			queue_free()
			return
		pierce -= 1


func _draw() -> void:
	draw_set_transform(Vector2(0, -24), dir.angle(), Vector2.ONE)
	var blade := PackedVector2Array([Vector2(11, 0), Vector2(-2, -2.5), Vector2(-2, 2.5)])
	draw_colored_polygon(blade, Color(0.85, 0.87, 0.92))
	blade.append(blade[0])
	draw_polyline(blade, Scribble.INK, 1.4)
	draw_line(Vector2(-2, -4.5), Vector2(-2, 4.5), Scribble.INK, 2.0)
	draw_line(Vector2(-2, 0), Vector2(-9, 0), Color(0.35, 0.2, 0.1), 3.0)
