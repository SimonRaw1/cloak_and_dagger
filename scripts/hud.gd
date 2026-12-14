class_name Hud
extends CanvasLayer
## On-screen interface: bars, slots, warnings, the level-up cards,
## pause and game-over screens. Built in code so it is easy to restyle.

const PAPER := Color(0.84, 0.77, 0.62)
const PAPER_HOVER := Color(0.93, 0.87, 0.72)
const INK := Color(0.1, 0.08, 0.07)

## Shown on the pause screen and the menu.
const RANGE_HELP := "RANGE:  Direct attacks (Thrown Daggers, Backstab, Poison Darts) only hit monsters inside your torch light.\nA bigger light reaches further. With your torch out, they can't attack at all.\nArea spells (Shadow Blades, Fan of Knives, Smoke Bomb) reach past your light."

var main: Node
var hp_bar: ProgressBar
var torch_bar: ProgressBar
var xp_bar: ProgressBar
var hp_label: Label
var torch_label: Label
var level_label: Label
var time_label: Label
var kits_label: Label
var status_label: Label
var toast_label: Label
var toast_t := 0.0
var skills_row: HBoxContainer
var items_row: HBoxContainer
var dark_overlay: ColorRect
var levelup_panel: Control
var cards_row: HBoxContainer
var reroll_button: Button
var choice_title: Label
var minimap: Minimap
var choices: Array = []
var pause_panel: Control
var over_panel: Control
var over_label: Label
var pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	dark_overlay = ColorRect.new()
	dark_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dark_overlay.color = Color(0.5, 0.0, 0.05, 0.0)
	root.add_child(dark_overlay)

	# XP bar across the top
	xp_bar = _bar(Color(0.45, 0.7, 0.95))
	xp_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	xp_bar.offset_bottom = 10
	root.add_child(xp_bar)
	level_label = _label(22)
	level_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	level_label.position = Vector2(-140, 16)
	level_label.size = Vector2(124, 30)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(level_label)

	time_label = _label(28)
	time_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	time_label.position = Vector2(-60, 14)
	time_label.size = Vector2(120, 36)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(time_label)

	toast_label = _label(20)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.position = Vector2(-300, 54)
	toast_label.size = Vector2(600, 30)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
	root.add_child(toast_label)

	status_label = _label(24)
	status_label.set_anchors_preset(Control.PRESET_CENTER)
	status_label.position = Vector2(-300, 90)
	status_label.size = Vector2(600, 34)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(status_label)

	# Health, torch and fire kits, top-left
	var stats := VBoxContainer.new()
	stats.position = Vector2(16, 20)
	stats.add_theme_constant_override("separation", 2)
	root.add_child(stats)
	hp_label = _label(15)
	stats.add_child(hp_label)
	hp_bar = _bar(Color(0.75, 0.15, 0.15))
	hp_bar.custom_minimum_size = Vector2(260, 16)
	stats.add_child(hp_bar)
	torch_label = _label(15)
	stats.add_child(torch_label)
	torch_bar = _bar(Color(1.0, 0.6, 0.15))
	torch_bar.custom_minimum_size = Vector2(260, 16)
	stats.add_child(torch_bar)
	kits_label = _label(15)
	stats.add_child(kits_label)

	# Skill and item slots, bottom-left
	var slots := VBoxContainer.new()
	slots.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	slots.position = Vector2(16, -128)
	root.add_child(slots)
	slots.add_child(_label(13, "SPELLS"))
	skills_row = HBoxContainer.new()
	slots.add_child(skills_row)
	slots.add_child(_label(13, "ITEMS"))
	items_row = HBoxContainer.new()
	slots.add_child(items_row)

	minimap = Minimap.new()
	minimap.main = main
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.position = Vector2(-Minimap.SIZE - 16, -Minimap.SIZE - 16)
	minimap.size = Vector2(Minimap.SIZE, Minimap.SIZE)
	root.add_child(minimap)

	_build_levelup(root)
	_build_pause(root)
	_build_game_over(root)
	refresh_slots()


func _process(delta: float) -> void:
	var p: Player = main.player
	if p == null:
		return
	pulse += delta
	hp_bar.max_value = p.max_hp
	hp_bar.value = p.hp
	hp_label.text = "Health  %d / %d" % [ceili(p.hp), int(p.max_hp)]
	torch_bar.value = p.torch_ratio() * 100.0
	torch_label.text = "Torch  %d%%" % roundi(p.torch_ratio() * 100.0)
	kits_label.text = "Fire kits: %d   [E] place a fire" % p.fire_kits
	xp_bar.max_value = p.xp_to_next
	xp_bar.value = p.xp
	level_label.text = "Level %d" % p.level
	var secs := int(main.elapsed)
	time_label.text = "%d:%02d" % [secs / 60, secs % 60]

	var warn := ""
	var warn_col := Color(1.0, 0.85, 0.6)
	if p.in_darkness:
		warn = "The darkness is eating you!  Find light!"
		warn_col = Color(1.0, 0.35, 0.3)
	elif p.torch_ratio() < 0.25:
		warn = "Your torch is fading..."
	status_label.text = warn
	status_label.add_theme_color_override("font_color", warn_col)
	var target_a := 0.18 + sin(pulse * 6.0) * 0.08 if p.in_darkness else 0.0
	dark_overlay.color.a = lerpf(dark_overlay.color.a, target_a, delta * 6.0)

	toast_t -= delta
	toast_label.modulate.a = clampf(toast_t, 0.0, 1.0)

	if levelup_panel.visible:
		for i in choices.size():
			if Input.is_action_just_pressed("choice_%d" % (i + 1)):
				_pick(i)
				break
		if levelup_panel.visible and Input.is_action_just_pressed("reroll"):
			_reroll()
	elif over_panel.visible:
		if Input.is_action_just_pressed("restart"):
			_restart()
	elif Input.is_action_just_pressed("pause"):
		pause_panel.visible = not pause_panel.visible
		get_tree().paused = pause_panel.visible


func toast(text: String) -> void:
	toast_label.text = text
	toast_t = 2.5


func refresh_slots() -> void:
	var p: Player = main.player
	if p == null or skills_row == null:
		return
	for c in skills_row.get_children():
		c.queue_free()
	for c in items_row.get_children():
		c.queue_free()
	var ids := p.skills.keys()
	for i in GameData.MAX_SKILL_SLOTS:
		if i < ids.size():
			skills_row.add_child(_slot(GameData.SKILLS[ids[i]], p.skills[ids[i]]["cards"]))
		else:
			skills_row.add_child(_slot({}, 0))
	# The 5th slot: the Ultimate, edged in gold
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(8, 0)
	skills_row.add_child(gap)
	if p.ultimate != "":
		skills_row.add_child(_slot(GameData.ULTIMATES[p.ultimate], p.ult_state["cards"], true))
	else:
		skills_row.add_child(_slot({"abbr": "ULT", "color": Color(0.5, 0.42, 0.2)}, 0, true))
	ids = p.items.keys()
	for i in GameData.MAX_ITEM_SLOTS:
		if i < ids.size():
			items_row.add_child(_slot(GameData.ITEMS[ids[i]], p.items[ids[i]]["cards"]))
		else:
			items_row.add_child(_slot({}, 0))


## A spell or item slot: its short name and how many upgrade cards it has.
func _slot(def: Dictionary, cards: int, ult := false) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(48, 40)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.border_color = Color(0.95, 0.7, 0.1) if ult else def.get("color", Color(0.3, 0.3, 0.3))
	sb.set_border_width_all(3 if ult else 2)
	sb.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", sb)
	var l := _label(12, "" if def.is_empty() else "%s\n%s" % [def["abbr"], ("+%d" % cards) if cards > 0 else ""])
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", def.get("color", Color.WHITE))
	panel.add_child(l)
	return panel


# ------------------------------------------------------------- level up --

func _build_levelup(root: Control) -> void:
	levelup_panel = ColorRect.new()
	levelup_panel.color = Color(0, 0, 0, 0.6)
	levelup_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	levelup_panel.visible = false
	root.add_child(levelup_panel)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	levelup_panel.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	center.add_child(v)
	choice_title = _label(34, "LEVEL UP - choose one")
	choice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(choice_title)
	cards_row = HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 16)
	v.add_child(cards_row)
	reroll_button = Button.new()
	reroll_button.custom_minimum_size = Vector2(260, 46)
	reroll_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reroll_button.add_theme_font_size_override("font_size", 18)
	reroll_button.pressed.connect(_reroll)
	v.add_child(reroll_button)
	var hint := _label(15, "Click a card or press its number.  R to reroll.")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)


func show_level_up(opts: Array, title: String) -> void:
	choices = opts
	choice_title.text = title
	for c in cards_row.get_children():
		cards_row.remove_child(c)
		c.queue_free()
	var first: Button = null
	for i in opts.size():
		if opts[i]["type"] == "restoke" and i > 0:
			var gap := Control.new()  # set Restoke apart from the spells
			gap.custom_minimum_size = Vector2(28, 0)
			cards_row.add_child(gap)
		var card := _card(opts[i], i)
		cards_row.add_child(card)
		if first == null:
			first = card
	var left: int = main.player.rerolls
	reroll_button.text = "Reroll  (%d left)" % left
	reroll_button.disabled = left <= 0
	levelup_panel.visible = true
	if first:
		_focus_card.call_deferred(first)


func _focus_card(card: Button) -> void:
	# The card may already have been replaced by a reroll
	if is_instance_valid(card) and card.is_inside_tree():
		card.grab_focus()


func _reroll() -> void:
	if levelup_panel.visible:
		main.reroll()


func _card(c: Dictionary, index: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(220, 230)
	b.focus_mode = Control.FOCUS_ALL
	var restoke: bool = c["type"] == "restoke"
	var bg := Color(0.98, 0.72, 0.42) if restoke else PAPER
	var edge: Color = c.get("color", INK)  # upgrade cards are edged in their rarity's colour
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg.lightened(0.12) if state == "hover" or state == "focus" else bg
		sb.border_color = edge if state != "focus" else Color(0.9, 0.5, 0.1)
		sb.set_border_width_all((5 if c.has("color") else 3) if state != "focus" else 6)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(state, sb)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 10
	v.offset_bottom = -10
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 8)
	b.add_child(v)
	var key := _card_label(13, "[%d]  %s" % [index + 1, c["tag"]])
	key.add_theme_color_override("font_color", c["color"].darkened(0.2) if c.has("color") else Color(0.45, 0.2, 0.1))
	v.add_child(key)
	v.add_child(_card_label(20, c["title"]))
	v.add_child(_card_label(15, c["text"]))
	b.pressed.connect(_pick.bind(index))
	return b


func _card_label(sz: int, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _pick(index: int) -> void:
	if not levelup_panel.visible or index >= choices.size():
		return
	levelup_panel.visible = false
	main.choose(choices[index])


# --------------------------------------------------------- pause / over --

func _build_pause(root: Control) -> void:
	pause_panel = ColorRect.new()
	(pause_panel as ColorRect).color = Color(0, 0, 0, 0.55)
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	root.add_child(pause_panel)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	center.add_child(v)
	var l := _label(20, "PAUSED\n\nWASD / arrows: move     E / Space: place a fire     Esc: resume\n\n"
		+ "Go near a stone campfire to restoke your torch to full.\nFires keep the darkness away, but not the monsters.\n\n"
		+ RANGE_HELP)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var b := Button.new()
	b.text = "Main menu"
	b.custom_minimum_size = Vector2(220, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func(): main.go_to_menu())
	v.add_child(b)


func _build_game_over(root: Control) -> void:
	over_panel = ColorRect.new()
	(over_panel as ColorRect).color = Color(0, 0, 0, 0.75)
	over_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_panel.visible = false
	root.add_child(over_panel)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_panel.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	center.add_child(v)
	over_label = _label(28)
	over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(over_label)
	var b := Button.new()
	b.text = "Try again  [R]"
	b.custom_minimum_size = Vector2(240, 54)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(_restart)
	v.add_child(b)
	var m := Button.new()
	m.text = "Main menu"
	m.custom_minimum_size = Vector2(240, 46)
	m.add_theme_font_size_override("font_size", 18)
	m.pressed.connect(func(): main.go_to_menu())
	v.add_child(m)


func show_game_over() -> void:
	var p: Player = main.player
	var secs := int(main.elapsed)
	over_label.text = "The darkness took you.\n\nSurvived %d:%02d     Level %d     %d monsters slain" % [secs / 60, secs % 60, p.level, p.kills]
	over_panel.visible = true


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


# --------------------------------------------------------------- helpers --

func _label(sz: int, text := "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _bar(fill: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.border_color = Color(0.05, 0.04, 0.04)
	bg.set_border_width_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b
