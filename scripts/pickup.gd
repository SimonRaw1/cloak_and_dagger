class_name Pickup
extends Node2D
## Things to pick up: XP gems, fire kits and food dropped by monsters, and
## items (old chests) lying in the dark or dropped by bosses, and crafting
## components ("comp": lying beside debris, or dropped by monsters).

var main: Node
var kind := "gem"  # "gem", "kit", "meat", "orb" (health orb), "magnet" (lodestone), "item" or "comp"
var comp := ""     # components: which one (GameData.COMPONENTS)
var value := 1
var attracted := false
var seen := false  # chests: once lit by any light, shown on the minimap until picked up
var record = null  # chests: their entry in WorldChunks, which remembers them while far away
var luck := 1.0    # chests: rarity luck of the area they are in
var speed := 0.0
var twinkle: GlowEyes
var open_t := -1.0  # chests: time since the lid started opening (-1 = shut)
var t := 0.0


func _ready() -> void:
	t = randf() * 3.0
	if kind == "item":
		# Only a faint glint shows in the dark; the chest itself needs light
		twinkle = GlowEyes.new()
		twinkle.color = Color(1.0, 0.9, 0.5)
		twinkle.points = [Vector2(9, -25)]
		twinkle.size = 1.6
		add_child(twinkle)
		add_child(ChestSparkle.new())
		return
	if kind == "comp":
		if GameData.COMPONENTS[comp]["rarity"] == "rare":
			# Rare ones glint in the dark like chests
			twinkle = GlowEyes.new()
			twinkle.color = GameData.COMPONENTS[comp]["color"].lightened(0.3)
			twinkle.points = [Vector2(0, -6)]
			twinkle.size = 1.8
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
	if kind == "comp":  # slides to you once you're close, like XP
		if twinkle != null:
			t += delta
			twinkle.visible = fmod(t, 2.0) < 0.4
			if not seen and main.is_point_lit(position):
				seen = true
				if record != null:
					main.chunks.mark_seen_comp(record)
		if not attracted and dist < p.comp_pickup:
			attracted = true
		if attracted:
			speed = minf(speed + 1600.0 * p.pull_mult * delta, 700.0 * p.pull_mult)
			position += d / maxf(dist, 0.01) * minf(speed * delta, dist)
			if dist < 18.0:
				_collect(p)
		return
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
		# Close enough: the lid swings open, then the item choice comes up
		if open_t < 0.0 and dist < GameData.CHEST_PICKUP_RANGE:
			open_t = 0.0
			main.sfx.play("chest_open")
		if open_t >= 0.0:
			open_t += delta
			queue_redraw()
			if open_t >= CHEST_OPEN_TIME + CHEST_OPEN_HOLD:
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
	if is_queued_for_deletion():  # already picked up this frame
		return
	match kind:
		"gem":
			p.add_xp(value)
		"kit":
			p.fire_kits += 1
			main.hud.pickup_toast("+1 Fire kit  (press E to place)")
		"meat":
			var heal := p.max_hp * GameData.FOOD_HEAL * p.food_mult
			p.hp = minf(p.max_hp, p.hp + heal)
			main.hud.pickup_toast("+%d Health" % roundi(heal))
		"orb":
			var orb := p.max_hp * GameData.HEALTH_ORB_HEAL
			p.hp = minf(p.max_hp, p.hp + orb)
			main.hud.pickup_toast("+%d Health" % roundi(orb))
		"magnet":
			# Every XP gem, health orb and piece of food nearby flies to you
			var r2 := GameData.MAGNET_RANGE * GameData.MAGNET_RANGE
			for pk in main.pickups:
				if pk != self and pk.kind in ["gem", "orb", "meat"] and pk.position.distance_squared_to(p.position) <= r2:
					pk.attracted = true
			main.hud.pickup_toast("Lodestone! Everything nearby flies to you")
		"item":
			if record != null:
				main.chunks.mark_taken(record)
			main.queue_item_choice(luck)
			if randf() < GameData.CHEST_EMBER_CHANCE:
				main.drop_component("ember", position + Vector2(22, 6))
		"comp":
			if record != null:
				main.chunks.mark_comp_taken(record)
			Stash.add(comp, 1)
			main.hud.comp_toast(comp)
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
		"item":  # small iron-bound chest, drawn a bit bigger than life
			draw_set_transform(Vector2.ZERO, 0, Vector2(CHEST_SCALE, CHEST_SCALE))
			draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 16, 5, 10, 0, 0.0), Color(0, 0, 0, 0.35))
			var wood := Color(0.42, 0.27, 0.14)
			Scribble.shape(self, PackedVector2Array([Vector2(-13, 0), Vector2(13, 0), Vector2(13, -13), Vector2(-13, -13)]), wood, 1, 2.0, 0.6)
			draw_line(Vector2(-7, 0), Vector2(-7, -13), Scribble.INK, 2.0)
			draw_line(Vector2(7, 0), Vector2(7, -13), Scribble.INK, 2.0)
			_draw_lid(wood)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		"magnet":  # a dark lodestone with a silver glint, iron filings clinging to it
			draw_circle(Vector2(0, -8), 12.0, Color(0.6, 0.75, 1.0, 0.2))
			Scribble.shape(self, PackedVector2Array([Vector2(-8, -2), Vector2(-9, -11), Vector2(-2, -16), Vector2(7, -14), Vector2(9, -5), Vector2(4, 0)]), Color(0.28, 0.3, 0.36), 9, 1.5, 0.4)
			draw_line(Vector2(-3, -12), Vector2(3, -13), Color(0.85, 0.9, 1.0), 1.5)
			for v in [Vector2(-10, -6), Vector2(10, -9), Vector2(-5, -17), Vector2(6, 1)]:
				draw_line(v, v * 1.25 + Vector2(0, -1), Color(0.7, 0.72, 0.78), 1.0)
		"orb":  # glowing red health orb
			draw_circle(Vector2(0, -9), 9.0, Color(1.0, 0.2, 0.25, 0.25))
			Scribble.shape(self, Scribble.ellipse(Vector2(0, -9), 6, 6, 10, 6, 0.05), Color(0.95, 0.2, 0.25), 7, 1.5, 0.3)
			draw_circle(Vector2(-2, -11), 1.8, Color(1, 0.8, 0.8))
		"comp":
			_draw_comp()
		"meat":
			Scribble.shape(self, Scribble.ellipse(Vector2(-2, -7), 7, 5, 10, 3, 0.1), Color(0.7, 0.3, 0.25), 4, 1.5)
			Scribble.stroke(self, Vector2(4, -6), Vector2(11, -3), 5, 2.5, Color(0.9, 0.85, 0.75))


const CHEST_OPEN_TIME := 0.3   # s for the lid to swing open
const CHEST_OPEN_HOLD := 0.1   # s it stays open, glowing, before the item choice


## The chest's lid: shut, or swinging back on its hinge (the top back edge,
## y -20) as it opens, with gold light spilling out of the open chest.
func _draw_lid(wood: Color) -> void:
	var k := 0.0
	if open_t >= 0.0:
		k = clampf(open_t / CHEST_OPEN_TIME, 0.0, 1.0)
		k = 1.0 - pow(1.0 - k, 3.0)  # quick at first, settling at the end
	if k <= 0.0:
		Scribble.shape(self, PackedVector2Array([Vector2(-13, -13), Vector2(13, -13), Vector2(11, -20), Vector2(-11, -20)]), wood.lightened(0.1), 2, 2.0, 0.6)
		draw_line(Vector2(-7, -13), Vector2(-7, -20), Scribble.INK, 2.0)
		draw_line(Vector2(7, -13), Vector2(7, -20), Scribble.INK, 2.0)
		draw_rect(Rect2(-2.5, -15, 5, 5), Color(0.85, 0.7, 0.3))
		draw_line(Vector2(-11, -20), Vector2(11, -20), Color(0.95, 0.78, 0.35), 1.5)
		return
	# The open mouth of the chest, dark inside with gold glowing up out of it
	var mouth := PackedVector2Array([Vector2(-13, -13), Vector2(13, -13), Vector2(11, -20), Vector2(-11, -20)])
	draw_colored_polygon(mouth, Color(0.12, 0.07, 0.04))
	draw_colored_polygon(PackedVector2Array([Vector2(-9, -14), Vector2(9, -14), Vector2(8, -19), Vector2(-8, -19)]), Color(1.0, 0.8, 0.3, 0.8 * k))
	draw_polyline(PackedVector2Array([mouth[0], mouth[1], mouth[2], mouth[3], mouth[0]]), Scribble.INK, 2.0)
	# Light rising from it
	var glow := Color(1.0, 0.85, 0.4, 0.35 * k)
	draw_colored_polygon(PackedVector2Array([Vector2(-8, -18), Vector2(8, -18), Vector2(14, -18 - 22 * k), Vector2(-14, -18 - 22 * k)]), glow)
	# The lid, swung back: its tip goes from the front edge (y -13) up over the hinge
	var ang := k * 1.9
	var tip := -20.0 + 7.0 * cos(ang) - 14.0 * sin(ang)
	var w := 11.0 + 2.0 * sin(ang)
	var lid := PackedVector2Array([Vector2(-11, -20), Vector2(11, -20), Vector2(w, tip), Vector2(-w, tip)])
	var face := wood.lightened(0.1) if cos(ang) > 0.0 else wood.darkened(0.25)  # its underside once it's past upright
	draw_colored_polygon(lid, face)
	draw_polyline(PackedVector2Array([lid[0], lid[1], lid[2], lid[3], lid[0]]), Scribble.INK, 2.0)
	draw_line(Vector2(-11, tip), Vector2(11, tip), Color(0.95, 0.78, 0.35), 1.5)
	# A burst of sparkle as it finishes opening
	if open_t > CHEST_OPEN_TIME * 0.6:
		var b := clampf((open_t - CHEST_OPEN_TIME * 0.6) / (CHEST_OPEN_TIME * 0.4 + CHEST_OPEN_HOLD), 0.0, 1.0)
		var a := sin(b * PI)
		for i in 6:
			var dir := Vector2.from_angle(-PI * (0.15 + 0.7 * i / 5.0))
			var at := Vector2(0, -20) + dir * (8.0 + 18.0 * b)
			var r := 1.5 + 2.5 * a
			draw_line(at - Vector2(r, 0), at + Vector2(r, 0), Color(1, 0.95, 0.6, a), 1.2)
			draw_line(at - Vector2(0, r), at + Vector2(0, r), Color(1, 0.95, 0.6, a), 1.2)


## A small crafting component on the ground, by its look (GameData.COMPONENTS).
func _draw_comp() -> void:
	var s := int(position.x * 7.0 + position.y)
	# A soft pale ring under it, so it stands out from the twigs and pebbles
	# drawn on the ground, then the thing itself a bit bigger than life
	draw_colored_polygon(Scribble.ellipse(Vector2(0, -2), 17, 8, 14, 0, 0.0), Color(1.0, 0.95, 0.75, 0.13))
	draw_arc(Vector2(0, -2), 15.0, 0.0, TAU, 20, Color(1.0, 0.95, 0.75, 0.25), 1.2)
	draw_set_transform(Vector2.ZERO, 0, Vector2(1.4, 1.4))
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 8, 3, 8, 0, 0.0), Color(0, 0, 0, 0.3))
	draw_look(self, comp, s)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Draws a component by its look on any canvas item, around (0, -5).
## Also used for the icons in the HUD's list of what you've found this run.
static func draw_look(ci: CanvasItem, id: String, s: int) -> void:
	var c: Color = GameData.COMPONENTS[id]["color"]
	match GameData.COMPONENTS[id]["look"]:
		"stick":
			Scribble.stroke(ci, Vector2(-9, -1), Vector2(9, -5), s, 2.4, c)
			Scribble.stroke(ci, Vector2(2, -3), Vector2(6, -9), s + 1, 1.4, c)
		"stone":
			Scribble.shape(ci, Scribble.ellipse(Vector2(0, -4), 6, 4.5, 8, s, 0.2), c, s, 1.5, 0.5)
		"fibre":
			for i in 4:
				Scribble.stroke(ci, Vector2(-8, -2 - i * 2), Vector2(8, -4 - i * 2 + i % 2 * 2), s + i, 1.3, c)
		"shard":
			Scribble.shape(ci, PackedVector2Array([Vector2(-6, -1), Vector2(-1, -12), Vector2(6, -3), Vector2(1, 0)]), c, s, 1.4, 0.4)
		"pile":
			ci.draw_colored_polygon(Scribble.ellipse(Vector2(0, -2), 8, 4, 8, s, 0.25), c)
		"plate":
			Scribble.shape(ci, Scribble.ellipse(Vector2(0, -4), 8, 5, 8, s, 0.1), c, s, 1.5, 0.5)
			Scribble.stroke(ci, Vector2(-6, -4), Vector2(6, -4), s + 1, 1.0, c.lightened(0.3))
		"fang":
			Scribble.shape(ci, PackedVector2Array([Vector2(-4, -2), Vector2(4, -2), Vector2(1, -13)]), c, s, 1.3, 0.4)
		"patch":
			Scribble.shape(ci, PackedVector2Array([Vector2(-8, -1), Vector2(7, -2), Vector2(8, -9), Vector2(-6, -10)]), c, s, 1.5, 0.5)
		"bone":
			Scribble.stroke(ci, Vector2(-8, -3), Vector2(8, -6), s, 3.4, c)
			for e in [Vector2(-8, -3), Vector2(8, -6)]:
				ci.draw_circle(e + Vector2(0, -2), 2.4, c)
				ci.draw_circle(e + Vector2(0, 2), 2.4, c)
		"blob":
			Scribble.shape(ci, Scribble.ellipse(Vector2(0, -4), 5, 4, 8, s, 0.25), c, s, 1.3, 0.4)
			ci.draw_circle(Vector2(-2, -6), 1.2, Color(1, 0.9, 0.6))
		"bar":
			Scribble.shape(ci, PackedVector2Array([Vector2(-9, -2), Vector2(0, -5), Vector2(9, -1), Vector2(9, -4), Vector2(0, -8), Vector2(-9, -5)]), c, s, 1.3, 0.4)
		"nugget":
			ci.draw_circle(Vector2(0, -5), 9.0, Color(c.r, c.g, c.b, 0.2))
			Scribble.shape(ci, Scribble.ellipse(Vector2(0, -5), 5, 4, 7, s, 0.3), c, s, 1.4, 0.4)
		"wisp":
			ci.draw_circle(Vector2(0, -7), 9.0, Color(c.r, c.g, c.b, 0.25))
			Scribble.shape(ci, Scribble.ellipse(Vector2(0, -7), 5, 6, 8, s, 0.35), c, s, 1.2, 0.3)

const CHEST_SCALE := 1.3


## Little four-point sparkles that wink on and off round a chest, so it
## stands out once your light reaches it.
class ChestSparkle extends Node2D:
	const COUNT := 5
	var spots := []

	func _ready() -> void:
		# Unshaded, so they glitter even at the dim edge of your light
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		for i in COUNT:
			spots.append({"t": randf() * 1.3, "pos": _spot()})

	func _spot() -> Vector2:
		return Vector2(randf_range(-20.0, 20.0), randf_range(-32.0, -2.0))

	func _process(delta: float) -> void:
		for sp in spots:
			sp["t"] += delta
			if sp["t"] > 1.3:
				sp["t"] -= 1.3
				sp["pos"] = _spot()
		queue_redraw()

	func _draw() -> void:
		for sp in spots:
			var k: float = sp["t"] / 0.7  # each sparkle lasts 0.7 s, then rests
			if k >= 1.0:
				continue
			var a := sin(k * PI)
			var r := 2.5 + 6.0 * a
			var c := Color(1.0, 0.9, 0.55, a * 0.85)
			var at: Vector2 = sp["pos"]
			draw_line(at - Vector2(r, 0), at + Vector2(r, 0), c, 1.5)
			draw_line(at - Vector2(0, r), at + Vector2(0, r), c, 1.5)
			draw_circle(at, 1.2 + a, Color(1, 1, 0.9, a))
