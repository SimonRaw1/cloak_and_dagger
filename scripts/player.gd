class_name Player
extends Node2D
## The cloaked wanderer. Holds the torch, health, XP, spells and items.
##
## Art: if res://art/player.png exists it is used instead of the drawn
## placeholder, and animated with a bob/tilt (see the README).

var main: Node

# Health
var max_hp := 100.0
var hp := 100.0
var regen := 0.0
var radius := 13.0
var invuln := 0.0
var hurt_flash := 0.0
var dead := false
## Every bit of damage taken in the last few seconds, for the death screen:
## [time, source, amount, hits]. Steady damage (the dark, flames) from one
## source is merged into one entry per quarter second.
const RECAP_SECONDS := 10.0
var damage_log: Array = []
var killed_by := ""
var armour := 1.0        # share of monster damage you take
var dodge := 0.0         # chance to dodge a monster's hit
var food_mult := 1.0

# Movement
var base_speed := GameData.PLAYER_BASE_SPEED
var speed_mult := 1.0
var dark_speed := 1.0    # extra speed while in darkness
var hit_speed := 0.0     # extra speed for a moment after being hit
var hit_speed_t := 0.0
var velocity := Vector2.ZERO
var facing := 1.0
var walk_t := 0.0
var stride := 0.0

# Pickups
var base_pickup := GameData.BASE_PICKUP_RANGE
var pickup_radius := GameData.BASE_PICKUP_RANGE
var comp_pickup := GameData.COMPONENT_PICKUP_RANGE  # crafting components, grows with pickup range
var pull_mult := 1.0
var xp_mult := 1.0
var xp_part := 0.0
var food_drop_mult := 1.0   # multiplies every monster's food drop chance (Lodestone Charm)
var chest_drop_mult := 1.0  # multiplies every monster's chest drop chance (Lodestone Charm)
var chest_reveal := 0.0
var eye_vis := 1.0       # how big monster eyes glow

# Torch
var torch_max_fuel := GameData.TORCH_MAX_FUEL
var torch_fuel := GameData.TORCH_MAX_FUEL
var torch_burn_rate := 1.0
var torch_radius_mult := 1.0
var full_until := 1.0    # fuel share the light stays full size down to (Glass Lantern)
var brightness := 1.0
var restoke_mult := 1.0
var kill_fuel := 0.0
var dark_mult := 1.0     # darkness damage taken
var wick_dps := 0.0
var wick_radius := 0.6   # share of the light radius that burns
var wick_interval := 0.5
var wick_after := 0.0
var wick_spread := false
var wick_timer := 0.0
var flicker_t := 0.0
var torch_light: PointLight2D

# Fires
var fire_kits := 0  # only found as monster drops (and Flint and Steel)
var fire_duration_mult := 1.0
var fire_radius_mult := 1.0
var kit_chance_mult := 1.0
var fire_heal := 0.0
var fire_aura := 0.0
var fire_burn := 0.0  # Pitch Pot: damage a second to monsters in your placed fires' light
var place_time := GameData.FIRE_PLACE_TIME  # seconds to build a fire

# Spell bonuses from items
var blade_mult := 1.0
var dagger_mult := 1.0
var crit_chance := 0.0
var crit_mult := 1.5
var extra_pierce := 0
var cd_mult := 1.0       # all cooldowns (Time Stone)
var double_cast := 0.0   # chance an attack spell casts twice (Twin Mirror)
var area_mult := 1.0     # radius of area spells (Amplifier Glass)
var burn_attackers := 0.0  # damage a monster that hits you takes (Light Armour)
var damage_mult := 1.0   # all damage you deal (Whetted Edge, crafted at the Camp)
var max_items := GameData.MAX_ITEM_SLOTS  # item slots (Second Satchel adds one)

# Night Cloak
var cloaked := false
var cloak_speed := 1.0

# Darkness
var in_darkness := false
var dark_time := 0.0

# Progress
var xp := 0
var level := 1
var xp_to_next := int(GameData.XP_FIRST * GameData.XP_LEVEL_MULT)
var kills := 0
var rerolls := 3  # level-up rerolls left this run
var skills := {}  # spell id -> state (see Upgrades.new_state)
var items := {}   # item id -> state
var ultimate := ""  # ultimate id, once learned
var ult_state := {}
var frenzy_move := 1.0  # Shadow Frenzy move speed while it's active
# Shadow Step: a quick dash from dash_from to dash_to (dash_t counts up to DASH_TIME)
const DASH_TIME := 0.43
const DASH_SAFE_AFTER := 0.5  # no damage of any kind during the dash and this long after
var blur_t := 0.0  # Blur: seconds left of being unhittable by monsters
var step_immune := 0.0
var dashing := false
var stun_t := 0.0  # seconds left stunned: you can't move
var dash_from := Vector2.ZERO
var dash_to := Vector2.ZERO
var dash_t := 0.0
var _ghost_t := 0.0

var skill_runner: SkillRunner
var sprite: Sprite2D


## The chosen class's base stats (GameData.CLASSES[...]["stats"]).
func class_stats() -> Dictionary:
	return GameData.CLASSES[GameData.selected_class]["stats"]


func _ready() -> void:
	var cs := class_stats()
	base_speed = cs["speed"]
	max_hp = cs["hp"]
	hp = max_hp
	# Crafted at the Camp: things you start each run with
	rerolls += int(Stash.craft_total("rerolls"))
	fire_kits += int(Stash.craft_total("kits"))
	max_items = GameData.MAX_ITEM_SLOTS + int(Stash.craft_total("slots"))
	torch_light = GameData.make_light(float(class_stats().get("torch_radius", GameData.TORCH_BASE_RADIUS)), Color(1.0, 0.72, 0.42), 1.15)
	add_child(torch_light)
	skill_runner = SkillRunner.new()
	skill_runner.player = self
	skill_runner.main = main
	add_child(skill_runner)
	if ResourceLoader.exists("res://art/player.png"):
		sprite = Sprite2D.new()
		sprite.texture = load("res://art/player.png")
		var s := 60.0 / float(sprite.texture.get_height())
		sprite.scale = Vector2(s, s)
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5)
		add_child(sprite)
	recalc()


func add_skill(id: String) -> void:
	skills[id] = Upgrades.new_state(GameData.SKILLS[id])


## Whether a spell type may go in the last spell slot (GameData.UTILITY_TYPES).
static func is_utility(id: String) -> bool:
	return GameData.SKILLS[id].get("type", "") in GameData.UTILITY_TYPES


## Your spells by slot, "" for an empty one. The last slot holds the first
## defence, movement or utility spell you learned; the rest fill the others.
func spell_slots() -> Array:
	var last := ""
	var normal := []
	for id in skills:
		if last == "" and is_utility(id):
			last = id
		else:
			normal.append(id)
	while normal.size() < GameData.MAX_SKILL_SLOTS - 1:
		normal.append("")
	normal.append(last)
	return normal


## Whether there's a free slot this new spell can go in.
func can_learn(id: String) -> bool:
	var slots := spell_slots()
	if is_utility(id) and slots.back() == "":
		return true
	return slots.slice(0, -1).has("")


func add_item(id: String) -> void:
	items[id] = Upgrades.new_state(GameData.ITEMS[id])
	if id == "flint":
		fire_kits += int(items[id]["v"]["kits"])
	recalc()


## Shadow Step: dash to `to` over DASH_TIME, fast at first and easing in at
## the end, so it reads as a quick lunge rather than a jump cut.
func start_dash(to: Vector2) -> void:
	dashing = true
	dash_from = position
	dash_to = to
	dash_t = 0.0
	_ghost_t = 0.0
	if absf(to.x - position.x) > 1.0:
		facing = signf(to.x - position.x)
	step_immune = DASH_TIME + DASH_SAFE_AFTER


func _dash(delta: float) -> void:
	dash_t = minf(dash_t + delta, DASH_TIME)
	var k := dash_t / DASH_TIME
	position = dash_from.lerp(dash_to, 1.0 - pow(1.0 - k, 3.0))  # ease out
	# Fading shadow copies of you along the way
	_ghost_t -= delta
	if _ghost_t <= 0.0:
		_ghost_t = 0.03
		var g := DashGhost.new()
		g.facing = facing
		g.position = position
		main.fx_layer.add_child(g)
	if dash_t >= DASH_TIME:
		dashing = false
		position = MapLayout.resolve(position, radius)  # safety: never end inside anything


## The total of a stat from the upgrades crafted at the Camp.
func _cr(stat: String) -> float:
	return Stash.craft_total(stat)


## A number from an item you hold, or `default` if you don't have it.
func _iv(id: String, stat: String, default: float) -> float:
	if not items.has(id):
		return default
	return float(items[id]["v"][stat])


## Recomputes stats from items, and from the upgrades crafted at the Camp
## (Stash.craft_total). Call after any item changes.
func recalc() -> void:
	torch_burn_rate = GameData.TORCH_BURN_MULT / (_iv("oil", "burn_time", 1.0) * _iv("lantern", "burn_time", 1.0) * (1.0 + _cr("burn")))
	var new_fuel := GameData.TORCH_MAX_FUEL * _iv("oil", "max_fuel", 1.0)
	torch_fuel += maxf(0.0, new_fuel - torch_max_fuel)
	torch_max_fuel = new_fuel
	kill_fuel = _iv("oil", "kill_fuel", 0.0)
	restoke_mult = _iv("oil", "restoke", 1.0)
	dark_mult = _iv("oil", "dark_resist", 1.0) * _iv("stew", "dark_resist", 1.0) * _iv("lantern", "dark_resist", 1.0)
	torch_radius_mult = _iv("lens", "radius", 1.0) * _iv("lantern", "radius", 1.0) * (1.0 + _cr("light"))
	brightness = _iv("lens", "brightness", 1.0) * _iv("lantern", "brightness", 1.0)
	full_until = maxf(0.05, _iv("lantern", "full_until", 1.0))
	fire_radius_mult = _iv("lens", "fire_radius", 1.0)
	chest_reveal = _iv("lens", "chest_reveal", 0.0) + _iv("charm", "chest_reveal", 0.0)
	eye_vis = _iv("lens", "eyes", 1.0)
	wick_dps = _iv("wick", "dps", 0.0)
	wick_radius = 0.6 * _iv("wick", "radius", 1.0)
	wick_interval = _iv("wick", "tick", 0.5)
	wick_after = _iv("wick", "afterburn", 0.0)
	wick_spread = _iv("wick", "spread", 0.0) > 0.0
	fire_duration_mult = 1.0
	kit_chance_mult = _iv("flint", "kit_chance", 1.0)
	fire_heal = _iv("pouch", "fire_heal", 0.0) + _cr("fire_heal")
	fire_aura = 0.0
	fire_burn = _iv("pitch", "fire_burn", 0.0)
	place_time = GameData.FIRE_PLACE_TIME * _iv("flint", "place_time", 1.0)
	cd_mult = 1.0 - minf(_iv("timestone", "cdr", 0.0) + _cr("cdr"), 0.6)
	double_cast = _iv("mirror", "double", 0.0)
	area_mult = _iv("amp", "area", 1.0)
	burn_attackers = _iv("armor", "burn", 0.0)
	speed_mult = _iv("boots", "speed", 1.0) * (1.0 + _cr("speed"))
	dark_speed = _iv("boots", "dark_speed", 1.0)
	hit_speed = _iv("boots", "hit_speed", 0.0)
	dodge = _iv("shimmer", "dodge", 0.0)
	var cs := class_stats()
	var level_hp := float(cs.get("hp_per_level", 0.0)) * (level - 1)
	var new_max := (float(cs["hp"]) + level_hp + _iv("stew", "hp_bonus", 0.0) + _cr("hp")) * _iv("stew", "hp_mult", 1.0)
	hp += maxf(0.0, new_max - max_hp)
	max_hp = new_max
	hp = minf(hp, max_hp)
	regen = float(cs["regen"]) + _iv("stew", "regen", 0.0)
	food_mult = _iv("stew", "food", 1.0) * (1.0 + _cr("food"))
	# Armour is percent less damage from monsters, capped at 80%
	armour = maxf(0.2, 1.0 - (float(cs["armour"]) + _cr("armour")) / 100.0 - _iv("armor", "armour", 0.0)) * _iv("stew", "armour", 1.0)
	pickup_radius = base_pickup * _iv("charm", "pickup", 1.0) * (1.0 + _cr("pickup"))
	comp_pickup = GameData.COMPONENT_PICKUP_RANGE * _iv("charm", "pickup", 1.0) * (1.0 + _cr("pickup"))
	xp_mult = _iv("charm", "xp", 1.0) * (1.0 + _cr("xp"))
	pull_mult = _iv("charm", "pull", 1.0)
	food_drop_mult = 1.0
	chest_drop_mult = _iv("charm", "chest_drop", 1.0)
	blade_mult = _iv("whetstone", "blade", 1.0) * _iv("whetstone", "damage", 1.0)
	dagger_mult = _iv("whetstone", "dagger", 1.0) * _iv("whetstone", "damage", 1.0)
	# Crits: the class's own chance and damage, plus Whetstone on top
	crit_chance = float(cs.get("crit_chance", 0.0)) / 100.0 + _iv("whetstone", "crit", 0.0) + _cr("crit")
	damage_mult = 1.0 + _cr("damage")
	crit_mult = float(cs.get("crit_damage", 150.0)) / 100.0 + _iv("whetstone", "crit_dmg", 0.0)
	extra_pierce = int(_iv("whetstone", "pierce", 0.0))


func torch_ratio() -> float:
	return clampf(torch_fuel / torch_max_fuel, 0.0, 1.0)


## How far the torch light reaches right now. Shrinks as fuel runs low
## (with a Glass Lantern, only once fuel drops below its threshold).
func get_torch_radius() -> float:
	if torch_fuel <= 0.0:
		return 0.0
	var k := clampf(torch_ratio() / maxf(full_until, 0.01), 0.0, 1.0)
	return float(class_stats().get("torch_radius", GameData.TORCH_BASE_RADIUS)) * torch_radius_mult * (0.35 + 0.65 * k)


## How far direct attacks reach: the clearly lit part of your torch light.
func light_reach() -> float:
	return get_torch_radius() * GameData.LIGHT_REACH


func _process(delta: float) -> void:
	# Movement
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var spd := base_speed * speed_mult
	if in_darkness:
		spd *= dark_speed
	if hit_speed_t > 0.0:
		hit_speed_t -= delta
		spd *= 1.0 + hit_speed
	if cloaked:
		spd *= cloak_speed
	spd *= frenzy_move
	spd = minf(spd, base_speed * (1.0 + GameData.MAX_SPEED_BONUS))
	# Stunned (the Night Horror's Charge): can't move for a moment
	if stun_t > 0.0:
		stun_t -= delta
		input = Vector2.ZERO
	velocity = input * spd
	if dashing:
		_dash(delta)
	else:
		# In small steps, so a long frame can't carry you through a rock or tree
		var move := velocity * delta
		var steps := maxi(1, int(ceil(move.length() / (radius * 0.5))))
		for i in steps:
			position = MapLayout.resolve(position + move / steps, radius)  # walls, groves, rocks and the forest edge
	if absf(input.x) > 0.1 and not dashing:
		facing = signf(input.x)
	var moving := input.length() > 0.1
	stride = move_toward(stride, 1.0 if moving else 0.0, delta * 6.0)
	walk_t += delta * 11.0 * stride

	_update_torch(delta)
	_update_darkness(delta)

	invuln = maxf(0.0, invuln - delta)
	step_immune = maxf(0.0, step_immune - delta)
	blur_t = maxf(0.0, blur_t - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	modulate = Color(1.0, 0.35, 0.35) if hurt_flash > 0.0 else Color.WHITE
	if cloaked:
		modulate.a = 0.35
	elif blur_t > 0.0:
		modulate.a = 0.6

	if sprite:
		# One image, animated with code: hop, waddle and flip.
		var hop := absf(sin(walk_t)) * stride
		sprite.position.y = -hop * 4.0
		sprite.rotation = sin(walk_t) * 0.08 * stride
		sprite.flip_h = facing < 0.0
	queue_redraw()


func _update_torch(delta: float) -> void:
	torch_fuel = maxf(0.0, torch_fuel - torch_burn_rate * delta)

	# Getting close to any lit fire (world or placed) restokes the torch to full at once.
	var near_fire := false
	for f in main.fires:
		if not f.is_lit():
			continue
		var d := position.distance_to(f.position)
		if d < f.get_light_radius() * 0.6 * restoke_mult:
			torch_fuel = torch_max_fuel
		if d < f.get_light_radius() * 0.6:
			near_fire = true
	# Ember Pouch: heal near any lit fire
	if fire_heal > 0.0 and near_fire:
		hp = minf(max_hp, hp + fire_heal * delta)

	flicker_t += delta
	var r := get_torch_radius()
	torch_light.visible = r > 0.0 and not cloaked  # Night Cloak hides your light
	var flick := 1.0 + sin(flicker_t * 13.0) * 0.025 + sin(flicker_t * 7.3) * 0.03
	torch_light.texture_scale = maxf(r, 1.0) * flick / 128.0
	torch_light.energy = (0.75 + 0.45 * torch_ratio()) * brightness
	torch_light.position = Vector2(19.0 * facing, -50.0)

	# Brimstone Wick: the torch light itself burns nearby monsters.
	if wick_dps > 0.0 and r > 0.0:
		wick_timer -= delta
		if wick_timer <= 0.0:
			wick_timer = wick_interval
			for e in main.query_enemies(position, r * wick_radius):
				e.last_wick = main.elapsed
				e.take_damage(wick_dps * wick_interval, Vector2.ZERO)
				if (wick_after > 0.0 or wick_spread) and is_instance_valid(e) and not e.dead:
					e.apply_burn(wick_dps, wick_after + 0.6, wick_spread)


func _update_darkness(delta: float) -> void:
	in_darkness = not main.is_point_lit(position)
	if in_darkness:
		dark_time += delta
		hurt(GameData.dark_dps(main.elapsed, dark_time) * dark_mult * delta, "The darkness")
	else:
		dark_time = 0.0
		hp = minf(max_hp, hp + regen * delta)


## A hit from a monster: its touch, or a boss's beam, moon or charge.
## Afterwards nothing can hit you for HIT_SAFE_TIME, and that same monster
## can't (with any attack) for SAME_MOB_HIT_GAP.
## Returns true if the hit landed (not blocked by a moment of safety or dodged).
func take_hit(amount: float, from: Node = null, source := "") -> bool:
	if invuln > 0.0 or step_immune > 0.0 or blur_t > 0.0 or dead:
		return false
	if from is Enemy:
		if main.elapsed < from.next_hit:
			return false
		from.next_hit = main.elapsed + GameData.SAME_MOB_HIT_GAP
	invuln = GameData.HIT_SAFE_TIME
	if dodge > 0.0 and randf() < dodge:
		main.hud.toast("Dodged!")
		return false
	hurt_flash = 0.2
	hit_speed_t = 1.5
	main.sfx.play("player_hit")
	if source == "":
		source = Enemy.NAMES.get(from.kind, "a monster") if from is Enemy else "something"
	hurt(amount * armour, source, true)
	skill_runner.on_player_hit()
	# Light Armour: the monster that hit you catches fire
	if burn_attackers > 0.0 and from is Enemy and not from.dead:
		from.apply_burn(burn_attackers / 2.0, 2.0, false)
	return true


## Raw damage with no invulnerability (used by darkness).
func hurt(amount: float, source := "something", hit := false) -> void:
	if dead or step_immune > 0.0:
		return
	_log_damage(minf(amount, hp), source, hit)
	hp -= amount
	if hp <= 0.0:
		hp = 0.0
		dead = true
		killed_by = source
		main.game_over()


func _log_damage(amount: float, source: String, hit: bool) -> void:
	var now: float = main.elapsed
	var last: Array = damage_log.back() if not damage_log.is_empty() else []
	if not hit and not last.is_empty() and last[1] == source and last[3] == 0 and now - last[0] < 0.25:
		last[2] += amount
	else:
		damage_log.append([now, source, amount, 1 if hit else 0])
	while not damage_log.is_empty() and now - damage_log[0][0] > RECAP_SECONDS:
		damage_log.pop_front()


## The last few seconds of damage, added up per source, most first:
## [{"source", "amount", "hits"}].
func damage_recap() -> Array:
	var by: Dictionary = {}
	for d in damage_log:
		if main.elapsed - d[0] > RECAP_SECONDS:
			continue
		var r: Dictionary = by.get(d[1], {"source": d[1], "amount": 0.0, "hits": 0})
		r["amount"] += d[2]
		r["hits"] += d[3]
		by[d[1]] = r
	var out: Array = by.values()
	out.sort_custom(func(a, b): return a["amount"] > b["amount"])
	return out


func add_xp(amount: int) -> void:
	xp_part += amount * xp_mult
	var whole := int(xp_part)
	xp_part -= whole
	xp += whole
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = int((GameData.XP_BASE + GameData.XP_PER_LEVEL * level + pow(level, GameData.XP_CURVE)) * GameData.XP_LEVEL_MULT)
		recalc()  # the class's max health per level
		main.queue_level_up(level)


# ---------------------------------------------------------------- drawing --

const CLOAK := Color(0.24, 0.25, 0.27)
const CLOAK_DARK := Color(0.16, 0.16, 0.18)


func _draw() -> void:
	# Building a fire: a ring above your head fills up
	if main.placing_t >= 0.0:
		var k := clampf(main.placing_t / maxf(place_time, 0.01), 0.0, 1.0)
		draw_arc(Vector2(0, -78), 11, 0, TAU, 24, Color(0, 0, 0, 0.55), 5.0)
		draw_arc(Vector2(0, -78), 11, -PI / 2, -PI / 2 + TAU * k, 24, Color(1.0, 0.6, 0.2), 4.0)
	if blur_t > 0.0:
		_draw_blur()
	if sprite:
		return
	var s: int = main.boil_seed * 7
	var hop := absf(sin(walk_t)) * 3.0 * stride
	var tilt := sin(walk_t) * 0.05 * stride

	# Shadow on the ground
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 15, 5, 12, 1, 0.0), Color(0, 0, 0, 0.35))

	draw_set_transform(Vector2(0, -hop), tilt, Vector2(facing, 1))

	# Legs: thin, spindly, swinging while walking
	for side in [-1.0, 1.0]:
		var phase: float = walk_t + (0.0 if side < 0.0 else PI)
		var hip := Vector2(side * 4.0, -14.0)
		var foot := Vector2(side * 4.0 + sin(phase) * 7.0 * stride, hop - maxf(0.0, cos(phase)) * 3.0 * stride)
		Scribble.stroke(self, hip, foot, s + int(side * 3.0), 2.5)

	# Tattered cloak
	var cloak := PackedVector2Array([
		Vector2(-13, -12), Vector2(-8, -8), Vector2(-4, -12), Vector2(0, -7), Vector2(4, -12),
		Vector2(8, -8), Vector2(13, -12), Vector2(9, -36), Vector2(0, -42), Vector2(-9, -36),
	])
	Scribble.shape(self, cloak, CLOAK, s + 11, 2.5, 0.9)
	Scribble.stroke(self, Vector2(-2, -38), Vector2(-4, -12), s + 12, 1.2, Color(0.1, 0.1, 0.12))

	# Hood, shadowed face and eyes
	Scribble.shape(self, Scribble.ellipse(Vector2(0, -45), 10, 11, 12, s + 13, 0.08), CLOAK_DARK, s + 14)
	draw_colored_polygon(Scribble.ellipse(Vector2(3, -43), 5.5, 6, 10, s + 15, 0.1), Color(0.03, 0.03, 0.04))
	draw_circle(Vector2(2.0, -44), 1.4, Color(0.95, 0.9, 0.7))
	draw_circle(Vector2(6.0, -44), 1.4, Color(0.95, 0.9, 0.7))
	Scribble.stroke(self, Vector2(-1, -55), Vector2(-7, -61), s + 16, 2.0)  # hood point

	# Arm and torch
	Scribble.stroke(self, Vector2(6, -32), Vector2(15, -30), s + 17, 3.0, CLOAK_DARK)
	Scribble.stroke(self, Vector2(15, -27), Vector2(19, -46), s + 18, 3.0, Color(0.35, 0.22, 0.12))
	if torch_fuel > 0.0:
		var r := torch_ratio()
		var fl := 1.0 + sin(flicker_t * 20.0) * 0.12
		Scribble.shape(self, Scribble.ellipse(Vector2(19, -51), (3.5 + 2.5 * r) * fl, (6.0 + 4.0 * r) * fl, 9, s + 19, 0.25),
			Color(1.0, 0.55, 0.15), s + 20, 1.2, 0.5)
		draw_colored_polygon(Scribble.ellipse(Vector2(19, -50), 2.0 + 1.2 * r, 3.0 + 2.0 * r, 8, s + 21, 0.2), Color(1.0, 0.95, 0.6))
	else:
		draw_circle(Vector2(19, -47), 2.5, Color(0.15, 0.1, 0.08))

	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## Blur: shaky pale-blue copies of you, sliding from side to side.
func _draw_blur() -> void:
	var fade := clampf(blur_t / 0.2, 0.0, 1.0)  # fades as it runs out
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var off := side * (9.0 + 8.0 * floorf(i / 2.0) + sin(flicker_t * 38.0 + i * 1.7) * 4.0)
		var col := Color(0.55, 0.78, 1.0, (0.5 if i < 2 else 0.28) * fade)
		draw_set_transform(Vector2(off, 0), 0, Vector2(facing, 1))
		draw_colored_polygon(DashGhost.BODY, col)
		draw_circle(Vector2(0, -45), 10.5, col)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## A fading purple silhouette of you (cloak and hood), left behind by Shadow Step.
class DashGhost extends Node2D:
	const LIFE := 0.28
	const BODY: PackedVector2Array = [
		Vector2(-13, -12), Vector2(-8, -8), Vector2(-4, -12), Vector2(0, -7), Vector2(4, -12),
		Vector2(8, -8), Vector2(13, -12), Vector2(9, -36), Vector2(0, -42), Vector2(-9, -36)]
	var facing := 1.0
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		if t >= LIFE:
			queue_free()
			return
		queue_redraw()
	func _draw() -> void:
		var col := Color(0.42, 0.32, 0.78, 0.5 * (1.0 - t / LIFE))
		draw_set_transform(Vector2.ZERO, 0, Vector2(facing, 1))
		draw_colored_polygon(BODY, col)
		draw_circle(Vector2(0, -45), 10.5, col)
