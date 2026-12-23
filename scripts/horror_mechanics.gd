class_name HorrorMechanics
extends Node
## The Night Horror's mechanics, from the Mechanics table on the Bosses tab of
## the design sheet (numbers in GameData.BOSS_MECHANICS["horror"]):
##  1. Shadow Cloak: every so often a pool of shadow spreads round it for a
##     moment. Other monsters inside count as in the dark, so light-only spells
##     can't target them, and they move a little faster.
##  2. Eye Beams: when you come close it stops, its eyes flare and a glowing
##     line on the floor shows the beam's path. A moment later it fires a beam
##     from all three eyes, meeting at one spot just in front of it, that runs
##     out fast along the line, then chases you,
##     leaving a path of purple flame that burns while you stand in it. The
##     beam hurts when it touches you.
##  3. Moonfall: as soon as the beam starts chasing you, moons start falling
##     round you, one a second. A purple circle on the ground shows where each
##     one will land, giving you time to step out before it hits.
##  4. Charge: it rears back and scrapes the ground twice, then charges
##     straight at where you were. If it hits you, you're stunned a moment.

var boss: Enemy
var main: Node
var dmg_scale := 1.0   # later Horrors hit harder; their mechanics too
var age := 0.0

var cloak_next := 0.0
var cloak_t := 0.0
var cloak_fx: ShadowPool

var beam_cd := 0.0
var beam: EyeBeam

var moon_cd := 0.0
var moon_t := 0.0      # time left of the current Moonfall
var moon_next := 0.0   # until the next moon starts falling
var moons_left := 0    # moons still to fall this Moonfall
var moon_beam: EyeBeam # the beam that set off the last Moonfall

var charge_next := 0.0
var charge: ChargeFx   # the Charge going on now (wind-up, then the run)


func _ready() -> void:
	main = boss.main
	dmg_scale = boss.damage / float(Enemy.TYPES[boss.kind]["dmg"])
	cloak_next = float(_m("shadow_cloak")["first"])
	charge_next = float(_m("charge")["first"])


func _m(id: String) -> Dictionary:
	return GameData.BOSS_MECHANICS["horror"][id]


func _process(delta: float) -> void:
	if boss.dead:
		return
	age += delta
	_shadow_cloak(delta)
	_eye_beams(delta)
	_moonfall(delta)
	_charge(delta)
	boss.casting = (is_instance_valid(beam) and not beam.finished) or is_instance_valid(charge)


func _exit_tree() -> void:
	# The Horror died: its shadow and beam go with it (flames burn out on their own)
	if is_instance_valid(cloak_fx):
		cloak_fx.queue_free()
	_raise(false)
	if is_instance_valid(beam):
		if is_instance_valid(beam.tell_line):
			beam.tell_line.queue_free()
		beam.queue_free()
	if is_instance_valid(charge):
		charge.queue_free()
	if boss:
		boss.casting = false
		boss.no_contact = false
		boss.rotation = 0.0


# ------------------------------------------------------- 1. Shadow Cloak --

func _shadow_cloak(delta: float) -> void:
	var m := _m("shadow_cloak")
	if cloak_t <= 0.0 and age >= cloak_next:
		cloak_t = float(m["duration"])
		cloak_next = age + float(m["cooldown"])
		if not is_instance_valid(cloak_fx):
			cloak_fx = ShadowPool.new()
			cloak_fx.main = main
			cloak_fx.boss = boss
			main.fx_layer.add_child(cloak_fx)
		cloak_fx.radius = float(m["radius"])
		cloak_fx.duration = cloak_t
		cloak_fx.t = 0.0
		cloak_fx.visible = true
		_raise(true)
	if cloak_t <= 0.0:
		return
	cloak_t -= delta
	cloak_fx.position = boss.position
	for e in main.query_enemies(boss.position, float(m["radius"])):
		if e != boss:
			e.shadow_t = 0.15  # renewed every frame they stay inside
			e.shadow_bonus = float(m["speed_bonus"])
	if cloak_t <= 0.0:
		cloak_fx.visible = false
		_raise(false)


## The shadow is drawn over everything inside it; the Horror itself and you
## are lifted above it while it lasts, so you never lose sight of either.
func _raise(on: bool) -> void:
	var z := 6 if on else 0  # the shadow sits in the air layer (z 5)
	if is_instance_valid(boss):
		boss.z_index = z
	if is_instance_valid(main) and is_instance_valid(main.player):
		main.player.z_index = z


# --------------------------------------------------------- 2. Eye Beams --

func _eye_beams(delta: float) -> void:
	beam_cd -= delta
	if is_instance_valid(beam) or is_instance_valid(charge) or beam_cd > 0.0 or cloak_t > 0.0:
		return  # one thing at a time
	var m := _m("eye_beams")
	var p: Player = main.player
	if p.dead or p.position.distance_to(boss.position) > float(m["cast_range"]):
		return
	beam_cd = float(m["cooldown"])
	beam = EyeBeam.new()
	beam.main = main
	beam.boss = boss
	beam.cfg = m
	beam.dmg_scale = dmg_scale
	main.fx_layer.add_child(beam)


# ----------------------------------------------------------- 3. Moonfall --

func _moonfall(delta: float) -> void:
	moon_cd -= delta
	var m := _m("moonfall")
	# Sets off when the Eye Beams finish their run and start chasing you
	if moon_t <= 0.0 and moon_cd <= 0.0 and is_instance_valid(beam) and beam.run_done and moon_beam != beam:
		moon_beam = beam
		moon_cd = float(m["cooldown"])
		moon_t = float(m["duration"])
		moon_next = 0.0
		moons_left = int(round(float(m["duration"]) / float(m["every"])))  # 6 s, one every 0.5 s = 12
	if moon_t <= 0.0:
		return
	moon_t -= delta
	moon_next -= delta
	var p: Player = main.player
	if moon_next <= 0.0 and moons_left > 0 and not p.dead:
		moon_next += float(m["every"])
		moons_left -= 1
		# Every other moon aims at where you'll be when it lands (if you keep
		# going the same way), so running straight doesn't leave them all behind
		var aim := p.position
		if moons_left % 2 == 1:
			aim += p.velocity * float(m["tell"])
		var at := aim + Vector2.from_angle(randf() * TAU) * float(m["area"]) * sqrt(randf())
		var moon := Moon.new()
		moon.main = main
		moon.boss = boss
		moon.position = at
		moon.radius = float(m["radius"])
		moon.tell = float(m["tell"])
		moon.damage = float(m["damage"]) * dmg_scale
		main.ground_fx.add_child(moon)


# ------------------------------------------------------------- 4. Charge --

func _charge(_delta: float) -> void:
	if is_instance_valid(charge) or is_instance_valid(beam) or age < charge_next:
		return
	var m := _m("charge")
	var p: Player = main.player
	if p.dead or p.position.distance_to(boss.position) > float(m["distance"]):
		return
	charge_next = age + float(m["cooldown"])
	charge = ChargeFx.new()
	charge.main = main
	charge.boss = boss
	charge.cfg = m
	charge.damage = float(m["damage"]) * dmg_scale
	main.ground_fx.add_child(charge)


## The dark pool of Shadow Cloak, drawn over everything inside it.
## The pool of Shadow Cloak: true darkness. A solid black pool drawn over
## everything inside it (ground, rocks, pickups, monsters) with only its
## wobbling purple outline and the glowing eyes of the monsters inside
## showing through.
class ShadowPool extends Node2D:
	var main: Node
	var boss: Enemy
	var radius := 100.0
	var duration := 2.0
	var t := 0.0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED  # no light gets in, and the rim shows in the dark
		material = m

	func _process(delta: float) -> void:
		if not visible:
			return
		t += delta
		queue_redraw()

	func _draw() -> void:
		# Fades in quickly and out at the end; the edge creeps and wobbles
		var a := clampf(t / 0.25, 0.0, 1.0) * clampf((duration - t) / 0.35, 0.0, 1.0)
		var c := Vector2(0, -10)
		var pts := PackedVector2Array()
		for i in 48:
			var ang := TAU * i / 48.0
			var wob := 1.0 + 0.06 * sin(ang * 5.0 + t * 4.0)
			pts.append(c + Vector2.from_angle(ang) * radius * wob)
		draw_colored_polygon(pts, Color(0.0, 0.0, 0.0, 0.97 * a))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.3, 0.1, 0.5, 0.5 * a), 7.0, true)
		draw_polyline(pts, Color(0.7, 0.4, 1.0, 0.85 * a), 2.5, true)
		# All you can see of the monsters inside: their eyes
		for e in main.query_enemies(position, radius + 40.0):
			if e == boss or e.shadow_t <= 0.0:
				continue
			var d: Dictionary = Enemy.TYPES[e.kind]
			var sz: float = e.eye_base * e.eye_scale
			var col: Color = d["eye"]
			for pt: Vector2 in d["eyes"]:
				var at: Vector2 = e.position + Vector2(pt.x * e.facing, pt.y) - position
				if (at - c).length() > radius:
					continue  # that eye is outside the shadow: it's drawn as usual
				draw_circle(at, sz * 2.2, Color(col.r, col.g, col.b, 0.2 * a))
				draw_circle(at, sz, Color(col.r, col.g, col.b, a))


## One Eye Beams attack: the path line shows for a moment while its eyes flare,
## then the beam starts just in front of it, runs out fast along the line to
## just past where you were, then chases you, leaving flames.
class EyeBeam extends Node2D:
	var main: Node
	var boss: Enemy
	var cfg: Dictionary
	var dmg_scale := 1.0
	var t := 0.0
	var dir := Vector2.RIGHT
	var start := Vector2.ZERO   # where the line starts (just in front of the boss)
	var end := Vector2.ZERO     # the far end of the tell line
	var hit_pos := Vector2.ZERO # where the beam touches the ground now
	var firing := false
	var run_done := false
	var finished := false
	var last_flame := Vector2.INF
	var hit_gap := 0.0
	var tell_line: Node2D
	var hum: AudioStreamPlayer  # the beam's electric sound

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED  # glows in the dark
		material = m
		var to_p: Vector2 = main.player.position - boss.position
		dir = to_p.normalized() if to_p.length() > 1.0 else Vector2(boss.facing, 0)
		boss.facing = signf(dir.x) if absf(dir.x) > 0.05 else boss.facing
		start = boss.position + dir * float(cfg["start_gap"])
		# The first line runs to just past where you are as it starts casting
		# (never further than its reach), then the beam chases you from there
		var reach := minf(to_p.length() + float(cfg["overshoot"]), float(cfg["max_range"]))
		end = boss.position + dir * maxf(reach, float(cfg["start_gap"]) + 1.0)
		hit_pos = start
		# The path line goes on the floor layer with the flames: above the
		# ground, under you, and added on as light so it shows in the dark too
		tell_line = TellLine.new()
		tell_line.beam = self
		var add := CanvasItemMaterial.new()
		add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		tell_line.material = add
		main.ground_fx.add_child(tell_line)

	func _exit_tree() -> void:
		if is_instance_valid(tell_line):
			tell_line.queue_free()
		if not finished:
			main.sfx.stop_span(hum)  # the Horror died mid-beam

	## Where its three eyes are now (they turn with it)
	func eyes() -> Array[Vector2]:
		var out: Array[Vector2] = []
		for pt: Vector2 in Enemy.TYPES["horror"]["eyes"]:
			out.append(boss.position + Vector2(pt.x * boss.facing, pt.y))
		return out

	func _process(delta: float) -> void:
		if not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		t += delta
		var tell := float(cfg["tell"])
		if t >= tell + float(cfg["duration"]):
			finished = true
			queue_free()
			return
		if t >= tell:
			if not firing:
				hum = main.sfx.play_span("eye_beam", float(cfg["duration"]))
			firing = true
			if not run_done:
				# Out along the tell line, fast
				hit_pos = hit_pos.move_toward(end, float(cfg["run_speed"]) * delta)
				run_done = hit_pos.distance_to(end) < 1.0
			else:
				# Then after you, slowly, for the rest of the beam, however far you run
				hit_pos = hit_pos.move_toward(main.player.position, float(cfg["chase_speed"]) * delta)
			if absf(hit_pos.x - boss.position.x) > 4.0:
				boss.facing = signf(hit_pos.x - boss.position.x)
			_drop_flames()
			_hurt_player(delta)
		queue_redraw()
		if is_instance_valid(tell_line):
			tell_line.queue_redraw()

	func _drop_flames() -> void:
		if last_flame == Vector2.INF:
			last_flame = start
			_flame(start)
		while last_flame.distance_to(hit_pos) >= 14.0:
			last_flame = last_flame.move_toward(hit_pos, 14.0)
			_flame(last_flame)

	func _flame(at: Vector2) -> void:
		var f := BeamFlame.new()
		f.main = main
		f.position = at
		f.dps = float(cfg["flame_dps"]) * dmg_scale
		f.life = float(cfg["flame_life"])
		main.ground_fx.add_child(f)

	func _hurt_player(delta: float) -> void:
		hit_gap -= delta
		var p: Player = main.player
		if hit_gap <= 0.0 and p.position.distance_to(hit_pos) < float(cfg["hit_radius"]) + p.radius:
			hit_gap = 1.0  # at most one hit a second, run or chase
			# The first fast run out hits harder than the slow chase after it
			var dmg := float(cfg["chase_damage"] if run_done else cfg["hit_damage"])
			p.take_hit(dmg * dmg_scale, boss, "Night Horror's Eye Beams")

	func _draw() -> void:
		if not firing:
			# Its eyes flare while it gets ready (only if the sheet gives a wait)
			var k := clampf(t / maxf(float(cfg["tell"]), 0.01), 0.0, 1.0)
			for e in eyes():
				draw_circle(e, 3.0 + 4.0 * k, Color(0.9, 0.6, 1.0, 0.8))
			return
		# A beam from each eye, all meeting where it touches the ground
		var flick := 0.85 + 0.15 * sin(t * 40.0)
		for e in eyes():
			draw_line(e, hit_pos, Color(0.55, 0.15, 0.85, 0.4 * flick), 8.0, true)
			draw_line(e, hit_pos, Color(0.85, 0.55, 1.0, 0.9 * flick), 2.5, true)
			draw_circle(e, 5.0, Color(0.95, 0.7, 1.0, 0.95))
		draw_circle(hit_pos, 14.0 * flick, Color(0.65, 0.25, 1.0, 0.5))
		draw_circle(hit_pos, 7.0, Color(0.95, 0.8, 1.0, 0.95))


## A patch of purple flame left by the Eye Beams. Burns you while you stand
## in it. Overlapping patches only burn you once at a time.
class BeamFlame extends Node2D:
	static var burned_frame := -1
	var main: Node
	var dps := 20.0
	var life := 3.0
	var t := 0.0
	var sd := 0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m
		sd = randi() % 1000

	func _process(delta: float) -> void:
		t += delta
		if t >= life:
			queue_free()
			return
		var p: Player = main.player
		var frame := Engine.get_process_frames()
		if burned_frame != frame and p.blur_t <= 0.0 and p.position.distance_to(position) < 12.0 + p.radius:
			burned_frame = frame
			p.hurt(dps * delta * p.armour, "Night Horror's beam flames")
			p.hurt_flash = maxf(p.hurt_flash, 0.05)
		queue_redraw()

	func _draw() -> void:
		var a := clampf((life - t) / 0.6, 0.0, 1.0) * clampf(t / 0.1, 0.0, 1.0)
		draw_circle(Vector2.ZERO, 12.0, Color(0.45, 0.12, 0.7, 0.35 * a))
		for i in 3:
			var ph := t * 9.0 + sd + i * 2.1
			var x := (i - 1) * 6.0 + sin(ph) * 1.5
			var h := 10.0 + 5.0 * absf(sin(ph * 0.7))
			var tri := PackedVector2Array([Vector2(x - 4, 0), Vector2(x + 4, 0), Vector2(x + sin(ph) * 2.0, -h)])
			draw_colored_polygon(tri, Color(0.75, 0.35, 1.0, 0.75 * a))


## Eye Beams' warning: a bright line on the floor showing the path the beam
## runs along, from where it touches now to the far end. Gone once the beam
## reaches the end and starts chasing you.
class TellLine extends Node2D:
	var beam: EyeBeam

	func _draw() -> void:
		if not is_instance_valid(beam) or beam.run_done:
			return
		var from := beam.hit_pos if beam.firing else beam.start
		var pulse := 0.8 + 0.2 * sin(beam.t * 20.0)
		draw_line(from, beam.end, Color(0.45, 0.12, 0.7, 0.7 * pulse), 18.0, true)
		draw_line(from, beam.end, Color(0.8, 0.4, 1.0, 0.95 * pulse), 6.0, true)
		draw_line(from, beam.end, Color(1.0, 0.85, 1.0, 0.9 * pulse), 2.0, true)
		draw_circle(beam.end, 10.0, Color(0.9, 0.55, 1.0, 0.9 * pulse))


## One falling moon of Moonfall. A purple circle on the ground fills up while
## the moon drops out of the sky onto it; when it lands it hurts you if you're
## inside the circle. Drawn on the floor layer, glowing so it shows in the dark.
class Moon extends Node2D:
	var main: Node
	var boss: Enemy
	var radius := 40.0
	var tell := 2.0
	var damage := 50.0
	var t := 0.0
	var landed := false
	var sounded := false
	var body: MoonBody

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		body = MoonBody.new()
		body.moon = self
		var bm := CanvasItemMaterial.new()
		bm.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		body.material = bm
		main.fx_layer.add_child(body)

	func _exit_tree() -> void:
		if is_instance_valid(body):
			body.queue_free()

	## How far it has fallen, 0 (just appeared, high up) to 1 (landed)
	func fall() -> float:
		var k := clampf(t / tell, 0.0, 1.0)
		return k * k  # speeds up as it falls

	func _process(delta: float) -> void:
		t += delta
		if not sounded and t >= tell - float(GameData.SOUNDS["moonfall"]["lead"]):
			sounded = true
			main.sfx.play("moonfall")  # its tock comes as the moon lands
		if not landed and t >= tell:
			landed = true
			var p: Player = main.player
			if p.position.distance_to(position) < radius + p.radius * 0.5:
				p.take_hit(damage, boss if is_instance_valid(boss) else null, "Night Horror's Moonfall")
		if t >= tell + 0.45:
			queue_free()
			return
		queue_redraw()
		body.queue_redraw()

	func _draw() -> void:
		if not landed:
			var k := clampf(t / tell, 0.0, 1.0)
			var pulse := 0.85 + 0.15 * sin(t * 14.0)
			var a := clampf(t / 0.15, 0.0, 1.0)
			draw_circle(Vector2.ZERO, radius, Color(0.3, 0.06, 0.45, 0.35 * a))
			# The inside fills up as it gets close
			draw_circle(Vector2.ZERO, radius * k, Color(0.55, 0.2, 0.85, 0.35 * a))
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(0.85, 0.5, 1.0, 0.95 * a * pulse), 3.0, true)
			return
		# Landed: a flash and a ring spreading out
		var e := (t - tell) / 0.45
		draw_circle(Vector2.ZERO, radius * (1.0 - e * 0.5), Color(0.9, 0.7, 1.0, 0.6 * (1.0 - e)))
		draw_arc(Vector2.ZERO, radius * (1.0 + e * 0.6), 0.0, TAU, 40, Color(0.85, 0.5, 1.0, 1.0 - e), 4.0, true)


## The moon itself, dropping from above the screen onto its circle.
class MoonBody extends Node2D:
	const HEIGHT := 520.0
	var moon: Moon

	func _draw() -> void:
		if not is_instance_valid(moon) or moon.landed:
			return
		var f := moon.fall()
		var at := moon.position + Vector2(0, -HEIGHT * (1.0 - f))
		var r := moon.radius * (0.55 + 0.25 * f)
		var a := clampf(moon.t / 0.2, 0.0, 1.0)
		# A purple glow, the pale moon with a darker crescent bite, and a trail
		draw_line(at, at + Vector2(0, -60.0 - 80.0 * f), Color(0.6, 0.3, 0.9, 0.35 * a), r * 0.9, true)
		draw_circle(at, r * 1.5, Color(0.55, 0.2, 0.85, 0.3 * a))
		draw_circle(at, r, Color(0.88, 0.78, 1.0, a))
		draw_circle(at + Vector2(r * 0.35, -r * 0.2), r * 0.75, Color(0.62, 0.45, 0.85, a))
		draw_circle(at + Vector2(-r * 0.3, r * 0.25), r * 0.18, Color(0.75, 0.62, 0.92, a))


## One Charge: the wind-up (rearing back, two scrapes kicking up dust, and
## for the Night Horror a red lane on the ground showing its path), then the
## run itself. Moves the boss while it runs. Lives on the floor layer,
## glowing so the lane shows in the dark. Also used by the Marble Sentinel's
## Charge (`source` names who hit you; it shows no lane).
class ChargeFx extends Node2D:
	var main: Node
	var boss: Enemy
	var cfg: Dictionary
	var damage := 30.0
	var source := "Night Horror's Charge"
	var show_lane := true
	## If set (an area index), the charge stops short before it would carry
	## the charger out of that area (the Marble Sentinel stays in the Moonlit rocks)
	var stay_area := -1
	const STAY_MARGIN := 40.0  # px it keeps in from the area's edge
	var t := 0.0
	var dir := Vector2.RIGHT
	var origin := Vector2.ZERO
	var run := 0.0        # how far it has charged
	var running := false
	var hit_done := false
	var dust: Array = []  # [position, velocity, age]
	var scrapes := 0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		var to_p: Vector2 = main.player.position - boss.position
		dir = to_p.normalized() if to_p.length() > 1.0 else Vector2(boss.facing, 0)
		if absf(dir.x) > 0.05:
			boss.facing = signf(dir.x)
		origin = boss.position

	func _exit_tree() -> void:
		if is_instance_valid(boss):
			boss.no_contact = false
			boss.rotation = 0.0

	func _process(delta: float) -> void:
		if not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		t += delta
		var windup := float(cfg["windup"])
		if not running:
			# Rears back, and scrapes the ground twice with its back leg
			var k := clampf(t / windup, 0.0, 1.0)
			boss.rotation = -boss.facing * 0.14 * sin(k * PI * 0.5)
			var scrape_at := [windup * 0.25, windup * 0.65]
			if scrapes < 2 and t >= scrape_at[scrapes]:
				scrapes += 1
				_kick_dust()
			if t >= windup:
				running = true
				boss.rotation = boss.facing * 0.1  # leaning into it
				boss.no_contact = true
		else:
			var step := minf(float(cfg["speed"]) * delta, float(cfg["distance"]) - run)
			var want: Vector2 = boss.position + dir * step
			if stay_area >= 0 and MapLayout.area_at(want + dir * (boss.radius + STAY_MARGIN)) != stay_area:
				# Next step would take it too near the edge: stop here instead
				boss.no_contact = false
				boss.rotation = 0.0
				running = false
				queue_free()
				return
			# Stops dead at the first tree or rock it touches. (Sliding along
			# them at charge speed could squeeze it into a pocket between
			# lone rocks that it can't walk back out of.)
			var got: Vector2 = MapLayout.resolve(want, boss.radius) if MapLayout.is_open(want, boss.radius) else boss.position
			run += step
			boss.position = got
			if randf() < 0.6:
				dust.append([boss.position - dir * boss.radius * 0.5 + Vector2(randf_range(-10, 10), 0), -dir * 40.0 + Vector2(0, -20), 0.0])
			var p: Player = main.player
			if not hit_done and p.position.distance_to(boss.position) < boss.radius + p.radius + 4.0:
				hit_done = true
				if p.take_hit(damage, boss, source):
					p.stun_t = maxf(p.stun_t, float(cfg["stun"]))
					var stars := StunStars.new()
					stars.player = p
					stars.life = float(cfg["stun"])
					main.fx_layer.add_child(stars)
			# Done: ran its full distance, or ran into something
			if run >= float(cfg["distance"]) - 0.5 or got.distance_to(want) > step * 0.5:
				boss.no_contact = false
				boss.rotation = 0.0
				running = false
				queue_free()
				return
		for d in dust:
			d[2] += delta
			d[0] += d[1] * delta
		dust = dust.filter(func(d): return d[2] < 0.6)
		queue_redraw()

	func _kick_dust() -> void:
		# Thrown up behind it, away from where it's about to run
		var foot: Vector2 = boss.position + Vector2(-boss.facing * 14.0, -2.0)
		for i in 9:
			var v := (-dir * randf_range(60.0, 140.0)).rotated(randf_range(-0.6, 0.6)) + Vector2(0, -randf_range(20.0, 60.0))
			dust.append([foot, v, 0.0])
		boss.position -= dir * 4.0  # a little jolt back with each scrape

	func _draw() -> void:
		if not running and show_lane:
			# The lane it will run down: faint, and stronger as the charge comes
			var k := clampf(t / float(cfg["windup"]), 0.0, 1.0)
			var w: float = boss.radius * 2.0
			var a := origin
			var b := origin + dir * float(cfg["distance"])
			draw_line(a, b, Color(0.5, 0.12, 0.2, 0.25 + 0.3 * k), w, true)
			var side := dir.orthogonal() * w * 0.5
			draw_line(a + side, b + side, Color(0.9, 0.3, 0.4, 0.4 + 0.4 * k), 2.0, true)
			draw_line(a - side, b - side, Color(0.9, 0.3, 0.4, 0.4 + 0.4 * k), 2.0, true)
			# Arrow heads along it, pointing the way it will go
			for i in 3:
				var at := a + dir * float(cfg["distance"]) * (0.35 + i * 0.25)
				var back := at - dir * 18.0
				draw_polyline(PackedVector2Array([back + side * 0.5, at, back - side * 0.5]), Color(0.95, 0.4, 0.5, 0.3 + 0.5 * k), 3.0, true)
		for d in dust:
			var f: float = d[2] / 0.6
			draw_circle(d[0] - position, 4.0 + 6.0 * f, Color(0.45, 0.38, 0.32, 0.45 * (1.0 - f)))


## Little stars circling your head while you're stunned.
class StunStars extends Node2D:
	var player: Player
	var life := 1.0
	var t := 0.0

	func _ready() -> void:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m

	func _process(delta: float) -> void:
		t += delta
		if t >= life or not is_instance_valid(player):
			queue_free()
			return
		position = player.position + Vector2(0, -48)
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var ang := t * 7.0 + TAU * i / 3.0
			var at := Vector2(cos(ang) * 14.0, sin(ang) * 5.0)
			var pts := PackedVector2Array()
			for k in 10:
				var r := 5.0 if k % 2 == 0 else 2.2
				pts.append(at + Vector2.from_angle(-PI / 2 + TAU * k / 10.0) * r)
			draw_colored_polygon(pts, Color(1.0, 0.92, 0.4))
