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
var grid := {}
var nav: NavField  # which way leads to the player round obstacles
var sfx: Sfx       # sound effects

var elapsed := 0.0
var spawn_timer := 1.5
var mix_credit := {}  # keeps each window's monster mix exact (see _pick_kind)
var spawn_backlog: Array = []  # monsters waiting for room under MAX_ENEMIES
var event_next: Array = []     # next time for each GameData.SPAWN_EVENTS entry
var placing_t := -1.0          # seconds spent building a fire so far (-1 = not building)
var wave_of := {}              # monster kind -> which repeat of its timed spawn came last (0 = first)
var event_count: Array = []    # how many times each event has happened
var boil_seed := 0
var boil_timer := 0.0
var choice_queue: Array = []  # "level" and "item" choice screens waiting to be shown
var current_choice := ""
var is_over := false
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	for ev in GameData.SPAWN_EVENTS:
		event_next.append(ev["at"])
		event_count.append(0)
	_setup_input()

	var dark := CanvasModulate.new()
	dark.color = GameData.DARKNESS
	add_child(dark)

	_make_ground()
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
	_make_fires()
	_place_items()
	_make_scenery()

	hud = Hud.new()
	hud.main = self
	add_child(hud)
	hud.toast("Keep your torch lit. Daggers only reach monsters inside your light.")


func _process(delta: float) -> void:
	if is_over:
		return
	elapsed += delta
	boil_timer += delta
	if boil_timer > 0.12:
		boil_timer = 0.0
		boil_seed += 1
	_rebuild_grid()
	nav.update(player.position, delta)
	_spawn(delta)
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


## True if a point is lit by the torch, a fire or a burning patch.
func is_point_lit(p: Vector2) -> bool:
	if player.torch_fuel > 0.0 and p.distance_to(player.position) < player.get_torch_radius() * 0.85:
		return true
	for f in fires:
		if p.distance_to(f.position) < f.get_light_radius() * 0.8:
			return true
	for b in patches:
		if p.distance_to(b.position) < b.light_radius * 0.7:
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
		for k in int(w["mobs"]):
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
			hud.toast(ev["toast"])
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
	# Health goes up in steps, once a minute, so the start of a run stays at
	# base difficulty. Bosses instead get stronger with each wave of them.
	var per_wave: float = Enemy.TYPES[kind].get("hp_per_wave", 0.0)
	if per_wave > 0.0:
		e.setup(kind, 1.0 + per_wave * int(wave_of.get(kind, 0)))
	else:
		e.setup(kind, 1.0 + floorf(elapsed / 60.0) * GameData.MONSTER_HP_PER_MINUTE)
	e.position = pos
	world.add_child(e)
	enemies.append(e)


## A point just outside the screen, on open ground.
func _spawn_pos():
	var view := get_viewport_rect().size
	var d := view.length() * 0.5 + 60.0
	for i in 30:
		var p := player.position + Vector2.from_angle(rng.randf() * TAU) * d * rng.randf_range(1.0, 1.4)
		if MapLayout.is_open(p, 40.0):
			return p
	# Near a corner of the map: any open spot that's out of sight
	for i in 60:
		var p := MapLayout.random_point(rng)
		if MapLayout.is_open(p, 40.0) and p.distance_to(player.position) > d:
			return p
	return null


func relocate_enemy(e: Enemy) -> void:
	var pos = _spawn_pos()
	if pos != null:
		e.position = pos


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
	if rng.randf() < d["item"] * player.chest_drop_mult:
		_drop("item", 1, e.position + Vector2(0, 16))


func _drop(kind: String, value: int, pos: Vector2) -> void:
	# Too many gems lying around: fold this one into an old gem instead
	if kind == "gem" and pickups.size() > 400:
		for pk in pickups:
			if pk.kind == "gem":
				pk.value += value
				pk.queue_redraw()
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
func queue_item_choice() -> void:
	_queue_choice("item")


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
	if current_choice == "item":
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
	var pool := []
	for id in GameData.ITEMS:
		var def: Dictionary = GameData.ITEMS[id]
		if not _class_ok(def):
			continue
		if player.items.has(id):
			var c := _upgrade_choice("item", id, def, player.items[id])
			if not c.is_empty():
				pool.append(c)
		elif player.items.size() < GameData.MAX_ITEM_SLOTS:
			pool.append(_new_choice("item", id, def))
	pool.shuffle()
	var out := pool.slice(0, 3)
	if out.is_empty():
		out.append({"type": "heal", "id": "", "tag": "FOOD", "title": "Hot Meal", "text": "Restore 40 health."})
	return out


## Up to 3 random spell cards from your class (a new spell while a spell slot
## is free, or an upgrade card for a spell you have). Restoking the torch is
## offered as a small button beside Reroll instead of a card.
func _build_choices() -> Array:
	var pool := []
	for id in GameData.CLASSES[GameData.selected_class]["spells"]:
		var def: Dictionary = GameData.SKILLS[id]
		if player.skills.has(id):
			var c := _upgrade_choice("skill", id, def, player.skills[id])
			if not c.is_empty():
				pool.append(c)
		elif player.skills.size() < GameData.MAX_SKILL_SLOTS:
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
		text += "\n\n" + ("Range: your light" if def["range"] == "light" else "Range: area (past your light)")
	return {"type": type, "id": id, "new": true, "tag": "NEW SPELL" if type == "skill" else "NEW ITEM",
		"title": def["name"], "text": text}


func _upgrade_choice(type: String, id: String, def: Dictionary, state: Dictionary) -> Dictionary:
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

func _make_ground() -> void:
	var b := MapLayout.bounds()
	# Outside the map: dark forest floor
	var floor_poly := Polygon2D.new()
	var g := b.grow(1400.0)
	floor_poly.polygon = PackedVector2Array([g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)])
	floor_poly.color = Color(0.07, 0.09, 0.06)
	floor_poly.z_index = -11
	add_child(floor_poly)

	# The walkable land: a tiled noise texture cut to the map's outline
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
	ground.polygon = MapLayout.outline()
	ground.texture = tex
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.z_index = -10
	add_child(ground)

	# Grass, twigs and pebbles, only on chunks that touch the land
	var n_x := int(ceil(b.size.x / GroundChunk.SIZE))
	var n_y := int(ceil(b.size.y / GroundChunk.SIZE))
	for x in n_x:
		for y in n_y:
			var pos := b.position + Vector2(x, y) * GroundChunk.SIZE
			var on_land := false
			for k in [Vector2(0.5, 0.5), Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.1, 0.9), Vector2(0.9, 0.9)]:
				if Geometry2D.is_point_in_polygon(pos + k * GroundChunk.SIZE, MapLayout.outline()):
					on_land = true
					break
			if not on_land:
				continue
			var c := GroundChunk.new()
			c.chunk_seed = rng.randi()
			c.position = pos
			c.z_index = -9
			add_child(c)


func _make_fires() -> void:
	var placed := [Vector2.ZERO]
	_add_fire(Vector2.ZERO, true, GameData.WORLD_FIRE_FUEL_MAX)  # the fire you start beside
	var tries := 0
	while placed.size() < GameData.WORLD_FIRE_COUNT and tries < 3000:
		tries += 1
		var p := MapLayout.random_point(rng)
		if not MapLayout.is_open(p, 150.0):
			continue
		var ok := true
		for q in placed:
			if p.distance_to(q) < 750.0:
				ok = false
				break
		if ok:
			placed.append(p)
			_add_fire(p, true, rng.randf_range(GameData.WORLD_FIRE_FUEL_MIN, GameData.WORLD_FIRE_FUEL_MAX))


## Item chests at random spots, at least CHEST_MIN_SPACING from each other
## and from where you start, and never inside a campfire's light.
func _place_items() -> void:
	var gap := GameData.CHEST_MIN_SPACING
	var best_layout := []
	for attempt in 40:
		var taken := [player.position]  # the start counts, so chests aren't next to it
		for tries in 3000:
			if taken.size() > GameData.WORLD_ITEM_COUNT:
				break
			var p := MapLayout.random_point(rng)
			var ok := MapLayout.is_open(p, 60.0)
			for t in taken:
				if not ok:
					break
				if p.distance_to(t) < gap:
					ok = false
					break
			if ok:
				for f in fires:
					if p.distance_to(f.position) < f.base_radius * 1.2:
						ok = false
						break
			if ok:
				taken.append(p)
		if taken.size() > best_layout.size():
			best_layout = taken
		if best_layout.size() > GameData.WORLD_ITEM_COUNT:
			break
	for i in range(1, best_layout.size()):
		_drop("item", 1, best_layout[i])


func _make_scenery() -> void:
	# A few dead trees and stones out on the open ground (you can walk past these)
	var placed := 0
	for i in 600:
		if placed >= 140:
			break
		var p := MapLayout.random_point(rng)
		if not MapLayout.is_open(p, 50.0) or _near_fire(p, 170.0):
			continue
		placed += 1
		_tree(p, 1 if rng.randf() < 0.7 else 2, rng.randf_range(0.6, 0.95))
	_make_forest_edge()
	_make_obstacles()


func _near_fire(p: Vector2, r: float) -> bool:
	for f in fires:
		if p.distance_to(f.position) < r:
			return true
	return false


func _tree(p: Vector2, kind: int, size: float) -> void:
	var t := DarkTree.new()
	t.kind = kind
	t.tree_seed = rng.randi() % 100000
	t.size = size
	t.position = p
	world.add_child(t)


## Thick forest all round the edge of the map: rows of big trees just
## outside the outline, then scattered trees further out.
func _make_forest_edge() -> void:
	var outline := MapLayout.outline()
	var n := outline.size()
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var along := (b - a).normalized()
		var normal := along.orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + normal * 5.0, outline):
			normal = -normal  # point outwards
		var length := a.distance_to(b)
		for row in 4:
			var k := rng.randf_range(0.0, 30.0)
			while k < length + 40.0:
				var p := a + along * k + normal * (22.0 + row * 62.0 + rng.randf_range(-12, 12))
				if not Geometry2D.is_point_in_polygon(p, outline) and _edge_gap(p, outline) > 16.0:
					_tree(p, 0 if rng.randf() < 0.9 else 1, rng.randf_range(1.15, 1.6))
				k += rng.randf_range(55.0, 75.0)
	var g := MapLayout.bounds().grow(900.0)
	for i in 500:
		var p := Vector2(rng.randf_range(g.position.x, g.end.x), rng.randf_range(g.position.y, g.end.y))
		if Geometry2D.is_point_in_polygon(p, outline) or _edge_gap(p, outline) < 260.0:
			continue
		_tree(p, 0, rng.randf_range(1.1, 1.6))


func _edge_gap(p: Vector2, outline: PackedVector2Array) -> float:
	var best := INF
	for i in outline.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, outline[i], outline[(i + 1) % outline.size()])))
	return best


## The blocked areas inside the map: groves of trees, piles of boulders and
## the fountain. Their shapes come from MapLayout.
func _make_obstacles() -> void:
	for o in MapLayout.obstacles():
		if o["kind"] == "fountain":
			var f := Fountain.new()
			f.main = self
			f.radius = o["radius"]
			f.position = o["center"]
			f.z_index = -6
			add_child(f)
			continue
		var r: Rect2 = o["rect"]
		var patch := Polygon2D.new()
		var pr := r.grow(10.0)
		patch.polygon = PackedVector2Array([pr.position, Vector2(pr.end.x, pr.position.y), pr.end, Vector2(pr.position.x, pr.end.y)])
		patch.color = Color(0.12, 0.13, 0.09) if o["kind"] == "grove" else Color(0.2, 0.19, 0.16)
		patch.z_index = -8
		add_child(patch)
		var step := 50.0 if o["kind"] == "grove" else 44.0
		var y := r.position.y + 14.0
		while y <= r.end.y + 4.0:
			var x := r.position.x + 12.0 + rng.randf_range(0.0, 10.0)
			while x <= r.end.x - 6.0:
				var p := Vector2(x + rng.randf_range(-8, 8), y + rng.randf_range(-8, 8))
				if o["kind"] == "grove":
					_tree(p, 0 if rng.randf() < 0.85 else 1, rng.randf_range(1.0, 1.45))
				else:
					_tree(p, 2 if rng.randf() < 0.85 else 1, rng.randf_range(1.0, 1.7))
				x += step
			y += step * 0.8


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
