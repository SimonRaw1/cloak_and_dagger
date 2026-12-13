class_name SkillRunner
extends Node2D
## Fires the player's skills automatically. Each skill's numbers per level
## live here; the names and descriptions are in GameData.SKILLS.

var player: Player
var main: Node
var timers := {"dagger": 0.5, "nova": 2.0, "bomb": 2.5}
var orbit_angle := 0.0
var orbit_hits := {}  # enemy instance id -> time it was last cut
var time := 0.0


func lvl(id: String) -> int:
	return int(player.skills.get(id, 0))


func _process(delta: float) -> void:
	time += delta
	_daggers(delta)
	_orbit(delta)
	_nova(delta)
	_bomb(delta)
	queue_redraw()


func _daggers(delta: float) -> void:
	var L := lvl("dagger")
	if L == 0:
		return
	timers["dagger"] -= delta
	if timers["dagger"] > 0.0:
		return
	var target: Enemy = main.nearest_enemy(player.position, 520.0)
	if target == null:
		timers["dagger"] = 0.1
		return
	timers["dagger"] = 0.9 - 0.08 * (L - 1)
	var count := 1 + (1 if L >= 3 else 0) + (1 if L >= 5 else 0)
	var base_dir := (target.position - player.position).normalized()
	for i in count:
		var d := Dagger.new()
		d.main = main
		d.dir = base_dir.rotated((float(i) - float(count - 1) / 2.0) * 0.2)
		d.damage = 10.0 + 4.0 * (L - 1) + (4.0 if L >= 5 else 0.0)
		d.pierce = 1 if L >= 4 else 0
		d.position = player.position
		main.fx_layer.add_child(d)


func orbit_count() -> int:
	return 1 + lvl("orbit")


func orbit_radius() -> float:
	return 70.0 + (20.0 if lvl("orbit") >= 3 else 0.0)


func _orbit(delta: float) -> void:
	var L := lvl("orbit")
	if L == 0:
		return
	orbit_angle += delta * (2.6 if L < 4 else 3.6)
	var n := orbit_count()
	var dmg := 8.0 + 3.0 * (L - 1)
	for i in n:
		var a := orbit_angle + TAU * i / n
		var p := player.position + Vector2(cos(a), sin(a)) * orbit_radius()
		for e in main.query_enemies(p, 14.0):
			var id: int = e.get_instance_id()
			if time - float(orbit_hits.get(id, -10.0)) > 0.45:
				orbit_hits[id] = time
				e.take_damage(dmg, Vector2(cos(a), sin(a)) * 80.0)
	if orbit_hits.size() > 600:
		orbit_hits.clear()


func _nova(delta: float) -> void:
	var L := lvl("nova")
	if L == 0:
		return
	timers["nova"] -= delta
	if timers["nova"] > 0.0:
		return
	timers["nova"] = 4.0 - 0.4 * (L - 1)
	var r := 110.0 + 18.0 * (L - 1)
	var dmg := 14.0 + 7.0 * (L - 1)
	for e in main.query_enemies(player.position, r):
		e.take_damage(dmg, (e.position - player.position).normalized() * 160.0)
	var fx := NovaFx.new()
	fx.max_r = r
	fx.position = player.position
	main.ground_fx.add_child(fx)


func _bomb(delta: float) -> void:
	var L := lvl("bomb")
	if L == 0:
		return
	timers["bomb"] -= delta
	if timers["bomb"] > 0.0:
		return
	var target: Enemy = main.random_enemy_near(player.position, 420.0)
	if target == null:
		timers["bomb"] = 0.3
		return
	timers["bomb"] = 4.5 - 0.4 * (L - 1)
	var b := Firebomb.new()
	b.main = main
	b.start = player.position + Vector2(0, -30)
	b.target = target.position
	b.damage = 18.0 + 8.0 * (L - 1)
	b.patch_time = 3.0 + (L - 1)
	b.patch_dps = 10.0 + 3.0 * (L - 1)
	main.fx_layer.add_child(b)


func _draw() -> void:
	var L := lvl("orbit")
	if L == 0:
		return
	var n := orbit_count()
	for i in n:
		var a := orbit_angle + TAU * i / n
		var p := Vector2(cos(a), sin(a)) * orbit_radius() + Vector2(0, -16)
		draw_set_transform(p, a + PI * 0.5, Vector2.ONE)
		var blade := PackedVector2Array([Vector2(0, -12), Vector2(5, -2), Vector2(2, 10), Vector2(-2, 10), Vector2(-5, -2)])
		Scribble.shape(self, blade, Color(0.32, 0.22, 0.45), main.boil_seed + i, 1.8, 0.6)
		draw_line(Vector2(0, -10), Vector2(0, 8), Color(0.8, 0.7, 1.0, 0.8), 1.2)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
