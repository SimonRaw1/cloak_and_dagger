class_name Enemy
extends Node2D
## A monster of the dark. Walks toward the player. Light does not stop it:
## fires only keep you safe from the darkness, not from monsters.
##
## Art: if res://art/enemy_<kind>.png exists (e.g. enemy_crawler.png) it is
## used instead of the drawn placeholder.

const TYPES := {
	# "hits": how many base Thrown Daggers it takes to kill at the start of a run.
	# "hp" is used instead for monsters without "hits".
	# "speed" is randomised by up to "vary" (0.08 = 8%) either way.
	# "boss": instead of growing every minute, each new one of this monster
	# from its timed spawn is stronger (GameData.boss_hp_mult).
	# Drop chances per kill (0.02 = 2%): "orb" health orb, "food", "kit" fire
	# kit, "item" item chest, "magnet" lodestone (pulls in every XP gem, health
	# orb and food within GameData.MAGNET_RANGE). Flint and Steel multiplies
	# the fire kit chance.
	"crawler": {"hp": 14.0, "speed": 135.0, "vary": 0.0741, "dmg": 4.0, "r": 12.0, "xp": 2,
		"orb": 0.02, "food": 0.005, "kit": 0.001, "item": 0.0, "magnet": 0.0, "h": 26.0,
		"eye": Color(1.0, 0.25, 0.2), "eyes": [Vector2(7, -14), Vector2(11, -13)], "eye_size": 1.6},
	# Wolves have one fixed speed (GameData.HOUND_SPEED), no random spread
	"hound": {"hp": 18.0, "speed": 0.0, "dmg": 8.0, "r": 14.0, "xp": 6,
		"orb": 0.04, "food": 0.015, "kit": 0.005, "item": 0.0, "magnet": 0.01, "h": 34.0,
		"eye": Color(1.0, 0.85, 0.25), "eyes": [Vector2(19, -27), Vector2(23, -27)], "eye_size": 1.8},
	"brute": {"hp": 120.0, "speed": 120.0, "vary": 0.125, "dmg": 16.0, "r": 24.0, "xp": 12,
		"orb": 0.08, "food": 0.05, "kit": 0.01, "item": 0.0, "magnet": 0.02, "h": 60.0,
		"eye": Color(0.7, 0.9, 1.0), "eyes": [Vector2(12, -47), Vector2(18, -46)], "eye_size": 2.4},
	# Bristle Fly: only comes in swarms (SPAWN_EVENTS). Its speed is set by
	# GameData.FLY_* (drifting up and down, with bursts); "speed" is unused.
	"fly": {"hp": 90.0, "speed": 110.0, "vary": 0.0, "dmg": 25.0, "r": 19.0, "xp": 8,
		"orb": 0.04, "food": 0.015, "kit": 0.005, "item": 0.0, "magnet": 0.01, "h": 44.0,
		"eye": Color(1.0, 0.35, 0.2), "eyes": [Vector2(31, -51), Vector2(36, -46)], "eye_size": 2.4},
	# Marble Sentinel: guards a Moonsilver in the Moonlit rocks (see
	# GameData.SENTINEL_*). "speed" is its patrol walk, "chase" its speed
	# when it comes for you. Marble: takes a quarter of the knockback.
	"sentinel": {"hp": 500.0, "speed": 55.0, "chase": 145.0, "vary": 0.05, "dmg": 25.0, "r": 18.0, "xp": 40,
		"orb": 0.5, "food": 0.25, "kit": 0.05, "item": 0.0, "magnet": 0.1, "h": 80.0,
		"eye": Color(0.6, 0.85, 1.0), "eyes": [Vector2(1, -67), Vector2(6, -67)], "eye_size": 1.8},
	# Bosses: their numbers are on the Bosses tab of the design sheet
	"horror": {"hp": 1300.0, "boss": true, "speed": 155.0, "vary": 0.0, "dmg": 20.0, "r": 40.0, "xp": 300,
		"orb": 1.0, "food": 1.0, "kit": 0.1, "item": 1.0, "magnet": 0.0, "h": 110.0,
		"eye": Color(1.0, 0.3, 0.85), "eyes": [Vector2(-10, -78), Vector2(2, -84), Vector2(14, -78)], "eye_size": 3.4},
}

## Names shown on the death screen's recap of what hit you.
const NAMES := {"crawler": "Bug", "hound": "Wolf", "brute": "Brute", "horror": "Night Horror", "sentinel": "Marble Sentinel", "fly": "Bristle Fly"}

const BODY := Color(0.14, 0.12, 0.14)

var main: Node
var kind := "crawler"
var hp := 10.0
var max_hp := 10.0
var speed := 90.0
var damage := 6.0
var next_hit := 0.0  # run time from which it can hit you again (GameData.SAME_MOB_HIT_GAP)
var radius := 12.0
var xp_value := 1
var dead := false

var facing := 1.0
var anim_t := 0.0
var flash := 0.0
var knock := Vector2.ZERO
var blink_t := 0.0
var last_seed := -1
var seed_off := 0
var eyes: GlowEyes
var sprite: Sprite2D
var eye_base := 2.0
var eye_scale := 1.0

# Effects from spells and items
var poison_dps := 0.0
var poison_t := 0.0
var poison_dur := 0.0
var poison_spread := false
var dart_due := -1.0  # Poison Darts: a dart is on its way and lands about then (Main.elapsed)
var burn_dps := 0.0
var burn_t := 0.0
var burn_spread := false
var last_wick := -10.0     # when the torch (Brimstone Wick) last burned it directly
var dot_tick := 0.0
var slow_amt := 0.0
var slow_t := 0.0
var flee_from := Vector2.ZERO  # Smoke Bomb: run away from this point
var flee_t := 0.0
var flee_mult := 1.0
var wander_dir := Vector2.ZERO  # Night Cloak: wander instead of chasing
var sep := Vector2.ZERO          # push away from crowding monsters, worked out every SEP_EVERY frames
const SEP_EVERY := 3
var path_check_t := randf() * 0.25  # time to the next "can I see the player?" check
var use_path := false               # something is in the way: follow the path map
var stuck_t := 0.0                  # how long it's been pinned against trees or rocks
var casting := false                # a boss standing still while it uses a mechanic
var no_contact := false             # a boss mechanic deals its own hit instead (Charge)
var shadow_t := 0.0                 # inside a Night Horror's Shadow Cloak: counts as in the dark
var shadow_bonus := 0.0             # ...and moves this much faster
# Marble Sentinel: where it started (it goes back there to reset) and where
# it's walking to
var home := Vector2.INF
var guard_rec = null                # its entry in Main.sentinel_spots
var chasing := false
var returning := false              # lost you: walking back home, healed on arrival
var return_t := 0.0
var patrol_to := Vector2.INF
var patrol_wait := 0.0
var patrol_t := 0.0
var charge_cd := 0.0
# Bristle Fly: its speed now and its bursts
var fly_t := 0.0
var fly_phase := Vector2.ZERO
var burst_t := 0.0
var burst_cd := 0.0
var charge_fx: Node = null         # its Charge going on now (HorrorMechanics.ChargeFx)


func setup(k: String, hp_scale: float) -> void:
	kind = k
	var d: Dictionary = TYPES[k]
	var base_hp: float = d["hp"] if d.has("hp") else d["hits"] * float(GameData.SKILLS["dagger"]["base"]["damage"])
	max_hp = base_hp * hp_scale
	hp = max_hp
	if k == "hound":
		speed = GameData.HOUND_SPEED
	else:
		var v: float = d.get("vary", 0.1)
		speed = d["speed"] * randf_range(1.0 - v, 1.0 + v)
	damage = d["dmg"]
	radius = d["r"]
	xp_value = d["xp"]
	seed_off = randi() % 1000
	anim_t = randf() * TAU
	if k == "fly":
		fly_phase = Vector2(randf() * TAU, randf() * TAU)
		burst_cd = randf_range(GameData.FLY_BURST_GAP[0], GameData.FLY_BURST_GAP[1])
	blink_t = randf_range(1.0, 5.0)


func _ready() -> void:
	var d: Dictionary = TYPES[kind]
	var art := "res://art/enemy_%s.png" % kind
	if ResourceLoader.exists(art):
		sprite = Sprite2D.new()
		sprite.texture = load(art)
		var s: float = d["h"] / float(sprite.texture.get_height())
		sprite.scale = Vector2(s, s)
		sprite.offset = Vector2(0, -sprite.texture.get_height() * 0.5)
		add_child(sprite)
	else:
		eyes = GlowEyes.new()
		eyes.color = d["eye"]
		eyes.points = d["eyes"]
		eye_base = d["eye_size"]
		eyes.size = eye_base
		add_child(eyes)
	if kind == "horror":
		var m := HorrorMechanics.new()
		m.boss = self
		add_child(m)


func _process(delta: float) -> void:
	if dead:
		return
	var p: Player = main.player
	var to_p := p.position - position
	var dist := to_p.length()
	var dir := to_p / maxf(dist, 0.001)

	_update_effects(delta)
	if dead:
		return
	if kind == "fly":
		speed = _fly_speed(delta)
	var spd := speed * (1.0 - slow_amt if slow_t > 0.0 else 1.0)
	if shadow_t > 0.0:
		shadow_t -= delta
		spd *= 1.0 + shadow_bonus

	# A Marble Sentinel walks about near its Moonsilver unless you come close
	var guarding := false
	if home != Vector2.INF:
		casting = is_instance_valid(charge_fx)  # stands for its wind-up; the charge moves it
		guarding = _guard(delta, p, dist)
		if guarding:
			dir = Vector2.ZERO
			if patrol_wait <= 0.0 and patrol_to != Vector2.INF:
				var to_t := patrol_to - position
				dir = to_t / maxf(to_t.length(), 0.001)
		if not guarding or returning:
			spd *= float(TYPES[kind]["chase"]) / speed

	# Chase the player, but don't stack on top of other monsters.
	# Smoke makes monsters run out of it; Night Cloak makes them wander.
	# Something in the way? Follow the path map round it instead of walking into it
	path_check_t -= delta
	if path_check_t <= 0.0 and not guarding:
		path_check_t = 0.25
		use_path = not MapLayout.segment_clear(position, p.position, radius * 0.8)
	if use_path and not guarding:
		var nd: Vector2 = main.nav.direction(position)
		if nd != Vector2.ZERO:
			dir = nd
	var move := dir * spd
	if flee_t > 0.0:
		var away := position - flee_from
		move = (away / maxf(away.length(), 0.001)) * spd * flee_mult
		dir = move.normalized()
	elif guarding:
		wander_dir = Vector2.ZERO
	elif p.cloaked:
		if wander_dir == Vector2.ZERO:
			wander_dir = Vector2.from_angle(randf() * TAU)
		move = wander_dir * spd * 0.6
		dir = wander_dir
	else:
		wander_dir = Vector2.ZERO
	# Crowding: in a big crowd this is the costliest part, so each monster
	# only works it out every SEP_EVERY frames (spread out) and keeps it between
	if (Engine.get_process_frames() + seed_off) % SEP_EVERY == 0:
		sep = main.crowd_push(self)
	# Crowding pushes monsters apart, but never makes them faster than their own speed
	move = (move + sep * 6.0).limit_length(spd * maxf(flee_mult if flee_t > 0.0 else 1.0, 1.0))
	# While being knocked back a monster barely moves on its own, so the push shows
	move *= clampf(1.0 - knock.length() / 150.0, 0.15, 1.0)
	if casting:
		move = Vector2.ZERO
	knock = knock.move_toward(Vector2.ZERO, KNOCK_SLOW * delta)
	var before := position
	var step := (move + knock) * delta
	position = MapLayout.resolve(position + step, radius)
	_check_stuck(delta, step.length(), position.distance_to(before), p)

	if absf(dir.x) > 0.2 and not casting:
		facing = signf(dir.x)
	if dist < radius + p.radius and not no_contact:
		p.take_hit(damage, self)

	if home != Vector2.INF:
		anim_t += delta * move.length() * 0.08  # stands still when it stops
	else:
		anim_t += delta * speed * 0.08
	flash = maxf(0.0, flash - delta)
	var tint := Color.WHITE
	if poison_t > 0.0:
		tint = Color(0.6, 1.0, 0.5)
	elif burn_t > 0.0 or main.elapsed - last_wick < 0.6:
		tint = Color(1.0, 0.7, 0.5)
	modulate = Color(3.0, 3.0, 3.0) if flash > 0.0 else tint

	if eyes:
		if not is_equal_approx(p.eye_vis, eye_scale):
			eye_scale = p.eye_vis
			eyes.size = eye_base * eye_scale
			eyes.queue_redraw()
		eyes.scale.x = facing
		blink_t -= delta
		eyes.visible = blink_t > 0.0
		if blink_t < -0.12:
			blink_t = randf_range(2.0, 6.0)
	if sprite:
		sprite.flip_h = facing < 0.0
		sprite.position.y = -absf(sin(anim_t)) * 3.0
		sprite.rotation = sin(anim_t) * 0.06

	# Redraw a few times a second for a stop-motion, hand-drawn feel
	if main.boil_seed != last_seed:
		last_seed = main.boil_seed
		queue_redraw()

	# Monsters left far behind are moved back near the player (Sentinels stay
	# by their Moonsilver: Main puts them away instead)
	if dist > 1900.0 and home == Vector2.INF:
		main.relocate_enemy(self)


## A monster pinned against trees or rocks (trying to move but hardly
## getting anywhere) for STUCK_TIME s hops to the nearest open spot it fits
## in with a clear way to you: a big one can end up in a pocket between lone
## rocks whose gaps are too narrow for it. No such spot near? Moved back
## near you like a monster left behind.
const STUCK_TIME := 1.5
const STUCK_SEARCH := 480.0

func _check_stuck(delta: float, wanted: float, moved: float, p: Player) -> void:
	if casting or wanted < 0.3 or moved >= wanted * 0.25:
		stuck_t = maxf(0.0, stuck_t - delta * 2.0)
		return
	stuck_t += delta
	if stuck_t < STUCK_TIME:
		return
	stuck_t = 0.0
	var area := MapLayout.area_at(position)
	var r := radius + 16.0
	while r <= STUCK_SEARCH:
		for k in 16:
			var spot := position + Vector2.from_angle(TAU * k / 16.0) * r
			if not MapLayout.is_open(spot, radius + 4.0):
				continue
			if home != Vector2.INF and MapLayout.area_at(spot) != area:
				continue  # a Marble Sentinel stays in its Moonlit rocks
			if MapLayout.segment_clear(spot, p.position, radius):
				position = spot
				return
		r += 24.0
	if home == Vector2.INF:
		main.relocate_enemy(self)


## Bristle Fly: drifts between FLY_SPEED_MIN and FLY_SPEED_MAX all the
## time, never steady, and now and then darts at FLY_BURST_SPEED.
func _fly_speed(delta: float) -> float:
	fly_t += delta
	if burst_t > 0.0:
		burst_t -= delta
		return GameData.FLY_BURST_SPEED
	burst_cd -= delta
	if burst_cd <= 0.0:
		burst_t = GameData.FLY_BURST_TIME
		burst_cd = GameData.FLY_BURST_TIME + randf_range(GameData.FLY_BURST_GAP[0], GameData.FLY_BURST_GAP[1])
		return GameData.FLY_BURST_SPEED
	# Two waves at odd speeds, so it speeds up and slows down without a pattern
	var w := 0.5 + 0.3 * sin(fly_t * 1.9 + fly_phase.x) + 0.2 * sin(fly_t * 4.7 + fly_phase.y)
	return lerpf(GameData.FLY_SPEED_MIN, GameData.FLY_SPEED_MAX, clampf(w, 0.0, 1.0))


## Marble Sentinel: while it's after you, now and then it charges
## (GameData.SENTINEL_CHARGE), just like the Night Horror's Charge.
func _try_charge(delta: float, p: Player, dist: float) -> void:
	charge_cd -= delta
	var c: Dictionary = GameData.SENTINEL_CHARGE
	if is_instance_valid(charge_fx) or charge_cd > 0.0 or dist > float(c["trigger"]) or p.dead:
		return
	charge_cd = float(c["cooldown"])
	var fx := HorrorMechanics.ChargeFx.new()
	fx.main = main
	fx.boss = self
	fx.cfg = c
	fx.source = "Marble Sentinel's Charge"
	fx.show_lane = false
	fx.stay_area = WorldChunks.MOONLIT  # never charges out of the Moonlit rocks
	fx.damage = float(c["damage"]) * damage / float(TYPES[kind]["dmg"])  # grows with its hits
	main.ground_fx.add_child(fx)
	charge_fx = fx


## Marble Sentinel: decides whether it is after you, and if not, where it
## walks next. Returns true while it's on patrol.
func _guard(delta: float, p: Player, dist: float) -> bool:
	if is_instance_valid(charge_fx):
		return false  # mid-charge: let it finish
	var in_moonlit := MapLayout.area_at(p.position) == WorldChunks.MOONLIT
	if chasing:
		# Gives up only once you leave the Moonlit rocks
		if p.dead or not in_moonlit:
			chasing = false
			returning = true
			return_t = 0.0
			patrol_wait = 0.0
	elif dist < GameData.SENTINEL_AGGRO and in_moonlit and not p.dead and not p.cloaked:
		chasing = true
		returning = false
		charge_cd = float(GameData.SENTINEL_CHARGE["first"])
	if chasing:
		_try_charge(delta, p, dist)
		return false
	if returning:
		# Back to its Moonsilver; once there it's healed to full
		return_t += delta
		patrol_to = home
		if position.distance_to(home) < 16.0 or return_t > GameData.SENTINEL_RETURN_MAX:
			if return_t > GameData.SENTINEL_RETURN_MAX:
				position = home  # stuck on the way: it just gets there
			returning = false
			hp = max_hp
			poison_t = 0.0
			burn_t = 0.0
			slow_t = 0.0
			patrol_to = Vector2.INF
		return true
	if patrol_wait > 0.0:
		patrol_wait -= delta
		return true
	patrol_t += delta
	if patrol_to == Vector2.INF or position.distance_to(patrol_to) < 8.0 or patrol_t > 25.0:
		if patrol_to != Vector2.INF and patrol_t <= 25.0:
			patrol_wait = randf_range(0.6, 2.0)  # stops a moment at each spot
		patrol_t = 0.0
		# Somewhere else in its patch, well in from the edge, not too far off
		var pts: Array = guard_rec["deep"]
		patrol_to = pts[randi() % pts.size()]
		for i in 16:
			var c: Vector2 = pts[randi() % pts.size()] + Vector2(randf_range(-100, 100), randf_range(-100, 100))
			if c.distance_to(position) < GameData.SENTINEL_PATROL_STEP and MapLayout.is_open(c, radius):
				patrol_to = c
				break
	return true


const KNOCK_SLOW := 600.0  # how fast a knockback dies away (px/s each second)


## The push speed that knocks a monster back `dist` px in all.
static func knock_speed(dist: float) -> float:
	return sqrt(2.0 * KNOCK_SLOW * maxf(dist, 0.0))


func take_damage(amount: float, kb: Vector2) -> void:
	if dead:
		return
	amount *= main.player.damage_mult  # Whetted Edge (crafted at the Camp)
	hp -= amount
	flash = 0.08
	knock += kb * (0.25 if kind in ["brute", "horror", "sentinel"] else 1.0)
	if hp <= 0.0:
		dead = true
		# Spreading poison / flame jumps to the nearest monster
		if poison_t > 0.0 and poison_spread:
			var n: Enemy = main.nearest_enemy(position, 300.0, self)
			if n:
				n.apply_poison(poison_dps, poison_dur, true)
		if burn_t > 0.0 and burn_spread:
			var n2: Enemy = main.nearest_enemy(position, 300.0, self)
			if n2:
				n2.apply_burn(burn_dps, maxf(2.0, burn_t), true)
		if guard_rec != null:
			guard_rec["dead"] = true  # stays dead for the run
		main.on_enemy_killed(self)
		queue_free()


## Poison Darts: damage over time. A new dose refreshes the timer and keeps
## the stronger damage.
func apply_poison(dps: float, dur: float, spread: bool) -> void:
	poison_dps = maxf(dps, poison_dps if poison_t > 0.0 else 0.0)
	poison_t = maxf(poison_t, dur)
	poison_dur = dur
	poison_spread = poison_spread or spread


## Brimstone Wick: keeps burning after the monster leaves your torch.
func apply_burn(dps: float, dur: float, spread: bool) -> void:
	burn_dps = maxf(dps, burn_dps if burn_t > 0.0 else 0.0)
	burn_t = maxf(burn_t, dur)
	burn_spread = burn_spread or spread


func apply_slow(amount: float, dur: float) -> void:
	slow_amt = clampf(maxf(amount, slow_amt if slow_t > 0.0 else 0.0), 0.0, 0.6)
	slow_t = maxf(slow_t, dur)


func _update_effects(delta: float) -> void:
	slow_t = maxf(0.0, slow_t - delta)
	flee_t = maxf(0.0, flee_t - delta)
	if poison_t <= 0.0 and burn_t <= 0.0:
		return
	dot_tick -= delta
	if dot_tick <= 0.0:
		dot_tick = 0.25
		var dmg := 0.0
		if poison_t > 0.0:
			dmg += poison_dps * 0.25
		# Afterburn only counts once the torch stops burning it directly
		if burn_t > 0.0 and main.elapsed - last_wick > 0.6:
			dmg += burn_dps * 0.25
		poison_t = maxf(0.0, poison_t - 0.25)
		burn_t = maxf(0.0, burn_t - 0.25)
		if dmg > 0.0:
			take_damage(dmg, Vector2.ZERO)


# ---------------------------------------------------------------- drawing --

## Monsters are drawn by hand with many ink strokes, which is slow to draw
## hundreds of times a frame. So at the start of a run each kind is drawn
## once into small pictures: BOIL_FRAMES wobbles x ANIM_FRAMES steps of its
## walk. A monster just shows the right picture (one draw call), switching
## when the lines "boil", which keeps the stop-motion, hand-drawn look.
const BOIL_FRAMES := 3
const ANIM_FRAMES := 8
const BAKE_SCALE := 2.0  # pictures are drawn at twice the size so they stay sharp
## Picture box for each kind: half width, top, bottom (px, feet at 0).
const BOX := {"crawler": [36.0, -34.0, 10.0], "hound": [40.0, -48.0, 10.0], "brute": [42.0, -66.0, 12.0], "horror": [56.0, -128.0, 16.0], "sentinel": [34.0, -86.0, 10.0], "fly": [64.0, -90.0, 12.0]}
static var frames := {}  # kind -> Array of textures


## Draws every kind's pictures. Called once when a run starts; `host` keeps
## the small viewports that hold them.
static func bake(host: Node) -> void:
	frames.clear()
	for k in BOX:
		var box: Array = BOX[k]
		var size := Vector2i(int(box[0] * 2.0 * BAKE_SCALE), int((box[2] - box[1]) * BAKE_SCALE))
		var list := []
		for b in BOIL_FRAMES:
			for a in ANIM_FRAMES:
				var vp := SubViewport.new()
				vp.size = size
				vp.transparent_bg = true
				vp.disable_3d = true
				vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				var d := Baker.new()
				d.kind = k
				d.s = b * 9173 + 11
				d.ph = TAU * a / ANIM_FRAMES
				d.position = Vector2(box[0], -box[1]) * BAKE_SCALE
				d.scale = Vector2.ONE * BAKE_SCALE
				vp.add_child(d)
				host.add_child(vp)
				list.append(vp.get_texture())
		frames[k] = list


class Baker:
	extends Node2D
	var kind := ""
	var s := 0
	var ph := 0.0

	func _draw() -> void:
		Enemy.draw_kind(self, kind, float(Enemy.TYPES[kind]["r"]), s, ph)


## One pose of a monster, facing right, with its feet at (0, 0).
static func draw_kind(ci: CanvasItem, k: String, r: float, s: int, ph: float) -> void:
	ci.draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, r * 1.1, r * 0.35, 10, 0, 0.0), Color(0, 0, 0, 0.3))
	match k:
		"crawler": _draw_crawler(ci, s, ph)
		"hound": _draw_hound(ci, s, ph)
		"brute": _draw_brute(ci, s, ph)
		"horror": _draw_horror(ci, s, ph)
		"sentinel": _draw_sentinel(ci, s, ph)
		"fly": _draw_fly(ci, s, ph)


func _frame() -> int:
	var a := int(fposmod(anim_t, TAU) / TAU * ANIM_FRAMES) % ANIM_FRAMES
	return ((last_seed + seed_off) % BOIL_FRAMES) * ANIM_FRAMES + a


func _draw() -> void:
	if sprite:
		return
	if frames.has(kind):
		var box: Array = BOX[kind]
		draw_set_transform(Vector2.ZERO, 0, Vector2(facing, 1))
		draw_texture_rect(frames[kind][_frame()], Rect2(-box[0], box[1], box[0] * 2.0, box[2] - box[1]), false)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		draw_set_transform(Vector2.ZERO, 0, Vector2(facing, 1))
		draw_kind(self, kind, radius, last_seed * 31 + seed_off, anim_t)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if kind == "horror":
		var w := 70.0
		draw_rect(Rect2(-w / 2, -130, w, 6), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w / 2, -130, w * hp / max_hp, 6), Color(0.8, 0.15, 0.3))


static func _draw_crawler(ci: CanvasItem, s: int, ph: float) -> void:
	for i in 3:
		for side in [-1.0, 1.0]:
			var lift := maxf(0.0, sin(ph + i * 2.1 + (0.0 if side > 0.0 else PI))) * 4.0
			var pts := PackedVector2Array([
				Vector2(side * (2.0 + i * 3.0), -9.0),
				Vector2(side * (8.0 + i * 4.0), -16.0 - lift),
				Vector2(side * (11.0 + i * 4.0), -lift * 0.5),
			])
			Scribble.line(ci, pts, s + i * 7 + int(side * 2.0), 1.6)
	var bob := sin(ph * 2.0)
	Scribble.shape(ci, Scribble.ellipse(Vector2(0, -11 - bob), 11, 7, 11, s, 0.15), BODY, s)
	for i in 4:  # spines
		var x := -7.0 + i * 4.0
		Scribble.stroke(ci, Vector2(x, -16 - bob), Vector2(x - 3, -22 - bob + i % 2 * 2), s + 40 + i, 1.5)


static func _draw_hound(ci: CanvasItem, s: int, ph: float) -> void:
	var hips := [Vector2(-11, -15), Vector2(-7, -15), Vector2(7, -15), Vector2(11, -15)]
	for i in 4:
		var off: float = [0.0, 0.6, PI, PI + 0.6][i]
		var hip: Vector2 = hips[i]
		var lift := maxf(0.0, sin(ph + off)) * 4.0
		var foot := hip + Vector2(sin(ph + off) * 7.0, 15.0 - lift)
		var knee := (hip + foot) * 0.5 + Vector2(-3, 0)
		Scribble.line(ci, PackedVector2Array([hip, knee, foot]), s + i * 5, 2.0)
	var bob := sin(ph * 2.0) * 1.5
	Scribble.stroke(ci, Vector2(-15, -19 + bob), Vector2(-27, -27 + bob), s + 30, 2.0)  # tail
	Scribble.shape(ci, Scribble.ellipse(Vector2(0, -19 + bob), 16, 7, 12, s, 0.12), BODY, s + 1)
	Scribble.shape(ci, PackedVector2Array([
		Vector2(12, -30 + bob), Vector2(17, -33 + bob), Vector2(30, -25 + bob), Vector2(17, -20 + bob), Vector2(11, -22 + bob),
	]), BODY, s + 2)  # head and snout
	Scribble.shape(ci, PackedVector2Array([Vector2(13, -31 + bob), Vector2(14, -39 + bob), Vector2(17, -32 + bob)]), BODY, s + 3, 1.5)
	var back := PackedVector2Array()  # bristling back
	for i in 7:
		back.append(Vector2(-13 + i * 4, -25 + bob - (3.0 if i % 2 == 0 else 0.0)))
	Scribble.line(ci, back, s + 4, 1.6)


static func _draw_brute(ci: CanvasItem, s: int, ph: float) -> void:
	var sw := sin(ph) * 5.0
	Scribble.stroke(ci, Vector2(-10, -14), Vector2(-11 + sw, 0), s + 1, 5.0, BODY)
	Scribble.stroke(ci, Vector2(10, -14), Vector2(9 - sw, 0), s + 2, 5.0, BODY)
	Scribble.stroke(ci, Vector2(-14, -36), Vector2(-22 - sw, -6), s + 3, 6.0, Scribble.INK)
	var bob := absf(sin(ph)) * 2.0
	Scribble.shape(ci, Scribble.ellipse(Vector2(0, -32 - bob), 22, 21, 14, s, 0.1), BODY, s + 4, 3.0)
	Scribble.shape(ci, Scribble.ellipse(Vector2(14, -45 - bob), 9, 8, 10, s + 5, 0.1), BODY, s + 6, 2.5)
	Scribble.stroke(ci, Vector2(14, -36), Vector2(24 + sw, -4), s + 7, 6.0, Scribble.INK)
	Scribble.line(ci, PackedVector2Array([Vector2(12, -40 - bob), Vector2(15, -38 - bob), Vector2(18, -40 - bob), Vector2(21, -38 - bob)]), s + 8, 1.4, Color(0.6, 0.55, 0.45))


## Bristle Fly: a big hairy fly hovering above the ground: a big, long
## front section with two small buzzing wings, a small flat stub behind,
## dangling legs and black bristles all over.
static func _draw_fly(ci: CanvasItem, s: int, ph: float) -> void:
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2(FLY_SCALE, FLY_SCALE))  # drawn small, shown big
	var bob := sin(ph * 2.0) * 2.5
	var hair := Color(0.03, 0.03, 0.03)  # black bristles
	# Dangling legs, under the thorax
	for i in 3:
		var x := -2.0 + i * 6.0
		var sw := sin(ph * 2.0 + i) * 2.0
		Scribble.line(ci, PackedVector2Array([Vector2(x, -21 + bob), Vector2(x - 2 + sw, -13 + bob), Vector2(x + sw, -7 + bob)]), s + i, 1.4)
	# The front section (thorax) is the big, long part; the back section
	# (abdomen) is a small, flat stub behind it
	var abd := Vector2(-22, -31 + bob)
	var thx := Vector2(0, -32 + bob)
	Scribble.shape(ci, Scribble.ellipse(abd, 6.5, 7.0, 12, s, 0.12), BODY, s + 4, 2.2)
	Scribble.shape(ci, Scribble.ellipse(thx, 21, 16, 14, s + 5, 0.12), BODY, s + 6, 2.4)
	for i in 3:  # stripes across the abdomen
		var x := abd.x - 3.5 + i * 3.5
		var hh := 6.5 * sqrt(maxf(0.0, 1.0 - pow((x - abd.x) / 6.5, 2.0))) - 1.0  # stays inside the rounder shape
		Scribble.stroke(ci, Vector2(x, abd.y - hh), Vector2(x + 1, abd.y + hh), s + 7 + i, 1.3, Color(0.25, 0.2, 0.16))
	# Bristles sticking out all round
	for i in 20:
		var a := TAU * i / 20.0
		var c := abd if cos(a) < -0.7 else thx
		var rx := 6.5 if c == abd else 21.0
		var ry := 7.0 if c == abd else 16.0
		var at := c + Vector2(cos(a) * rx, sin(a) * ry)
		var out := at + Vector2(cos(a), sin(a)) * (4.0 + float((s + i * 7) % 3))
		Scribble.stroke(ci, at, out, s + 20 + i, 1.0, hair)
	# Head, with the eyes (the glowing eyes sit on top of these)
	Scribble.shape(ci, Scribble.ellipse(Vector2(21, -32 + bob), 7, 6.5, 10, s + 8, 0.1), BODY, s + 9, 1.8)
	Scribble.stroke(ci, Vector2(26, -29 + bob), Vector2(30, -24 + bob), s + 10, 1.4)  # mouthparts
	# Two small wings from the top of the thorax, spread in a V, buzzing
	var root := thx + Vector2(3, -14)
	var flap := sin(ph * 8.0) * 0.25
	for ang in [-2.25, -1.45]:  # one swept back, one held up
		var d := Vector2.from_angle(ang + flap)
		var mid := root + d * 9.0
		var wing := PackedVector2Array()
		for k in 10:
			var t := TAU * k / 10.0
			wing.append(mid + d * cos(t) * 9.0 + d.orthogonal() * sin(t) * 4.0)
		ci.draw_colored_polygon(wing, Color(0.75, 0.8, 0.85, 0.4))
		Scribble.line(ci, wing + PackedVector2Array([wing[0]]), s + 31, 0.8, Color(0.85, 0.9, 0.95, 0.7), 0.2)
		ci.draw_line(root, root + d * 16.0, Color(0.6, 0.65, 0.7, 0.6), 0.8)  # the wing's vein
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
const FLY_SCALE := 1.5


## Marble Sentinel: a pale marble figure, two legs and two arms, its torso
## three separate triangles stacked with gaps between (chest, belly, hips)
## and its head a smaller triangle, veined grey.
static func _draw_sentinel(ci: CanvasItem, s: int, ph: float) -> void:
	var marble := Color(0.82, 0.81, 0.86)
	var shade := Color(0.6, 0.6, 0.68)
	var vein := Color(0.45, 0.45, 0.55)
	var sw := sin(ph) * 6.0
	var bob := absf(sin(ph)) * 1.5
	# Legs: thick marble blocks, stepping in turn
	Scribble.stroke(ci, Vector2(-5, -30 - bob), Vector2(-6 + sw, 0), s + 1, 6.0, shade)
	Scribble.stroke(ci, Vector2(5, -30 - bob), Vector2(4 - sw, 0), s + 2, 6.0, marble)
	# Back arm, behind the torso
	Scribble.stroke(ci, Vector2(-15, -55 - bob), Vector2(-19 - sw * 0.6, -26 - bob), s + 3, 5.0, shade)
	# Torso: three separate upside-down triangles, getting smaller from the
	# wide chest down to the hips, with a little gap between each
	var parts := [[17.0, -58.0, -46.0], [11.5, -44.0, -36.0], [7.0, -34.0, -27.0]]
	for i in 3:
		var pt: Array = parts[i]
		var w: float = pt[0]
		var tri := PackedVector2Array([Vector2(-w, pt[1] - bob), Vector2(w, pt[1] - bob), Vector2(0, pt[2] - bob)])
		Scribble.shape(ci, tri, marble if i != 1 else marble.darkened(0.06), s + 4 + i, 2.2, 0.4)
	Scribble.line(ci, PackedVector2Array([Vector2(-9, -56 - bob), Vector2(-4, -51 - bob), Vector2(-5, -48 - bob)]), s + 5, 1.0, vein, 0.6)
	Scribble.line(ci, PackedVector2Array([Vector2(5, -43 - bob), Vector2(2, -39 - bob)]), s + 6, 1.0, vein, 0.6)
	# Head: a triangle pointing up, on a short neck
	Scribble.stroke(ci, Vector2(0, -58 - bob), Vector2(1, -62 - bob), s + 7, 4.0, shade)
	var head := PackedVector2Array([Vector2(-8, -61 - bob), Vector2(10, -61 - bob), Vector2(2, -80 - bob)])
	Scribble.shape(ci, head, marble, s + 8, 2.2, 0.4)
	Scribble.line(ci, PackedVector2Array([Vector2(-2, -64 - bob), Vector2(1, -71 - bob)]), s + 9, 0.9, vein, 0.5)
	# Front arm, swinging against the step
	Scribble.stroke(ci, Vector2(15, -55 - bob), Vector2(20 + sw * 0.6, -26 - bob), s + 10, 5.0, marble)
	ci.draw_circle(Vector2(20 + sw * 0.6, -25 - bob), 3.5, marble)


static func _draw_horror(ci: CanvasItem, s: int, ph: float) -> void:
	for i in 7:
		var x := -28.0 + i * 9.0
		var sway := sin(ph + i * 0.9) * 8.0
		Scribble.line(ci, PackedVector2Array([Vector2(x, -40), Vector2(x + sway, -18), Vector2(x - sway * 0.5, 0)]), s + i, 3.0)
	Scribble.shape(ci, Scribble.ellipse(Vector2(0, -65), 34, 38, 18, s, 0.12), BODY, s + 10, 3.5)
	for i in 5:
		var x := -16.0 + i * 8.0
		Scribble.stroke(ci, Vector2(x, -98), Vector2(x * 1.3, -116 + absf(x) * 0.3), s + 20 + i, 2.5)
	var mouth := PackedVector2Array()
	for i in 9:
		mouth.append(Vector2(-14 + i * 4, -58 + (3.0 if i % 2 == 0 else -2.0)))
	Scribble.line(ci, mouth, s + 30, 1.8, Color(0.7, 0.65, 0.55))
