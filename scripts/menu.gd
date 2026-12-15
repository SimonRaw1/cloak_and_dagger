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

	start_button = Button.new()
	start_button.text = "Start run"
	start_button.custom_minimum_size = Vector2(260, 54)
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_button.add_theme_font_size_override("font_size", 24)
	start_button.pressed.connect(_start)
	v.add_child(start_button)

	# The Camp: craft permanent upgrades from the components you've gathered
	var camp_button := Button.new()
	camp_button.text = "Camp  (crafting)"
	camp_button.custom_minimum_size = Vector2(260, 44)
	camp_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	camp_button.add_theme_font_size_override("font_size", 20)
	camp_button.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/camp.tscn"))
	v.add_child(camp_button)

	var help := _label(14, Hud.RANGE_HELP)
	help.add_theme_color_override("font_color", Color(0.7, 0.66, 0.58))
	v.add_child(help)

	_select(GameData.selected_class if GameData.CLASSES[GameData.selected_class]["playable"] else "rogue")
	start_button.grab_focus.call_deferred()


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


func _label(sz: int, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	return l
