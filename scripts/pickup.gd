class_name Pickup
extends Node2D
## Things monsters drop: XP gems, fire kits and food.

var main: Node
var kind := "gem"  # "gem", "kit" or "meat"
var value := 1
var attracted := false
var speed := 0.0


func _ready() -> void:
	if kind != "gem":
		# Rare drops glimmer a little so they can be spotted in the dark
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m


func _process(delta: float) -> void:
	var p: Player = main.player
	var d := p.position - position
	var dist := d.length()
	if not attracted and dist < p.pickup_radius:
		attracted = true
	if attracted:
		speed = minf(speed + 1600.0 * delta, 700.0)
		position += d / maxf(dist, 0.01) * minf(speed * delta, dist)
		if dist < 18.0:
			_collect(p)


func _collect(p: Player) -> void:
	match kind:
		"gem":
			p.add_xp(value)
		"kit":
			p.fire_kits += 1
			main.hud.toast("+1 Fire kit  (press E to place)")
		"meat":
			p.hp = minf(p.max_hp, p.hp + 30.0)
			main.hud.toast("+30 Health")
	main.pickups.erase(self)
	queue_free()


func _draw() -> void:
	match kind:
		"gem":
			var col := Color(0.55, 0.8, 1.0)
			if value >= 5:
				col = Color(0.85, 0.45, 1.0)
			elif value >= 2:
				col = Color(0.5, 1.0, 0.6)
			var sz := 4.0 + minf(value, 10) * 0.4
			var pts := PackedVector2Array([Vector2(0, -sz * 2), Vector2(sz, -sz), Vector2(0, 0), Vector2(-sz, -sz)])
			Scribble.shape(self, pts, col, value, 1.5, 0.4)
			draw_line(Vector2(0, -sz * 2), Vector2(0, 0), Color(1, 1, 1, 0.5), 1.0)
		"kit":
			for i in 3:
				Scribble.stroke(self, Vector2(-8, -3 - i * 3), Vector2(8, -5 - i * 3), i, 3.0, Color(0.45, 0.3, 0.15))
			draw_line(Vector2(0, -2), Vector2(0, -12), Color(0.8, 0.15, 0.1), 2.0)
		"meat":
			Scribble.shape(self, Scribble.ellipse(Vector2(-2, -7), 7, 5, 10, 3, 0.1), Color(0.7, 0.3, 0.25), 4, 1.5)
			Scribble.stroke(self, Vector2(4, -6), Vector2(11, -3), 5, 2.5, Color(0.9, 0.85, 0.75))
