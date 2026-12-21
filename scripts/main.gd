extends Node2D
## Builds the world and runs the game: spawning, level-ups, light checks,
## and a spatial grid so hundreds of monsters stay fast.

const CELL := 64.0

var player: Player
var hud: Hud
var world: Node2D      # characters, trees and fires, sorted by height on screen
var ground_fx: Node2D  # things on the ground (pickups, burning patches)
var fx_layer: Node2D   # things in the air (daggers, bombs)

var enemies: Array = []
var fires: Array = []
var patches: Array = []
var pickups: Array = []
## Moonsilver in the Moonlit rocks, each guarded by a Marble Sentinel:
## {"pos", "guard" (its Enemy or null), "dead"}
var sentinel_spots: Array = []
var sentinel_check := 0.0
var moonbeams: Array = []  # Moonbeam nodes built near you (safe light, but no torch refill)
var grid := {}
var nav: NavField  # which way leads to the player round obstacles
var chunks: WorldChunks  # builds the world near you, remembers campfires and chests
## Set by the loading screen: the world it already generated and filled on a
## background thread. Left null (e.g. running main.tscn directly), the run
## generates its own here.
var pre_chunks: WorldChunks = null
var sfx: Sfx       # sound effects

var elapsed := 0.0
var spawn_timer := 1.5
var spawn_carry := 0.0  # leftover part of a fractional steady spawn
var mix_credit := {}  # keeps each window's monster mix exact (see _pick_kind)
var spawn_backlog: Array = []  # monsters waiting for room under MAX_ENEMIES
var event_next: Array = []     # next time for each GameData.SPAWN_EVENTS entry
var placing_t := -1.0          # seconds spent building a fire so far (-1 = not building)
var wave_of := {}              # monster kind -> which repeat of its timed spawn came last (0 = first)
var event_count: Array = []    # how many times each event has happened
var boil_seed := 0
var boil_timer := 0.0
var choice_queue: Array = []  # "level" and "item:<luck>" choice screens waiting to be shown
var current_choice := ""
var is_over := false
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	if pre_chunks == null:
		MapLayout.generate(rng.randi())
	for ev in GameData.SPAWN_EVENTS:
		event_next.append(ev["at"])
		event_count.append(0)
	_setup_input()

	var dark := CanvasModulate.new()
	dark.color = GameData.DARKNESS
	add_child(dark)

	Enemy.bake(self)  # monster pictures, drawn once (see Enemy.bake)
	Stash.start_run()
	_make_ground()
	chunks = pre_chunks if pre_chunks != null else WorldChunks.new()
	chunks.main = self
	add_child(chunks)
	ground_fx = Node2D.new()
	ground_fx.z_index = -5
	add_child(ground_fx)
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	fx_layer = Node2D.new()
	fx_layer.z_index = 5
	add_child(fx_layer)

	player = Player.new()
	player.main = self
	player.position = Vector2(0, 110)
	player.add_skill(GameData.CLASSES[GameData.selected_class]["start"])
	world.add_child(player)
	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 7.0
	player.add_child(cam)

	nav = NavField.new()
	sfx = Sfx.new()
	add_child(sfx)
	if pre_chunks == null:
		chunks.populate(rng)
	chunks.update_around(player.position, true)
	_find_sentinel_spots()

	hud = Hud.new()
	hud.main = self
	add_child(hud)
	hud.toast("Keep your torch lit. Daggers only reach monsters inside your light.")
	if GameData.debug_boss_start:
		_debug_boss_start()


## Testing: start the clock just before the first Night Horror, as if you'd
## played that long (timed spawns already counted, monsters as strong as at
## that time), and pick your level-ups up to DEBUG_BOSS_LEVEL and your items.
func _debug_boss_start() -> void:
	GameData.debug_boss_start = false  # only this run
	var boss_at := 0.0
	for ev in GameData.SPAWN_EVENTS:
		if ev["mobs"].has("horror"):
			boss_at = float(ev["at"])
	elapsed = maxf(0.0, boss_at - GameData.DEBUG_BOSS_LEAD)
	for i in GameData.SPAWN_EVENTS.size():
		var ev: Dictionary = GameData.SPAWN_EVENTS[i]
		var at := float(ev["at"])
		var every := float(ev["every"])
		if elapsed < at:
			continue
		var n := int(floorf((elapsed - at) / every)) + 1 if every > 0.0 else 1
		event_count[i] = n
		event_next[i] = at + n * every if every > 0.0 else -1.0
		for kind in ev["mobs"]:
			wave_of[kind] = n - 1
	for lvl in range(2, GameData.DEBUG_BOSS_LEVEL + 1):
		player.level = lvl
		queue_level_up(lvl)
	player.recalc()  # max health per level
	var lv := player.level
	player.xp_to_next = int((GameData.XP_BASE + GameData.XP_PER_LEVEL * lv + pow(lv, GameData.XP_CURVE)) * GameData.XP_LEVEL_MULT)
	for i in GameData.DEBUG_BOSS_ITEMS:
		queue_item_choice()
	hud.toast("Debug start: pick your level-ups and items. The Night Horror comes in %d seconds." % int(GameData.DEBUG_BOSS_LEAD))


func _process(delta: float) -> void:
	if is_over:
		return
	elapsed += delta
	boil_timer += delta
	if boil_timer > 0.12:
		boil_timer = 0.0
		boil_seed += 1
	_rebuild_grid()
	chunks.update_around(player.position)
	nav.update(player.position, delta)
	_spawn(delta)
	_sentinels(delta)
	_fire_sound(delta)
	if Input.is_action_just_pressed("place_fire") and placing_t < 0.0:
		try_place_fire()
	_build_fire(delta)


# ----------------------------------------------------------------- light --

## Campfire crackle: louder the closer you are to the nearest lit fire.
var fire_level := 0.0
func _fire_sound(delta: float) -> void:
	var def: Dictionary = GameData.SOUNDS["fire_crackle"]
	var best := INF
	for f in fires:
		if f.is_lit():
			best = minf(best, f.position.distance_to(player.position))
	var target := clampf(1.0 - (best - float(def["near"])) / (float(def["far"]) - float(def["near"])), 0.0, 1.0)
	fire_level = move_toward(fire_level, target, delta * 2.0)  # smooth, no jumps
	sfx.set_loop_level("fire_crackle", fire_level)
	# Torch: quieter as the fuel runs down, silent when it's out
	var torch := 0.0 if player.torch_fuel <= 0.0 or player.dead else 0.35 + 0.65 * player.torch_ratio()
	sfx.set_loop_level("torch_loop", torch)


## True if a point is lit by the torch, a fire, a burning patch or a moon beam.
func is_point_lit(p: Vector2) -> bool:
	if player.torch_fuel > 0.0 and p.distance_to(player.position) < player.get_torch_radius() * 0.85:
		return true
	for f in fires:
		if p.distance_to(f.position) < f.get_light_radius() * 0.8:
			return true
	for b in patches:
		if p.distance_to(b.position) < b.light_radius * 0.7:
			return true
	for m in moonbeams:
		if p.distance_to(m.position) < GameData.MOONBEAM_RADIUS:
			return true
	return false


## Starts building a fire: stand still until the ring fills up.
func try_place_fire() -> void:
	if player.fire_kits <= 0:
		hud.toast("No fire kits left. Monsters sometimes drop them.")
		return
	for f in fires:
		if f.position.distance_to(player.position) < 140.0:
			hud.toast("Too close to another fire.")
			return
	placing_t = 0.0


func _build_fire(delta: float) -> void:
	if placing_t < 0.0:
		return
	if player.velocity.length() > 10.0 or player.dead:
		placing_t = -1.0
		hud.toast("You stopped building the fire.")
		return
	placing_t += delta
	if placing_t >= player.place_time:
		placing_t = -1.0
		_finish_fire()


func _finish_fire() -> void:
	if player.fire_kits <= 0:
		return
	player.fire_kits -= 1
	var at := player.position + Vector2(player.facing * 30.0, 6.0)
	if not MapLayout.is_open(at, 10.0):
		at = player.position
	_add_fire(at, false, GameData.PLACED_FIRE_FUEL * player.fire_duration_mult,
		GameData.PLACED_FIRE_RADIUS * player.fire_radius_mult)
	hud.toast("You build a small fire. Its light keeps the darkness away for a while.")


## A campfire on the map, built when its chunk is (WorldChunks). A burnt-out
## one still shows its ashes.
func add_world_fire(pos: Vector2, fuel: float, max_fuel: float) -> Campfire:
	var f := Campfire.new()
	f.main = self
	f.max_fuel = max_fuel
	f.fuel = fuel
	f.base_radius = 290.0
	f.position = pos
	world.add_child(f)
	if fuel > 0.0:
		fires.append(f)
	return f


func _add_fire(pos: Vector2, world_fire: bool, fuel: float, radius := 290.0) -> Campfire:
	var f := Campfire.new()
	f.main = self
	f.placed = not world_fire
	f.max_fuel = fuel
	f.fuel = fuel
	f.base_radius = radius
	f.position = pos
	world.add_child(f)
	fires.append(f)
	return f


# --------------------------------------------------------------- enemies --

func _rebuild_grid() -> void:
	grid.clear()
	for e in enemies:
		var k := Vector2i(floori(e.position.x / CELL), floori(e.position.y / CELL))
		if grid.has(k):
			grid[k].append(e)
		else:
			grid[k] = [e]


## How hard the monsters crowding `e` push it away (for Enemy's spacing).
## Looks at the grid squares round it and stops after CROWD_MAX overlaps,
## which is plenty to keep a crowd spread out.
const CROWD_MAX := 6
func crowd_push(e: Enemy) -> Vector2:
	var push := Vector2.ZERO
	var found := 0
	var p := e.position
	var cx := floori(p.x / CELL)
	var cy := floori(p.y / CELL)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cell = grid.get(Vector2i(cx + dx, cy + dy))
			if cell == null:
				continue
			for o in cell:
				if o == e:
					continue
				var dd: Vector2 = p - o.position
				var min_l: float = (e.radius + o.radius) * 0.8
				var l2 := dd.length_squared()
				if l2 < min_l * min_l and l2 > 0.0001:
					var l := sqrt(l2)
					push += dd / l * (min_l - l)
					found += 1
					if found >= CROWD_MAX:
						return push
	return push


## All living monsters touching a circle.
func query_enemies(p: Vector2, r: float) -> Array:
	var out := []
	var reach := r + 45.0
	var x0 := floori((p.x - reach) / CELL)
	var x1 := floori((p.x + reach) / CELL)
	var y0 := floori((p.y - reach) / CELL)
	var y1 := floori((p.y + reach) / CELL)
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			var cell = grid.get(Vector2i(x, y))
			if cell == null:
				continue
			for e in cell:
				if is_instance_valid(e) and not e.dead and e.position.distance_to(p) < r + e.radius:
					out.append(e)
	return out


func nearest_enemy(p: Vector2, max_r: float, exclude: Enemy = null) -> Enemy:
	var best: Enemy = null
	var best_d := max_r
	for e in query_enemies(p, max_r):
		if e.dead or e == exclude:
			continue
		var d: float = e.position.distance_to(p)
		if d < best_d:
			best_d = d
			best = e
	return best


func random_enemy_near(p: Vector2, r: float) -> Enemy:
	var list := query_enemies(p, r)
	if list.is_empty():
		return null
	return list[rng.randi() % list.size()]


## The steady-spawn window for the current time (GameData.SPAWN_WINDOWS).
func _spawn_window() -> Dictionary:
	for w in GameData.SPAWN_WINDOWS:
		if elapsed >= w["from"] and (w["to"] < 0 or elapsed < w["to"]):
			return w
	return {}


func _spawn(delta: float) -> void:
	# Steady spawns: `mobs` monsters every `every` seconds, by time window
	spawn_timer -= delta
	while spawn_timer <= 0.0:
		var w := _spawn_window()
		if w.is_empty():
			spawn_timer = 1.0
			break
		spawn_timer += maxf(float(w["every"]), 0.05)
		# A fraction (6.67 monsters) carries over to the next spawn, so the
		# mobs per minute come out exact and the same every run
		spawn_carry += float(w["mobs"])
		var count := int(floorf(spawn_carry + 0.0001))
		spawn_carry -= count
		for k in count:
			spawn_backlog.append(_pick_kind(w["mix"]))
	# Timed spawn events
	for i in GameData.SPAWN_EVENTS.size():
		var ev: Dictionary = GameData.SPAWN_EVENTS[i]
		if event_next[i] < 0.0 or elapsed < event_next[i]:
			continue
		var n: int = event_count[i]
		event_count[i] = n + 1
		event_next[i] = event_next[i] + ev["every"] if ev["every"] > 0.0 else -1.0
		if ev["toast"] != "":
			hud.event_toast(ev["toast"])
		for kind in ev["mobs"]:
			wave_of[kind] = n
			for k in int(ev["mobs"][kind]) + int(ev["grow"].get(kind, 0)) * n:
				spawn_backlog.append(kind)
	# Spawn what fits; the rest waits, so killing slowly never means fewer monsters
	while not spawn_backlog.is_empty() and enemies.size() < GameData.MAX_ENEMIES:
		_spawn_enemy(spawn_backlog.pop_front())


## Picks the next monster so the mix comes out exactly at its percentages,
## evenly spread (60/40 gives 6 of every 10, never 10 in a row).
func _pick_kind(mix: Dictionary) -> String:
	var total := 0.0
	var best := ""
	for kind in mix:
		var w := float(mix[kind])
		if w <= 0.0:
			continue
		total += w
		mix_credit[kind] = float(mix_credit.get(kind, 0.0)) + w
		if best == "" or mix_credit[kind] > mix_credit[best]:
			best = kind
	if best == "":
		return "crawler"
	mix_credit[best] -= total
	return best


func _spawn_enemy(kind: String) -> void:
	var pos = _spawn_pos()
	if pos == null:
		return
	var e := Enemy.new()
	e.main = self
	# Health goes up in steps, once a minute from 6:00 (GameData.MONSTER_GROWTH).
	# Bosses instead get stronger with each one that comes.
	var mult: float
	if Enemy.TYPES[kind].get("boss", false):
		mult = GameData.boss_hp_mult(int(wave_of.get(kind, 0)) + 1)
	else:
		mult = GameData.monster_hp_mult(elapsed)
	e.setup(kind, mult)
	# Their hits get harder too: monsters by a set 10% a minute, bosses by a
	# share of their health growth
	if Enemy.TYPES[kind].get("boss", false):
		e.damage *= 1.0 + (mult - 1.0) * GameData.BOSS_DAMAGE_SHARE
	else:
		e.damage *= GameData.monster_damage_mult(elapsed)
	e.position = pos
	world.add_child(e)
	enemies.append(e)


## The Marble Sentinels of the Moonlit rocks (WorldChunks.sentinel_homes).
func _find_sentinel_spots() -> void:
	sentinel_spots.clear()
	for h in chunks.sentinel_homes:
		sentinel_spots.append({"home": h["home"], "pos": h["home"], "deep": h["deep"], "guard": null, "dead": false})


## Marble Sentinels come out when you get near and are put away again when
## you're far off and they're only patrolling (GameData.SENTINEL_*).
func _sentinels(delta: float) -> void:
	sentinel_check -= delta
	if sentinel_check > 0.0:
		return
	sentinel_check = 0.5
	for spot in sentinel_spots:
		if spot["dead"]:
			continue
		var g = spot["guard"]
		if g != null and not is_instance_valid(g):
			spot["guard"] = null
			g = null
		if g == null:
			if player.position.distance_to(spot["pos"]) < GameData.SENTINEL_SPAWN_NEAR:
				_spawn_sentinel(spot)
		elif not g.chasing and not g.returning and g.position.distance_to(player.position) > GameData.SENTINEL_DESPAWN:
			spot["pos"] = g.position  # comes back out where it was
			enemies.erase(g)
			g.queue_free()
			spot["guard"] = null


func _spawn_sentinel(spot: Dictionary) -> void:
	var e := Enemy.new()
	e.main = self
	e.setup("sentinel", GameData.monster_hp_mult(elapsed))
	e.damage *= GameData.monster_damage_mult(elapsed)
	e.home = spot["home"]
	e.guard_rec = spot
	e.position = spot["pos"]
	world.add_child(e)
	enemies.append(e)
	spot["guard"] = e


## A point just outside the screen, on open ground.
func _spawn_pos():
	var view := get_viewport_rect().size
	var d := view.length() * 0.5 + 60.0
	for i in 30:
		var p := player.position + Vector2.from_angle(rng.randf() * TAU) * d * rng.randf_range(1.0, 1.4)
		if MapLayout.is_open(p, 40.0):
			return p
	# Hemmed in (by the cliffs, or deep in a forest): try a little further out
	for i in 60:
		var p := player.position + Vector2.from_angle(rng.randf() * TAU) * d * rng.randf_range(1.4, 2.6)
		if MapLayout.is_open(p, 40.0):
			return p
	return null


func relocate_enemy(e: Enemy) -> void:
	var pos = _spawn_pos()
	if pos != null:
		e.position = pos


## The monster pictures are kept in a static list: let them go with the run.
func _exit_tree() -> void:
	Enemy.frames.clear()


func on_enemy_killed(e: Enemy) -> void:
	enemies.erase(e)
	player.kills += 1
	_drop("gem", e.xp_value, e.position)
	if player.kill_fuel > 0.0:  # Whale Oil Flask
		player.torch_fuel = minf(player.torch_max_fuel, player.torch_fuel + player.kill_fuel)
	# Drop chances are per monster (Enemy.TYPES). Kills are the only way to get fire kits.
	var d: Dictionary = Enemy.TYPES[e.kind]
	if rng.randf() < d["kit"] * player.kit_chance_mult:
		_drop("kit", 1, e.position + Vector2(10, 0))
	if rng.randf() < d["food"] * player.food_drop_mult:
		_drop("meat", 1, e.position + Vector2(-10, 0))
	if rng.randf() < d["orb"]:
		_drop("orb", 1, e.position + Vector2(0, -12))
	if rng.randf() < d.get("magnet", 0.0):
		_drop("magnet", 1, e.position + Vector2(0, 12))
	if rng.randf() < d["item"] * player.chest_drop_mult:
		_drop("item", 1, e.position + Vector2(0, 16))
	# Crafting components (Crafting Components tab)
	var comps: Dictionary = GameData.MONSTER_COMPONENTS.get(e.kind, {})
	for id in comps:
		if rng.randf() < comps[id]:
			drop_component(id, e.position + Vector2(rng.randf_range(-16, 16), rng.randf_range(4, 14)))


## A crafting component lying on the ground (from a monster, chest or burnt-out fire).
func drop_component(id: String, pos: Vector2) -> void:
	var pk := Pickup.new()
	pk.main = self
	pk.kind = "comp"
	pk.comp = id
	pk.position = pos
	ground_fx.add_child(pk)


func _drop(kind: String, value: int, pos: Vector2) -> void:
	# Too many gems lying around: fold this one into an old gem instead
	if kind == "gem" and pickups.size() > 400:
		for pk in pickups:
			if pk.kind == "gem":
				pk.value += value
				pk.queue_redraw()
				return
	if kind == "item":
		# Chests are remembered by the world, with the luck of the area they're in
		chunks.add_chest(pos, float(GameData.AREAS[MapLayout.area_at(pos)]["luck"]))
		return
	var pk := Pickup.new()
	pk.main = self
	pk.kind = kind
	pk.value = value
	pk.position = pos
	ground_fx.add_child(pk)
	pickups.append(pk)


# -------------------------------------------------------------- level up --

## Called for each new level. Level 6 offers ultimates; the ultimate
## upgrade levels offer ultimate upgrade cards; the rest offer spells.
func queue_level_up(lvl: int = 0) -> void:
	if lvl == GameData.ULT_LEARN_LEVEL:
		_queue_choice("ult:%d" % lvl)
	elif lvl in GameData.ULT_UPGRADE_LEVELS:
		_queue_choice("ultup:%d" % lvl)
	else:
		_queue_choice("level:%d" % lvl)


## Called when the player picks up an item on the ground.
## `luck` is the chest's area luck (Areas tab), which makes rarer cards likelier.
func queue_item_choice(luck := 1.0) -> void:
	_queue_choice("item:%s" % luck)


func _queue_choice(kind: String) -> void:
	choice_queue.append(kind)
	if not hud.levelup_panel.visible:
		_show_next_choice()


func _show_next_choice() -> void:
	if choice_queue.is_empty() or is_over:
		current_choice = ""
		get_tree().paused = false
		return
	current_choice = choice_queue.pop_front()
	get_tree().paused = true
	_show_current_choice()


func _show_current_choice() -> void:
	if current_choice.begins_with("item"):
		hud.show_level_up(_build_item_choices(), "TREASURE", "Item Found!", "Choose an item. Its rarity decides how strong it is.")
	elif current_choice.begins_with("ult:") and player.ultimate == "":
		hud.show_level_up(_build_ult_choices(), "LEVEL %s" % current_choice.get_slice(":", 1), "Ultimate!", "Choose your Ultimate. You keep it all run.")
	elif current_choice.begins_with("ultup:") and player.ultimate != "":
		hud.show_level_up(_build_ult_upgrades(), "LEVEL %s" % current_choice.get_slice(":", 1), "Level Up!", "Upgrade your Ultimate. Its rarity decides how strong it is.")
	else:
		var lv := current_choice.get_slice(":", 1) if current_choice.contains(":") else str(player.level)
		hud.show_level_up(_build_choices(), "LEVEL %s" % lv, "Level Up!", "Choose a spell. Its rarity decides how strong it is.", true)


func _class_ok(def: Dictionary) -> bool:
	var c: String = def["class"]
	return c == "any" or c == GameData.selected_class


## Up to 3 random cards: a new item while an item slot is free, or an
## upgrade card for an item you have.
func _build_item_choices() -> Array:
	Upgrades.luck = float(current_choice.get_slice(":", 1)) if current_choice.contains(":") else 1.0
	var out := _item_choice_pool()
	Upgrades.luck = 1.0
	return out


func _item_choice_pool() -> Array:
	var pool := []
	for id in GameData.ITEMS:
		var def: Dictionary = GameData.ITEMS[id]
		if not _class_ok(def):
			continue
		if player.items.has(id):
			var c := _upgrade_choice("item", id, def, player.items[id])
			if not c.is_empty():
				pool.append(c)
		elif player.items.size() < player.max_items and not def.get("cut", false):
			pool.append(_new_choice("item", id, def))
	pool.shuffle()
	var out := pool.slice(0, 3)
	if out.is_empty():
		out.append({"type": "heal", "id": "", "tag": "FOOD", "title": "Hot Meal", "text": "Restore 40 health."})
	return out


## Up to 3 random spell cards from your class (a new spell while a slot
## it can go in is free, or an upgrade card for a spell you have). Restoking the torch is
## offered as a small button beside Reroll instead of a card.
func _build_choices() -> Array:
	var pool := []
	for id in GameData.CLASSES[GameData.selected_class]["spells"]:
		var def: Dictionary = GameData.SKILLS[id]
		if player.skills.has(id):
			var c := _upgrade_choice("skill", id, def, player.skills[id])
			if not c.is_empty():
				pool.append(c)
		elif player.can_learn(id):
			pool.append(_new_choice("skill", id, def))
	pool.shuffle()
	var out := pool.slice(0, 3)
	if out.is_empty():
		out.append({"type": "heal", "id": "", "tag": "FOOD", "title": "Hot Meal", "text": "Restore 40 health."})
	return out


## 3 of your class's ultimates to learn.
func _build_ult_choices() -> Array:
	var ids: Array = GameData.CLASSES[GameData.selected_class].get("ultimates", []).duplicate()
	ids.shuffle()
	var out := []
	for id in ids.slice(0, 3):
		var def: Dictionary = GameData.ULTIMATES[id]
		out.append({"type": "ultimate", "id": id, "new": true, "tag": "ULTIMATE", "title": def["name"],
			"color": Color(0.95, 0.7, 0.1),
			"text": def["desc"] + "\n\n" + ("Range: your light" if def["range"] == "light" else "Range: area (past your light)")})
	return out


## 3 upgrade cards for your ultimate.
func _build_ult_upgrades() -> Array:
	var def: Dictionary = GameData.ULTIMATES[player.ultimate]
	var out := []
	for i in 3:
		var c := _upgrade_choice("ultimate", player.ultimate, def, player.ult_state)
		if not c.is_empty():
			out.append(c)
	if out.is_empty():
		out.append({"type": "heal", "id": "", "tag": "FOOD", "title": "Hot Meal", "text": "Restore 40 health."})
	return out


func _new_choice(type: String, id: String, def: Dictionary) -> Dictionary:
	var text: String = def["desc"]
	if type == "skill":
		text += "\n\n" + ("Range: your light" if def["range"] == "light" else "Range: yourself" if def["range"] == "self" else "Range: area (past your light)")
	return {"type": type, "id": id, "new": true, "tag": "NEW SPELL" if type == "skill" else "NEW ITEM",
		"title": def["name"], "text": text}


func _upgrade_choice(type: String, id: String, def: Dictionary, state: Dictionary) -> Dictionary:
	# Already as fast as you can go: no more move speed cards
	Upgrades.speed_capped = player.speed_mult >= 1.0 + GameData.MAX_SPEED_BONUS - 0.001
	var card := Upgrades.make_card(def, state, rng)
	if card.is_empty():
		return {}
	var r: Dictionary = GameData.RARITIES[card["rarity"]]
	return {"type": type, "id": id, "new": false, "card": card, "rarity": card["rarity"],
		"color": r["color"], "tag": r["name"].to_upper(), "title": def["name"], "text": Upgrades.card_text(card)}


func choose(c: Dictionary) -> void:
	match c["type"]:
		"skill":
			if c["new"]:
				player.add_skill(c["id"])
			else:
				Upgrades.apply(player.skills[c["id"]], c["card"])
		"item":
			if c["new"]:
				player.add_item(c["id"])
			else:
				for p in Upgrades.apply(player.items[c["id"]], c["card"]):
					if p["attr"].get("grant", "") == "kits":
						player.fire_kits += int(p["amount"])
		"ultimate":
			if c["new"]:
				player.ultimate = c["id"]
				player.ult_state = Upgrades.new_state(GameData.ULTIMATES[c["id"]])
				player.skill_runner.timers["ult"] = 1.0
			else:
				Upgrades.apply(player.ult_state, c["card"])
		"restoke":
			player.torch_fuel = player.torch_max_fuel
		"heal":
			player.hp = minf(player.max_hp, player.hp + 40.0)
	player.recalc()
	hud.refresh_slots()
	_show_next_choice()


## Swap the offered spells or items for a fresh random set. Spell and item
## choices share the same rerolls.
func reroll() -> void:
	if player.rerolls <= 0 or current_choice == "":
		return
	player.rerolls -= 1
	_show_current_choice()


func go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func game_over() -> void:
	is_over = true
	get_tree().paused = true
	hud.levelup_panel.visible = false
	hud.show_game_over()


# ----------------------------------------------------------------- world --

## The ground under the whole map: one big tiled noise texture. Area
## colours, water, cliffs and everything standing on the ground come from
## WorldChunks, near you.
func _make_ground() -> void:
	var b := MapLayout.bounds()
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.seed = rng.randi()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.24, 0.21, 0.15))
	grad.set_color(1, Color(0.36, 0.33, 0.22))
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = grad
	var ground := Polygon2D.new()
	ground.polygon = PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
	ground.texture = tex
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.z_index = -10
	add_child(ground)


# ----------------------------------------------------------------- input --

func _setup_input() -> void:
	_action("move_left", [KEY_A, KEY_LEFT], [JOY_AXIS_LEFT_X, -1.0])
	_action("move_right", [KEY_D, KEY_RIGHT], [JOY_AXIS_LEFT_X, 1.0])
	_action("move_up", [KEY_W, KEY_UP], [JOY_AXIS_LEFT_Y, -1.0])
	_action("move_down", [KEY_S, KEY_DOWN], [JOY_AXIS_LEFT_Y, 1.0])
	_action("place_fire", [KEY_E, KEY_SPACE], [], JOY_BUTTON_A)
	_action("pause", [KEY_ESCAPE, KEY_P], [], JOY_BUTTON_START)
	_action("restart", [KEY_R])
	_action("reroll", [KEY_R], [], JOY_BUTTON_Y)
	_action("restoke", [KEY_T], [], JOY_BUTTON_X)
	for i in 4:
		_action("choice_%d" % (i + 1), [KEY_1 + i])


func _action(action: String, keys: Array, axis: Array = [], button: int = -1) -> void:
	if InputMap.has_action(action):
		return  # already set up (e.g. after restarting)
	InputMap.add_action(action, 0.25)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	if axis.size() == 2:
		var m := InputEventJoypadMotion.new()
		m.axis = axis[0]
		m.axis_value = axis[1]
		InputMap.action_add_event(action, m)
	if button >= 0:
		var b := InputEventJoypadButton.new()
		b.button_index = button
		InputMap.action_add_event(action, b)
