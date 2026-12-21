class_name SkillRunner
extends Node2D
## Fires the player's spells automatically. Spell names, starting numbers and
## upgrades are in GameData.SKILLS; the current numbers of each spell you own
## are in player.skills[id]["v"].
##
## Range: direct attacks (Thrown Daggers, Backstab, Poison Darts) only target
## monsters inside your torch light (player.light_reach()). A bigger light
## reaches further, and with no light they can't fire. Area spells (Shadow
## Blades, Fan of Knives, Smoke Bomb) reach past your light.

var player: Player
var main: Node
var timers := {}
## The full cooldown each spell started on its last cast (0 while it is only
## waiting for a target). The HUD shades icons by timers / cd_full.
var cd_full := {}
var orbit_angle := 0.0
var orbit_hits := {}  # enemy instance id -> time it was last cut
var time := 0.0
var cloak_left := 0.0
var frenzy_left := 0.0   # Shadow Frenzy time left
var storm_left := 0.0    # Blade Storm time left
var storm_tick := 0.0
var storm_angle := 0.0
var night_left := 0.0    # Nightfall time left
var night_tick := 0.0
var rain_left := 0.0      # Dagger Rain: seconds of rain left
var rain_acc := 0.0       # daggers owed (rate x time), one falls per whole one
var rain_center := Vector2.ZERO  # where the rain's circle is (it never moves)


func has(id: String) -> bool:
	return player.skills.has(id)


## The current numbers of a spell you own.
func v(id: String) -> Dictionary:
	return player.skills[id]["v"]


## False while Night Cloak hides you, unless you have Cloaked attack.
## Only stops *new* casts: cooldowns keep counting down while you're hidden,
## and a spell that comes off cooldown waits for the cloak to end, then fires.
## Shadow Blades and anything already running (Blade Storm, Dagger Rain,
## Nightfall, Toxic Cloud, Shadow Frenzy, daggers in flight) carry on.
## Seconds left on a spell that is running with its cooldown still to come
## (Night Cloak's cooldown starts once you reappear). 0 if none.
func active_left(id: String) -> float:
	if id == "cloak":
		return maxf(cloak_left, 0.0)
	if id == "blur":
		return player.blur_t
	return 0.0


func can_attack() -> bool:
	return not player.cloaked or (has("cloak") and int(v("cloak")["attack"]) > 0)


## Counts a spell's cooldown down. True when it's ready AND you're able to
## cast (not hidden by Night Cloak); otherwise it stays ready and waits.
func _ready_timer(id: String, delta: float) -> bool:
	timers[id] = maxf(float(timers.get(id, 0.5)) - delta, 0.0)
	return timers[id] <= 0.0 and can_attack()


## Deals spell damage: adds Whetstone bonuses and critical hits.
func hit(e: Enemy, dmg: float, kb: Vector2, tag: String) -> void:
	if tag == "blade":
		dmg *= player.blade_mult
	elif tag == "dagger":
		dmg *= player.dagger_mult
	if player.crit_chance > 0.0 and randf() < player.crit_chance:
		dmg *= player.crit_mult
	e.take_damage(dmg, kb)


## Living monsters inside your light, nearest first.
func targets_in_light() -> Array:
	var r := player.light_reach()
	if r <= 0.0:
		return []
	var list: Array = main.query_enemies(player.position, r).filter(func(e): return e.shadow_t <= 0.0)  # Shadow Cloak hides them
	list.sort_custom(func(a, b): return a.position.distance_squared_to(player.position) < b.position.distance_squared_to(player.position))
	return list


## A spell's cooldown after Time Stone.
func _cd(s: Dictionary) -> float:
	return float(s["cooldown"]) * player.cd_mult


## An area spell's radius after Amplifier Glass.
func _rad(s: Dictionary) -> float:
	return float(s["radius"]) * player.area_mult


## Time Stone's double cast: after a real cast, maybe cast it once more.
const DOUBLE_CASTS := {"dagger": "_daggers", "backstab": "_backstab", "poison": "_poison", "fan": "_fan", "grenade": "_grenade"}
var double_queue := {}  # spell id -> seconds until its second cast
var recasting := false


func _after_cast(id: String) -> void:
	if not recasting and player.double_cast > 0.0 and randf() < player.double_cast:
		double_queue[id] = 0.15


func _run_double_casts(delta: float) -> void:
	for id in double_queue.keys():
		double_queue[id] -= delta
		if double_queue[id] > 0.0:
			continue
		double_queue.erase(id)
		if not can_attack():
			continue
		# Cast again without touching the cooldown the first cast started
		var t: float = timers.get(id, 0.0)
		var full: float = cd_full.get(id, 0.0)
		recasting = true
		timers[id] = 0.0
		call(DOUBLE_CASTS[id], 0.0)
		timers[id] = t
		cd_full[id] = full
		recasting = false


func _process(delta: float) -> void:
	time += delta
	_run_double_casts(delta)
	if player.ultimate != "":
		_ultimate(delta)
	# Shadow Frenzy: every other spell recharges faster
	var sd := delta
	if frenzy_left > 0.0:
		sd *= float(player.ult_state["v"]["speed"])
	if has("dagger"): _daggers(sd)
	if has("orbit"): _orbit(sd)
	if has("backstab"): _backstab(sd)
	if has("poison"): _poison(sd)
	if has("fan"): _fan(sd)
	if has("grenade"): _grenade(sd)
	if has("wake"): _wake(sd)
	if has("step"):
		if step_active:
			_step_cuts()  # the player has moved this frame: cut along it
			step_active = player.dashing
		_step(sd)
	if has("smoke"): timers["smoke"] = maxf(0.0, float(timers.get("smoke", 0.0)) - sd)
	if has("blur"): timers["blur"] = maxf(0.0, float(timers.get("blur", 0.0)) - sd)
	if has("cloak"): _cloak(sd)
	if has("nova"): _nova(sd)
	if has("bomb"): _bomb(sd)
	queue_redraw()


# ------------------------------------------------------------ ultimates --

func _ultimate(delta: float) -> void:
	var id := player.ultimate
	var s: Dictionary = player.ult_state["v"]
	_ult_running(delta, s)
	if not _ready_timer("ult", delta):
		return
	var def: Dictionary = GameData.ULTIMATES[id]
	# Wait until there is something to use it on
	if def["range"] == "light":
		if targets_in_light().is_empty():
			timers["ult"] = 0.2
			cd_full["ult"] = 0.0  # just waiting for a target: no cooldown shadow
			return
	elif main.query_enemies(player.position, 350.0).is_empty():
		timers["ult"] = 0.2
		cd_full["ult"] = 0.0  # just waiting for a target: no cooldown shadow
		return
	timers["ult"] = maxf(3.0, _cd(s))
	cd_full["ult"] = timers["ult"]
	main.hud.toast(def["name"] + "!")
	match id:
		"blade_storm":
			storm_left = float(s["duration"])
		"assassinate":
			_assassinate(s)
		"nightfall":
			night_left = float(s["duration"])
			var fx := UltFx.new()
			fx.main = main
			fx.runner = self
			fx.mode = "night"
			fx.duration = night_left
			main.ground_fx.add_child(fx)
		"toxic_cloud":
			var c := UltFx.new()
			c.main = main
			c.runner = self
			c.mode = "cloud"
			c.damage = s["damage"]
			c.radius = _rad(s)
			c.duration = s["duration"]
			c.position = player.position
			main.ground_fx.add_child(c)
		"dagger_rain":
			# A fixed circle on the strongest monster in your light. It stays
			# there for the whole rain and hits whatever is in it, light or dark.
			var target := _strongest_in_light()
			rain_center = target.position if target != null else player.position
			rain_left = float(s["duration"])
			rain_acc = 1.0  # the first dagger falls straight away
			var zone := UltFx.new()
			zone.main = main
			zone.runner = self
			zone.mode = "zone"
			zone.radius = _rad(s)
			zone.duration = rain_left + 0.25
			zone.position = rain_center
			main.ground_fx.add_child(zone)
		"frenzy":
			frenzy_left = float(s["duration"])


## Ultimates that last a while (storm, nightfall, rain, frenzy).
func _ult_running(delta: float, s: Dictionary) -> void:
	if storm_left > 0.0:
		storm_left -= delta
		storm_tick -= delta
		if storm_tick <= 0.0:
			storm_tick = 0.15
			storm_angle += 0.35
			main.sfx.play("blade_storm")
			var n := int(s["count"])
			for i in n:
				_throw(Vector2.from_angle(storm_angle + TAU * i / n), {"damage": s["damage"], "style": "knife",
					"tag": "blade", "speed": 480.0, "life": 0.6, "pierce": int(s["pierce"]) + player.extra_pierce})
	if night_left > 0.0:
		night_left -= delta
		night_tick -= delta
		if night_tick <= 0.0:
			night_tick = 0.25
			for e in targets_in_light():
				e.apply_slow(float(s["slow"]), 0.5)
				hit(e, float(s["damage"]) * 0.25, Vector2.ZERO, "")
	if rain_left > 0.0:
		rain_left -= delta
		rain_acc += float(s["rate"]) * delta
		var r := _rad(s)
		while rain_acc >= 1.0:
			rain_acc -= 1.0
			# Each dagger falls on a monster inside the circle (any of them, lit
			# or not), or on an empty spot in it if there are none
			var land := rain_center + Vector2.from_angle(randf() * TAU) * r * sqrt(randf())
			var inside: Array = main.query_enemies(rain_center, r)
			if not inside.is_empty():
				land = inside.pick_random().position
			var fx := UltFx.new()
			fx.main = main
			fx.runner = self
			fx.mode = "rain"
			fx.damage = s["damage"]
			fx.position = land
			main.fx_layer.add_child(fx)
		# Gathering rain: every drop lying in the circle flies to you
		if int(s.get("gather", 0)) > 0:
			for pk in main.ground_fx.get_children():
				if pk is Pickup and pk.kind != "item" and not pk.attracted and pk.position.distance_to(rain_center) < r:
					pk.attracted = true
			for pk in main.pickups:
				if is_instance_valid(pk) and pk.kind != "item" and not pk.attracted and pk.position.distance_to(rain_center) < r:
					pk.attracted = true
		if rain_left <= 0.0:
			rain_acc = 0.0
	if frenzy_left > 0.0:
		frenzy_left -= delta
		player.frenzy_move = float(s["move"])
		if frenzy_left <= 0.0:
			player.frenzy_move = 1.0


func _assassinate(s: Dictionary) -> void:
	var list := targets_in_light()
	list.sort_custom(func(a, b):
		var ab := 1 if a.kind == "horror" else 0
		var bb := 1 if b.kind == "horror" else 0
		if ab != bb:
			return ab > bb
		return a.max_hp > b.max_hp)
	for i in mini(int(s["count"]), list.size()):
		var e: Enemy = list[i]
		var fx := SlashFx.new()
		fx.position = e.position + Vector2(0, -e.radius)
		fx.flip = e.facing
		main.fx_layer.add_child(fx)
		hit(e, s["damage"], Vector2.ZERO, "dagger")
		# Execute (Legendary): finish off weakened monsters, but not bosses
		if int(s["execute"]) > 0 and is_instance_valid(e) and not e.dead and e.kind != "horror" and e.hp < e.max_hp * 0.25:
			e.take_damage(e.hp + 1.0, Vector2.ZERO)


# ------------------------------------------------------------ the spells --

func _throw(dir: Vector2, s: Dictionary) -> Dagger:
	var d := Dagger.new()
	d.main = main
	d.runner = self
	d.dir = dir
	d.position = player.position
	for k in s:
		d.set(k, s[k])
	main.fx_layer.add_child(d)
	return d


func _daggers(delta: float) -> void:
	if not _ready_timer("dagger", delta):
		return
	var s := v("dagger")
	var targets := targets_in_light()
	if targets.is_empty():
		timers["dagger"] = 0.1
		cd_full["dagger"] = 0.0  # just waiting for a target: no cooldown shadow
		return
	timers["dagger"] = maxf(0.15, _cd(s))
	cd_full["dagger"] = timers["dagger"]
	_after_cast("dagger")
	var reach := player.light_reach()
	var n := int(s["count"])
	var sound := {"id": "dagger_hit", "played": false}  # one hit sound per cast
	for i in n:
		# Each dagger goes for a different monster while there are enough
		var t: Enemy = targets[mini(i, targets.size() - 1)]
		var dir := (t.position - player.position).normalized()
		if i >= targets.size():
			dir = dir.rotated((float(i - targets.size() + 1)) * 0.18 * (1.0 if i % 2 == 0 else -1.0))
		_throw(dir, {"damage": s["damage"], "pierce": int(s["pierce"]) + player.extra_pierce,
			"tag": "dagger", "life": reach / 560.0 + 0.25, "cast_sound": sound})


## Shadow Blades circle at a fixed distance that nothing changes (more blades,
## items or upgrades). Each blade cuts along its whole length: anything
## between you and the blade's tip is hit, even a monster right on top of you.
const BLADE_RING := 70.0   # where the blades are drawn
const BLADE_REACH := 82.0  # the blades' outer tips
const BLADE_WIDTH := 6.0   # half the blade's width, for hits


func orbit_radius() -> float:
	return BLADE_RING


func _orbit(delta: float) -> void:
	var s := v("orbit")
	orbit_angle += delta * float(s["spin"])
	# Shadow Blades keep cutting while you're cloaked
	var n := int(s["count"])
	var near: Array = main.query_enemies(player.position, BLADE_REACH + 40.0)
	for i in n:
		var a := orbit_angle + TAU * i / n
		var dir := Vector2(cos(a), sin(a))
		var tip := player.position + dir * BLADE_REACH
		for e in near:
			if e.dead:
				continue
			var closest := Geometry2D.get_closest_point_to_segment(e.position, player.position, tip)
			if closest.distance_to(e.position) > e.radius + BLADE_WIDTH:
				continue
			var id: int = e.get_instance_id()
			if time - float(orbit_hits.get(id, -10.0)) > 0.45:
				orbit_hits[id] = time
				var away: Vector2 = (e.position - player.position)
				var kb_dir := away.normalized() if away.length() > 1.0 else dir
				# "knockback" is how far (px) a hit pushes a monster back
				hit(e, s["damage"], kb_dir * Enemy.knock_speed(float(s["knockback"])), "blade")
				main.sfx.play("blade_hit")
	if orbit_hits.size() > 600:
		orbit_hits.clear()


func _backstab(delta: float) -> void:
	if not _ready_timer("backstab", delta):
		return
	var s := v("backstab")
	var list := targets_in_light()
	if list.is_empty():
		timers["backstab"] = 0.1
		cd_full["backstab"] = 0.0  # just waiting for a target: no cooldown shadow
		return
	timers["backstab"] = maxf(0.3, _cd(s))
	cd_full["backstab"] = timers["backstab"]
	_after_cast("backstab")
	main.sfx.play("backstab_hit")
	_sort_strongest(list)
	for i in mini(int(s["count"]), list.size()):
		var e: Enemy = list[i]
		hit(e, s["damage"], Vector2.ZERO, "dagger")
		var fx := SlashFx.new()
		fx.position = e.position + Vector2(-e.facing * e.radius * 0.6, -e.radius)
		fx.flip = e.facing
		main.fx_layer.add_child(fx)


## Strongest first: bosses, then the highest max health.
func _sort_strongest(list: Array) -> void:
	list.sort_custom(func(a, b):
		var ab := 1 if a.kind == "horror" else 0
		var bb := 1 if b.kind == "horror" else 0
		if ab != bb:
			return ab > bb
		return a.max_hp > b.max_hp)


func _strongest_in_light() -> Enemy:
	var list := targets_in_light()
	if list.is_empty():
		return null
	_sort_strongest(list)
	return list[0]


func _poison(delta: float) -> void:
	if not _ready_timer("poison", delta):
		return
	var s := v("poison")
	var targets := targets_in_light()
	if targets.is_empty():
		timers["poison"] = 0.1
		cd_full["poison"] = 0.0  # just waiting for a target: no cooldown shadow
		return
	timers["poison"] = maxf(0.2, _cd(s))
	cd_full["poison"] = timers["poison"]
	_after_cast("poison")
	# The highest max health monster in your light (bosses first) that isn't
	# poisoned yet, then the next highest; one with a dart already on its way
	# counts as poisoned. Once every monster in light is poisoned, the
	# strongest of them. Extra darts go to the next in line. Each dart flies
	# after its own monster and passes through the others.
	_sort_strongest(targets)
	var now: float = main.elapsed
	var fresh := targets.filter(func(e): return e.poison_t <= 0.0 and e.dart_due < now)
	var poisoned := targets.filter(func(e): return not (e.poison_t <= 0.0 and e.dart_due < now))
	targets = fresh + poisoned
	var reach := player.light_reach()
	var sound := {"id": "poison_hit", "played": false}  # one hit sound per cast
	for i in mini(int(s["count"]), targets.size()):
		var t: Enemy = targets[i]
		var flight := t.position.distance_to(player.position) / 620.0
		t.dart_due = now + flight + 0.1
		var d := _throw((t.position - player.position).normalized(), {
			"damage": 0.0, "style": "dart", "speed": 620.0, "life": reach / 620.0 + 0.6,
			"poison_dps": float(s["damage"]) * player.dagger_mult, "poison_dur": s["duration"],
			"poison_spread": int(s["spread"]) > 0, "cast_sound": sound})
		d.target = t


func _fan(delta: float) -> void:
	if not _ready_timer("fan", delta):
		return
	var s := v("fan")
	timers["fan"] = maxf(0.4, _cd(s))
	cd_full["fan"] = timers["fan"]
	_after_cast("fan")
	var n := int(s["count"])
	main.sfx.play("fan_knives")
	var off := randf() * TAU
	for i in n:
		_throw(Vector2.from_angle(off + TAU * i / n), {"damage": s["damage"], "style": "knife", "tag": "blade",
			"speed": 480.0, "life": _rad(s) / 480.0, "pierce": int(s["pierce"]) + player.extra_pierce})


## Razor Wake: a spiked mat thrown down behind you, lying across the way
## you're moving. It waits while you stand still (there's no "behind" then).
func _wake(delta: float) -> void:
	if not _ready_timer("wake", delta):
		return
	if player.velocity.length() < 10.0:
		timers["wake"] = 0.1
		cd_full["wake"] = 0.0
		return
	var s := v("wake")
	timers["wake"] = maxf(0.4, _cd(s))
	cd_full["wake"] = timers["wake"]
	var m := RazorWake.new()
	m.main = main
	m.runner = self
	m.dir = -player.velocity.normalized()  # pointing back the way you came
	m.length = float(s["length"]) * float(s["size"]) * player.area_mult
	m.width = float(s["width"]) * float(s["size"]) * player.area_mult
	m.position = player.position + m.dir * (30.0 + m.width * 0.5)  # just behind you
	m.dps = float(s["damage"])
	m.duration = float(s["duration"])
	m.slow = float(s["barbed"])
	main.ground_fx.add_child(m)


## Dagger Grenade: thrown at the strongest monster in your light; it bursts
## into tiny daggers there (see Grenade).
func _grenade(delta: float) -> void:
	if not _ready_timer("grenade", delta):
		return
	var target := _strongest_in_light()
	if target == null:
		timers["grenade"] = 0.1
		cd_full["grenade"] = 0.0
		return
	var s := v("grenade")
	timers["grenade"] = maxf(0.4, _cd(s))
	cd_full["grenade"] = timers["grenade"]
	_after_cast("grenade")
	var g := Grenade.new()
	g.main = main
	g.runner = self
	g.target = target
	g.aim = target.position
	g.position = player.position
	g.damage = float(s["damage"])
	g.count = int(s["count"])
	g.pierce = int(s["pierce"]) + player.extra_pierce
	g.radius = _rad(s)
	main.fx_layer.add_child(g)


## Called by a Grenade when it bursts: its daggers fly out all round. Each
## is a Dagger, which hits the first living monster it touches; one that's
## killed is marked dead at once, so the daggers after it fly on past.
func grenade_burst(at: Vector2, g: Grenade) -> void:
	main.sfx.play("fan_knives")
	var sound := {"id": "dagger_hit", "played": false}
	# The burst hits the monster it landed on once, for one dagger's damage.
	# The daggers all start inside it, so they skip it and fly out past it:
	# otherwise a tough target would soak up every one of them.
	var skip := {}
	if is_instance_valid(g.target) and not g.target.dead and g.target.position.distance_to(at) < g.target.radius + 30.0:
		skip[g.target.get_instance_id()] = true
		hit(g.target, g.damage, Vector2.ZERO, "dagger")
	var off := randf() * TAU
	for i in g.count:
		var d := _throw(Vector2.from_angle(off + TAU * i / g.count + randf_range(-0.08, 0.08)), {"damage": g.damage,
			"style": "knife", "tag": "dagger", "speed": 420.0, "life": g.radius / 420.0,
			"pierce": g.pierce, "cast_sound": sound})
		d.position = at
		d.hit = skip.duplicate()


func _step(delta: float) -> void:
	timers["step"] = maxf(0.0, float(timers.get("step", 1.0)) - delta)
	if timers["step"] > 0.0 or player.velocity.length() < 10.0:
		return
	var s := v("step")
	timers["step"] = maxf(0.5, _cd(s))
	cd_full["step"] = timers["step"]
	var from := player.position
	var to := MapLayout.dash_target(from, from + player.velocity.normalized() * float(s["distance"]), player.radius)
	# The player dashes there over a moment (Player.start_dash); _step_cuts
	# cuts each monster once as you pass through it
	step_cut.clear()
	step_last = from
	step_active = true
	player.start_dash(to)
	if float(s["trail"]) > 0.0:
		var tr := BladeTrail.new()
		tr.main = main
		tr.runner = self
		tr.a = from
		tr.b = to
		tr.dps = float(s["damage"]) * 0.9
		tr.duration = float(s["trail"])
		tr.slow = float(s["slow"])
		main.ground_fx.add_child(tr)
	var fx := SlashFx.new()
	fx.mode = "step"
	fx.a = from
	fx.b = to
	fx.dur = 0.65
	main.fx_layer.add_child(fx)


## While Shadow Step's dash is moving you, cut every monster along the bit
## of path covered since last frame (each one only once per dash).
var step_cut := {}
var step_last := Vector2.ZERO
var step_active := false
func _step_cuts() -> void:
	var s := v("step")
	var from := step_last
	var to := player.position
	step_last = to
	var steps := int(ceil(from.distance_to(to) / 18.0))
	for k in steps + 1:
		var p := from.lerp(to, float(k) / maxf(1.0, float(steps)))
		for e in main.query_enemies(p, 22.0):
			var key: int = e.get_instance_id()
			if step_cut.has(key) or e.dead:
				continue
			step_cut[key] = true
			hit(e, s["damage"], Vector2.ZERO, "blade")
			if float(s["slow"]) > 0.0 and is_instance_valid(e):
				e.apply_slow(float(s["slow"]), 1.5)


## Called by the player when a monster hits them.
func on_player_hit() -> void:
	_blur()
	if not has("smoke") or float(timers.get("smoke", 0.0)) > 0.0:
		return
	var s := v("smoke")
	timers["smoke"] = _cd(s)
	cd_full["smoke"] = timers["smoke"]
	var c := SmokeCloud.new()
	c.main = main
	c.radius = _rad(s)
	c.duration = s["duration"]
	c.flee = s["flee"]
	c.touch = s["touch"]
	c.position = player.position
	main.ground_fx.add_child(c)
	main.sfx.play_fitted("smoke_bomb", float(s["duration"]))


## Blur: monsters can't hit you for a moment after one does. The cooldown
## starts at the hit; its duration starts once the short safety every hit
## gives (HIT_SAFE_TIME) is over, so it always adds its full time.
func _blur() -> void:
	if not has("blur") or float(timers.get("blur", 0.0)) > 0.0:
		return
	var s := v("blur")
	timers["blur"] = _cd(s)
	cd_full["blur"] = timers["blur"]
	player.blur_t = GameData.HIT_SAFE_TIME + float(s["duration"])


func _cloak(delta: float) -> void:
	var s := v("cloak")
	if cloak_left > 0.0:
		cloak_left -= delta
		if cloak_left <= 0.0:
			player.cloaked = false
			main.sfx.play("cloak_end")  # reappear
			timers["cloak"] = _cd(s)
			cd_full["cloak"] = timers["cloak"]
		return
	if _ready_timer("cloak", delta):
		cloak_left = float(s["duration"])
		player.cloaked = true
		main.sfx.play("cloak_whoosh")  # vanish
		player.cloak_speed = float(s["move"])


# --------------------------------------------- Fire Lighter (not offered yet) --

func _nova(delta: float) -> void:
	if not _ready_timer("nova", delta):
		return
	var s := v("nova")
	timers["nova"] = _cd(s)
	cd_full["nova"] = timers["nova"]
	var r := _rad(s)
	for e in main.query_enemies(player.position, r):
		hit(e, s["damage"], (e.position - player.position).normalized() * 160.0, "")
	var fx := NovaFx.new()
	fx.max_r = r
	fx.position = player.position
	main.ground_fx.add_child(fx)


func _bomb(delta: float) -> void:
	if not _ready_timer("bomb", delta):
		return
	var s := v("bomb")
	var target: Enemy = main.random_enemy_near(player.position, 420.0)
	if target == null:
		timers["bomb"] = 0.3
		cd_full["bomb"] = 0.0  # just waiting for a target: no cooldown shadow
		return
	timers["bomb"] = _cd(s)
	cd_full["bomb"] = timers["bomb"]
	var b := Firebomb.new()
	b.main = main
	b.start = player.position + Vector2(0, -30)
	b.target = target.position
	b.damage = s["damage"]
	b.patch_time = s["patch_time"]
	b.patch_dps = s["patch_dps"]
	main.fx_layer.add_child(b)


func _draw() -> void:
	if not has("orbit"):
		return
	var n := int(v("orbit")["count"])
	var alpha := 1.0
	for i in n:
		var a := orbit_angle + TAU * i / n
		var p := Vector2(cos(a), sin(a)) * orbit_radius() + Vector2(0, -16)
		draw_set_transform(p, a + PI * 0.5, Vector2.ONE)
		var blade := PackedVector2Array([Vector2(0, -12), Vector2(5, -2), Vector2(2, 10), Vector2(-2, 10), Vector2(-5, -2)])
		Scribble.shape(self, blade, Color(0.32, 0.22, 0.45, alpha), main.boil_seed + i, 1.8, 0.6)
		draw_line(Vector2(0, -10), Vector2(0, 8), Color(0.8, 0.7, 1.0, 0.8 * alpha), 1.2)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
