class_name Pickup
extends Node2D
## Things to pick up: XP gems, fire kits and food dropped by monsters, and
## items (old chests) lying in the dark or dropped by bosses.

var main: Node
var kind := "gem"  # "gem", "kit", "meat", "orb" (health orb) or "item"
var value := 1
var attracted := false
var seen := false  # chests: once lit by any light, shown on the minimap until picked up
var record = null  # chests: their entry in WorldChunks, which remembers them while far away
var luck := 1.0    # chests: rarity luck of the area they are in
var speed := 0.0
var twinkle: GlowEyes
var t := 0.0


func _ready() -> void:
	t = randf() * 3.0
	if kind == "item":
		# Only a faint glint shows in the dark; the chest itself needs light
		twinkle = GlowEyes.new()
		twinkle.color = Color(1.0, 0.9, 0.5)
		twinkle.points = [Vector2(7, -19)]
		twinkle.size = 1.6
		add_child(twinkle)
		return
	if kind != "gem":
		# Rare drops glimmer a little so they can be spotted in the dark
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m


func _process(delta: float) -> void:
	var p: Player = main.player
	var d := p.position - position
	var dist := d.length()
	if kind == "item":  # no magnet: you have to walk over it
		t += delta
		if not seen and main.is_point_lit(position):
			seen = true
			if record != null:
				main.chunks.mark_seen(record)
		# Chest reveal (Polished Reflector / Lodestone Charm): close chests glint all the time
		var revealed := p.chest_reveal > 0.0 and dist < p.chest_reveal
		twinkle.visible = revealed or fmod(t, 2.4) < 0.35
		var sz := 2.6 if revealed else 1.6
		if twinkle.size != sz:
			twinkle.size = sz
			twinkle.queue_redraw()
		if dist < 26.0:
			_collect(p)
		return
	if not attracted and dist < p.pickup_radius:
		attracted = true
	if attracted:
		speed = minf(speed + 1600.0 * p.pull_mult * delta, 700.0 * p.pull_mult)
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
			var heal := 30.0 * p.food_mult
			p.hp = minf(p.max_hp, p.hp + heal)
			main.hud.toast("+%d Health" % roundi(heal))
		"orb":
			var orb := p.max_hp * GameData.HEALTH_ORB_HEAL
			p.hp = minf(p.max_hp, p.hp + orb)
			main.hud.toast("+%d Health" % roundi(orb))
		"item":
			if record != null:
				main.chunks.mark_taken(record)
			main.queue_item_choice(luck)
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
		"item":  # small iron-bound chest
			draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 16, 5, 10, 0, 0.0), Color(0, 0, 0, 0.35))
			var wood := Color(0.42, 0.27, 0.14)
			Scribble.shape(self, PackedVector2Array([Vector2(-13, 0), Vector2(13, 0), Vector2(13, -13), Vector2(-13, -13)]), wood, 1, 2.0, 0.6)
			Scribble.shape(self, PackedVector2Array([Vector2(-13, -13), Vector2(13, -13), Vector2(11, -20), Vector2(-11, -20)]), wood.lightened(0.1), 2, 2.0, 0.6)
			draw_line(Vector2(-7, 0), Vector2(-7, -20), Scribble.INK, 2.0)
			draw_line(Vector2(7, 0), Vector2(7, -20), Scribble.INK, 2.0)
			draw_rect(Rect2(-2.5, -15, 5, 5), Color(0.85, 0.7, 0.3))
		"orb":  # glowing red health orb
			draw_circle(Vector2(0, -9), 9.0, Color(1.0, 0.2, 0.25, 0.25))
			Scribble.shape(self, Scribble.ellipse(Vector2(0, -9), 6, 6, 10, 6, 0.05), Color(0.95, 0.2, 0.25), 7, 1.5, 0.3)
			draw_circle(Vector2(-2, -11), 1.8, Color(1, 0.8, 0.8))
		"meat":
			Scribble.shape(self, Scribble.ellipse(Vector2(-2, -7), 7, 5, 10, 3, 0.1), Color(0.7, 0.3, 0.25), 4, 1.5)
			Scribble.stroke(self, Vector2(4, -6), Vector2(11, -3), 5, 2.5, Color(0.9, 0.85, 0.75))
