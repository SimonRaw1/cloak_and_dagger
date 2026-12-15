class_name Grenade
extends Node2D
## Dagger Grenade: a small iron ball bristling with blades, lobbed at a
## monster. It follows its target and bursts on reaching it (or where the
## target was, if it died on the way) into tiny daggers that fly out all
## round (SkillRunner.grenade_burst).

const SPEED := 520.0
const ARC := 40.0  # px it rises at the top of the lob

var main: Node
var runner: SkillRunner
var target: Enemy
var aim := Vector2.ZERO
var damage := 6.0
var count := 20
var pierce := 0
var radius := 150.0
var start := Vector2.ZERO
var spin := 0.0
var burst_t := -1.0  # time since it burst (for the flash), -1 while flying


func _ready() -> void:
	start = position
	z_index = 5


func _process(delta: float) -> void:
	if burst_t >= 0.0:
		burst_t += delta
		queue_redraw()
		if burst_t > 0.25:
			queue_free()
		return
	if target != null and is_instance_valid(target) and not target.dead:
		aim = target.position
	spin += delta * 14.0
	var to := aim - position
	var step := SPEED * delta
	if to.length() <= step + 6.0:
		position = aim
		burst_t = 0.0
		runner.grenade_burst(position, self)
	else:
		position += to.normalized() * step
	queue_redraw()


func _draw() -> void:
	if burst_t >= 0.0:
		var k := burst_t / 0.25
		draw_circle(Vector2(0, -12), 10.0 + 40.0 * k, Color(1.0, 0.85, 0.5, 0.45 * (1.0 - k)))
		draw_arc(Vector2(0, -12), 12.0 + 60.0 * k, 0.0, TAU, 24, Color(1, 0.95, 0.8, 0.8 * (1.0 - k)), 2.0)
		return
	# How far along the lob it is, for the height of the arc
	var total := maxf(start.distance_to(aim), 1.0)
	var f := clampf(start.distance_to(position) / total, 0.0, 1.0)
	var h := 12.0 + ARC * 4.0 * f * (1.0 - f)
	draw_colored_polygon(Scribble.ellipse(Vector2.ZERO, 7, 3, 10, 0, 0.0), Color(0, 0, 0, 0.3))
	var c := Vector2(0, -h)
	for i in 6:
		var a := spin + TAU * i / 6.0
		var tip := c + Vector2.from_angle(a) * 11.0
		draw_line(c + Vector2.from_angle(a) * 5.0, tip, Color(0.85, 0.87, 0.92), 2.0)
	draw_circle(c, 6.5, Scribble.INK)
	draw_circle(c, 5.2, Color(0.35, 0.33, 0.32))
	draw_circle(c + Vector2(-1.8, -1.8), 1.6, Color(0.7, 0.68, 0.65))
