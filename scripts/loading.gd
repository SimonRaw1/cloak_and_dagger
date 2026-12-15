extends Control
## The loading screen between the menu and a run. The world is generated and
## filled with fires and chests on a background thread (MapLayout.generate and
## WorldChunks.populate only build data, no nodes), while the game scene loads
## on another; meanwhile a bar fills and silly messages tick by. When it's all
## ready the run starts with the world it built (Main.pre_chunks).

const MAIN := "res://scenes/main.tscn"
const MESSAGES := [
	"Generating the world...", "Gathering bugs...", "Sharpening daggers...",
	"Planting trees...", "Lighting campfires...", "Hiding chests...",
	"Waking the wolves...", "Scattering twigs...", "Polishing moonsilver...",
	"Teaching Brutes to walk...", "Feeding the Night Horror...", "Dimming the moon...",
	"Counting stones...", "Soaking torches in oil...", "Knocking down ruins...",
	"Tangling the grass...", "Hiding the Moonlit rocks...", "Putting out the stars...",
	"Rattling old bones...", "Teaching shadows to creep...", "Drying the kindling...",
]
const MSG_TIME := 0.9

var thread := Thread.new()
var chunks: WorldChunks
var built := false
var shown := 0.0
var msg_t := MSG_TIME
var last_msg := -1
var starting := false
var bar: LoadBar
var msg: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.045, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	center.add_child(v)
	var title := _label(44, "Cloak and Dagger")
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	v.add_child(title)
	bar = LoadBar.new()
	bar.custom_minimum_size = Vector2(560, 72)
	v.add_child(bar)
	msg = _label(20, MESSAGES[0])
	v.add_child(msg)
	last_msg = 0

	MapLayout.progress = 0.0
	WorldChunks.populate_progress = 0.0
	ResourceLoader.load_threaded_request(MAIN)
	thread.start(_build.bind(randi()))


## On the background thread: the map, then its fires, chests and sites.
func _build(seed_value: int) -> WorldChunks:
	MapLayout.generate(seed_value)
	var c := WorldChunks.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 1
	c.populate(rng)
	return c


func _process(delta: float) -> void:
	if starting:
		return
	msg_t -= delta
	if msg_t <= 0.0:
		msg_t = MSG_TIME
		var k := randi() % MESSAGES.size()
		if k == last_msg:
			k = (k + 1) % MESSAGES.size()
		last_msg = k
		msg.text = MESSAGES[k]
	if not built and not thread.is_alive():
		chunks = thread.wait_to_finish()
		built = true
	# Map 0-70%, fires and chests 70-92%, the rest once both are done
	var target := 0.7 * MapLayout.progress + 0.22 * WorldChunks.populate_progress
	var scene_ready := ResourceLoader.load_threaded_get_status(MAIN) == ResourceLoader.THREAD_LOAD_LOADED
	if built and scene_ready:
		target = 1.0
	shown = move_toward(shown, target, delta * 1.6)
	bar.value = shown
	bar.queue_redraw()
	if shown >= 1.0:
		_start()


func _start() -> void:
	starting = true
	msg.text = "Lighting your torch..."
	# Let the full bar show before the run's last bit of setup
	await get_tree().process_frame
	await get_tree().process_frame
	var scene: PackedScene = ResourceLoader.load_threaded_get(MAIN)
	var main := scene.instantiate()
	main.pre_chunks = chunks
	var tree := get_tree()
	tree.root.add_child(main)
	tree.current_scene = main
	queue_free()


func _exit_tree() -> void:
	if thread.is_started() and not built:
		thread.wait_to_finish()


func _label(sz: int, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	return l


## The bar: a dark trough filling with torch-orange, a flickering flame
## riding its leading edge, and the percent underneath.
class LoadBar extends Control:
	var value := 0.0
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var y := 36.0
		var h := 18.0
		draw_rect(Rect2(0, y, w, h), Color(0.0, 0.0, 0.0, 0.6))
		var fw := w * clampf(value, 0.0, 1.0)
		if fw > 0.0:
			draw_rect(Rect2(0, y, fw, h), Color(0.85, 0.42, 0.12))
			draw_rect(Rect2(0, y, fw, h * 0.4), Color(1.0, 0.68, 0.3, 0.7))
		draw_rect(Rect2(0, y, w, h), Color(0.84, 0.77, 0.62, 0.8), false, 2.0)
		# Flame on the leading edge
		var fl := 1.0 + sin(t * 18.0) * 0.12 + sin(t * 31.0) * 0.06
		var c := Vector2(fw, y - 4.0)
		var outer := PackedVector2Array([c + Vector2(-10, 0), c + Vector2(-8, -14 * fl), c + Vector2(0, -32 * fl), c + Vector2(8, -14 * fl), c + Vector2(10, 0), c + Vector2(0, 6)])
		draw_colored_polygon(outer, Color(1.0, 0.55, 0.15))
		var inner := PackedVector2Array([c + Vector2(-5, 0), c + Vector2(0, -18 * fl), c + Vector2(5, 0), c + Vector2(0, 3.5)])
		draw_colored_polygon(inner, Color(1.0, 0.95, 0.6))
		var f := ThemeDB.fallback_font
		var txt := "%d%%" % roundi(value * 100.0)
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(f, Vector2((w - tw) * 0.5, y + h + 16.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.84, 0.77, 0.62))
