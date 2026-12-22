extends Control
## The title menu: pick a class and start a run. Only the Rogue is playable
## for now; the other classes are shown but locked.

const PAPER := Color(0.84, 0.77, 0.62)
const INK := Color(0.1, 0.08, 0.07)

var selected := ""
var class_buttons := {}
var info: Label
var start_button: Button


func _ready() -> void:
	Settings.load_settings()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.045, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	center.add_child(v)

	var title := _label(54, "Cloak and Dagger")
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	v.add_child(title)
	v.add_child(_label(18, "The dark is coming. Keep your torch lit."))
	v.add_child(_label(24, "Choose your class"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	for id in GameData.CLASSES:
		var b := _class_button(id)
		class_buttons[id] = b
		row.add_child(b)

	info = _label(16, "")
	info.custom_minimum_size = Vector2(760, 0)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)

	# The Camp: craft permanent upgrades from the components you've gathered
	var camp_button := Button.new()
	camp_button.text = "Camp  (crafting)"
	camp_button.custom_minimum_size = Vector2(260, 44)
	camp_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	camp_button.add_theme_font_size_override("font_size", 20)
	camp_button.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/camp.tscn"))
	v.add_child(camp_button)

	start_button = Button.new()
	start_button.text = "Start run"
	start_button.custom_minimum_size = Vector2(260, 54)
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_button.add_theme_font_size_override("font_size", 24)
	start_button.pressed.connect(_start)
	v.add_child(start_button)

	# Testing: skip the first minutes and go straight to the boss
	var debug_button := Button.new()
	debug_button.text = "Debug: start at the boss (level %d, %d items)" % [GameData.DEBUG_BOSS_LEVEL, GameData.DEBUG_BOSS_ITEMS]
	debug_button.tooltip_text = "Starts at %s, just before the first Night Horror. You pick your level-ups and items first." % _clock(_first_boss_at() - GameData.DEBUG_BOSS_LEAD)
	debug_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	debug_button.add_theme_font_size_override("font_size", 14)
	debug_button.modulate = Color(0.8, 0.8, 0.8)
	debug_button.pressed.connect(func() -> void:
		GameData.debug_boss_start = true
		_start())
	v.add_child(debug_button)

	var help := _label(14, Hud.RANGE_HELP)
	help.add_theme_color_override("font_color", Color(0.7, 0.66, 0.58))
	v.add_child(help)

	_build_settings()
	_build_version()

	_select(GameData.selected_class if GameData.CLASSES[GameData.selected_class]["playable"] else "rogue")
	start_button.grab_focus.call_deferred()


# ------------------------------------------------------- version, update --
static var update_checked := false  # once per time the game is opened


## The version in the bottom left corner, and the update check.
func _build_version() -> void:
	var l := _label(14, "v" + GameData.version())
	l.add_theme_color_override("font_color", Color(0.6, 0.57, 0.5))
	l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	l.position = Vector2(12, -30)
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(l)
	# Only exported builds ask (not the editor), once per time the game is opened
	if update_checked or GameData.ITCH_TARGET == "" or not OS.has_feature("template"):
		return
	update_checked = true
	var channel := "windows" if OS.get_name() == "Windows" else "linux"
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return  # offline, or itch didn't answer: just play
		var data = JSON.parse_string(body.get_string_from_utf8())
		if data is Dictionary and data.has("latest") and _newer(str(data["latest"]), GameData.version()):
			_show_update(str(data["latest"])))
	req.request("https://itch.io/api/1/x/wharf/latest?target=%s&channel_name=%s" % [GameData.ITCH_TARGET.uri_encode(), channel])


## True if version a is later than b ("1.4.10" > "1.4.9").
static func _newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := pa[i].to_int() if i < pa.size() else 0
		var y := pb[i].to_int() if i < pb.size() else 0
		if x != y:
			return x > y
	return false


func _show_update(latest: String) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.11, 0.97)
	sb.border_color = Color(1.0, 0.75, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(_label(26, "Update available"))
	var msg := _label(17, "Version %s is out (you have %s).\nQuit, and the itch app will update the game.\nThen start it again from the itch app." % [latest, GameData.version()])
	box.add_child(msg)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var quit := Button.new()
	quit.text = "Quit to update"
	quit.custom_minimum_size = Vector2(200, 46)
	quit.add_theme_font_size_override("font_size", 20)
	quit.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(quit)
	var later := Button.new()
	later.text = "Later"
	later.custom_minimum_size = Vector2(140, 46)
	later.add_theme_font_size_override("font_size", 20)
	later.pressed.connect(func() -> void: dim.queue_free())
	row.add_child(later)
	quit.grab_focus.call_deferred()


# ------------------------------------------------------------- settings --
var settings_panel: PanelContainer
var vol_label: Label
var reset_button: Button
var reset_armed := false


## The cog in the top right corner, and the settings panel it opens.
func _build_settings() -> void:
	var cog := Button.new()
	cog.tooltip_text = "Settings"
	cog.custom_minimum_size = Vector2(52, 52)
	cog.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cog.position = Vector2(-68, 16)
	cog.flat = true
	cog.focus_mode = Control.FOCUS_NONE
	var art := CogIcon.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cog.add_child(art)
	cog.mouse_entered.connect(func() -> void: art.hover = true; art.queue_redraw())
	cog.mouse_exited.connect(func() -> void: art.hover = false; art.queue_redraw())
	cog.pressed.connect(_toggle_settings)
	add_child(cog)
	# anchored top right: keep it 16 px in from the corner
	cog.offset_left = -68
	cog.offset_right = -16
	cog.offset_top = 16
	cog.offset_bottom = 68

	settings_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.11, 0.97)
	sb.border_color = Color(1.0, 0.75, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(20)
	settings_panel.add_theme_stylebox_override("panel", sb)
	settings_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	settings_panel.offset_left = -396
	settings_panel.offset_right = -16
	settings_panel.offset_top = 76
	settings_panel.visible = false
	add_child(settings_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	settings_panel.add_child(box)
	box.add_child(_label(24, "Settings"))

	vol_label = _label(18, "")
	vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(vol_label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = round(Settings.volume * 100.0)
	slider.custom_minimum_size = Vector2(320, 28)
	slider.value_changed.connect(_on_volume)
	box.add_child(slider)
	_on_volume(slider.value, false)

	var sep := HSeparator.new()
	box.add_child(sep)
	var note := _label(14, "For testing: throw away every crafted upgrade and every component you've collected.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(320, 0)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	note.add_theme_color_override("font_color", Color(0.75, 0.7, 0.62))
	box.add_child(note)
	reset_button = Button.new()
	reset_button.custom_minimum_size = Vector2(320, 44)
	reset_button.add_theme_font_size_override("font_size", 18)
	reset_button.pressed.connect(_on_reset)
	box.add_child(reset_button)
	_disarm_reset(true)

	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(320, 40)
	close.add_theme_font_size_override("font_size", 18)
	close.pressed.connect(_toggle_settings)
	box.add_child(close)


func _toggle_settings() -> void:
	settings_panel.visible = not settings_panel.visible
	_disarm_reset(true)


func _on_volume(value: float, save := true) -> void:
	Settings.volume = value / 100.0
	Settings.apply()
	vol_label.text = "Volume: %d%%" % int(value)
	if save:
		Settings.save()


## First press arms it, second press within a few seconds does it.
func _on_reset() -> void:
	if not reset_armed:
		reset_armed = true
		reset_button.text = "Sure? Press again to reset"
		reset_button.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
		get_tree().create_timer(4.0).timeout.connect(_disarm_reset)
		return
	Stash.reset_all()
	reset_armed = false
	reset_button.text = "Crafting reset"
	reset_button.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))


## Back to the plain button. The timer calls this too, but leaves the
## "Crafting reset" message showing; reopening the panel clears it.
func _disarm_reset(force := false) -> void:
	if reset_button == null or (not force and not reset_armed):
		return
	reset_armed = false
	reset_button.text = "Reset all crafting"
	reset_button.remove_theme_color_override("font_color")


func _class_button(id: String) -> Button:
	var def: Dictionary = GameData.CLASSES[id]
	var b := Button.new()
	b.custom_minimum_size = Vector2(220, 120)
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = not def["playable"]
	b.add_theme_font_size_override("font_size", 22)
	b.text = def["name"] + ("" if def["playable"] else "\n(coming soon)")
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = PAPER if def["playable"] else Color(0.3, 0.28, 0.25)
		if state == "hover" or state == "focus":
			sb.bg_color = sb.bg_color.lightened(0.1)
		sb.border_color = def["color"]
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.58, 0.55))
	b.pressed.connect(_select.bind(id))
	return b


func _select(id: String) -> void:
	selected = id
	var def: Dictionary = GameData.CLASSES[id]
	var names := []
	for s in def["spells"]:
		names.append(GameData.SKILLS[s]["name"])
	info.text = "%s: %s\n\nSpells: %s\nYou start with %s." % [def["name"], def["desc"], ", ".join(names), GameData.SKILLS[def["start"]]["name"]]
	for k in class_buttons:
		var sb: StyleBoxFlat = class_buttons[k].get_theme_stylebox("normal")
		sb.set_border_width_all(7 if k == id else 3)


func _start() -> void:
	GameData.selected_class = selected
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _first_boss_at() -> float:
	for ev in GameData.SPAWN_EVENTS:
		if ev["mobs"].has("horror"):
			return float(ev["at"])
	return 0.0


func _clock(sec: float) -> String:
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]


func _label(sz: int, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	return l


## A drawn gear for the settings button.
class CogIcon extends Control:
	var hover := false

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1.0, 0.8, 0.55) if hover else Color(0.85, 0.8, 0.72)
		var teeth := 8
		var pts := PackedVector2Array()
		for i in teeth * 4:
			var a := TAU * i / (teeth * 4.0) - PI / (teeth * 4.0)
			var r := 20.0 if (i % 4 == 1 or i % 4 == 2) else 15.0
			pts.append(c + Vector2.from_angle(a) * r)
		draw_colored_polygon(pts, col)
		pts.append(pts[0])
		draw_polyline(pts, Color(0.1, 0.08, 0.07), 2.0, true)
		draw_circle(c, 6.5, Color(0.05, 0.045, 0.06))
		draw_arc(c, 6.5, 0.0, TAU, 24, Color(0.1, 0.08, 0.07), 2.0, true)
