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
# Pickups show halfway between the top message and your head; monster events
# (swarms, packs, bosses) just above them
var pickup_label: Label
var event_label: Label
var pickup_t := 0.0
var event_t := 0.0
var comp_list: VBoxContainer
const COMP_RARITY_COLOR := {"common": Color(0.85, 0.82, 0.76), "uncommon": Color(0.45, 0.85, 0.5), "rare": Color(0.5, 0.7, 1.0)}
var toast_t := 0.0
var skills_row: HBoxContainer
var items_row: HBoxContainer
var dark_overlay: ColorRect
var levelup_panel: Control
var cards_row: HBoxContainer
var reroll_button: Button
var restoke_button: Button   # level-ups: take a torch refill instead of a card
var levelup_hint: Label
var choice_title: Label
var minimap: Minimap
var choices: Array = []
var pause_panel: Control
var pause_buttons: Control   # Resume / Main menu
var pause_confirm: Control   # "End your current run?" Yes / No
var over_panel: Control
var over_label: Label
var over_title: Label
var over_recap: GridContainer
var over_recap_head: Label
var pulse := 0.0
var cd_icons := {}  # spell id ("ult" for the ultimate) -> its icon in the bottom-left bar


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

	# Down the right side: the crafting components you've picked up this run
	comp_list = VBoxContainer.new()
	comp_list.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	comp_list.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	comp_list.position = Vector2(-16, 58)
	comp_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comp_list.add_theme_constant_override("separation", 0)
	root.add_child(comp_list)
	refresh_comp_list.call_deferred()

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
	pickup_label = _toast_label(170.0, 20, Color(1.0, 0.9, 0.65))
	event_label = _toast_label(132.0, 22, Color(1.0, 0.55, 0.4))
	root.add_child(pickup_label)
	root.add_child(event_label)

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
	slots.grow_vertical = Control.GROW_DIRECTION_BEGIN
	slots.offset_left = 16
	slots.offset_bottom = -12
	slots.add_theme_constant_override("separation", 3)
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

	_update_cooldowns(p)

	toast_t -= delta
	toast_label.modulate.a = clampf(toast_t, 0.0, 1.0)
	toast_label.visible = not levelup_panel.visible
	pickup_t -= delta
	pickup_label.modulate.a = clampf(pickup_t, 0.0, 1.0)
	pickup_label.visible = not levelup_panel.visible
	event_t -= delta
	event_label.modulate.a = clampf(event_t, 0.0, 1.0)
	event_label.visible = not levelup_panel.visible

	if levelup_panel.visible:
		_levelup_process(delta)
		for i in choices.size():
			if Input.is_action_just_pressed("choice_%d" % (i + 1)):
				_pick(i)
				break
		if levelup_panel.visible and Input.is_action_just_pressed("reroll"):
			_reroll()
		if levelup_panel.visible and Input.is_action_just_pressed("restoke"):
			_restoke()
	elif over_panel.visible:
		if Input.is_action_just_pressed("restart"):
			_restart()
	elif Input.is_action_just_pressed("pause"):
		if pause_panel.visible and pause_confirm.visible:
			_pause_confirm(false)   # Esc on the "are you sure" backs out to the pause menu
		else:
			_set_paused(not pause_panel.visible)


## "+1 Twig (12)": what you picked up and how many you now have in all.
## Picking up several of the same thing quickly adds them up in one message.
var _comp_last := ""
var _comp_n := 0
func comp_toast(id: String) -> void:
	if id == _comp_last and pickup_t > 0.0:
		_comp_n += 1
	else:
		_comp_last = id
		_comp_n = 1
	pickup_toast("+%d %s  (%d)" % [_comp_n, GameData.COMPONENTS[id]["name"], Stash.counts.get(id, 0)])
	refresh_comp_list()


## Rebuilds the list down the right side: icon, name and how many of each
## component you've picked up this run, in the order of the Crafting
## Components tab. Name coloured by how rare it is.
func refresh_comp_list() -> void:
	if comp_list == null:
		return
	for c in comp_list.get_children():
		c.queue_free()
	if Stash.run.is_empty():
		return
	var head := _label(12, "F O U N D")
	head.add_theme_color_override("font_color", Color(0.75, 0.7, 0.6))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	comp_list.add_child(head)
	for id in GameData.COMPONENTS:
		if not Stash.run.has(id):
			continue
		var d: Dictionary = GameData.COMPONENTS[id]
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		var name_l := _label(15, d["name"])
		name_l.add_theme_color_override("font_color", COMP_RARITY_COLOR.get(d["rarity"], Color.WHITE))
		row.add_child(name_l)
		var n_l := _label(15, "×%d" % Stash.run[id])
		n_l.custom_minimum_size = Vector2(34, 0)
		n_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(n_l)
		var ic := CompIcon.new()
		ic.id = id
		ic.custom_minimum_size = Vector2(26, 24)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		comp_list.add_child(row)


## A component's look, small, for the list down the right side.
class CompIcon extends Control:
	var id := ""
	func _draw() -> void:
		draw_set_transform(Vector2(13, 18), 0, Vector2(1.15, 1.15))
		Pickup.draw_look(self, id, 3)


func toast(text: String) -> void:
	toast_label.text = text
	toast_t = 2.5


## What you just picked up, shown above your head.
func pickup_toast(text: String) -> void:
	pickup_label.text = text
	pickup_t = 2.6


## Monster events (a swarm, a pack, a boss waking), just above the pickups.
func event_toast(text: String) -> void:
	event_label.text = text
	event_t = 3.0


func _toast_label(y: float, font: int, col: Color) -> Label:
	var l := _label(font)
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.position = Vector2(-300, y)
	l.size = Vector2(600, 30)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", col)
	l.modulate.a = 0.0
	return l


func refresh_slots() -> void:
	var p: Player = main.player
	if p == null or skills_row == null:
		return
	_hide_tip()
	cd_icons.clear()
	for c in skills_row.get_children():
		c.queue_free()
	for c in items_row.get_children():
		c.queue_free()
	var ids := p.spell_slots()
	for i in ids.size():
		if i == ids.size() - 1:
			skills_row.add_child(_slot_gap(UTILITY_GAP))
		if ids[i] != "":
			skills_row.add_child(_slot(ids[i], GameData.SKILLS[ids[i]], p.skills[ids[i]]))
		else:
			var e := _slot("", {}, {})
			if i == ids.size() - 1:
				_utility_tip(e)
			skills_row.add_child(e)
	# After the spell slots: the Ultimate's own slot, edged in gold
	skills_row.add_child(_slot_gap(8))
	if p.ultimate != "":
		skills_row.add_child(_slot(p.ultimate, GameData.ULTIMATES[p.ultimate], p.ult_state, "ult"))
	else:
		skills_row.add_child(_slot("", {}, {}, "ult"))
	ids = p.items.keys()
	for i in p.max_items:
		if i < ids.size():
			items_row.add_child(_slot(ids[i], GameData.ITEMS[ids[i]], p.items[ids[i]], "item"))
		else:
			items_row.add_child(_slot("", {}, {}, "item"))


## Extra space before the last spell slot (defence, movement or utility only).
const UTILITY_GAP := 5.0


func _slot_gap(w: float) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(w, 0)
	return gap


## The empty last spell slot says what can go in it when you point at it.
func _utility_tip(ic: SpellIcon) -> void:
	ic.set_tip({"title": "Empty slot", "lines": [["Only takes a defence, movement or utility spell.", Color(1.0, 0.82, 0.3)]]})
	ic.mouse_entered.connect(_show_tip.bind(ic))
	ic.mouse_exited.connect(_hide_tip)


## Cooldown shadows on the spell icons: the share of each cooldown left.
## A spell that's active with its cooldown still to come (Night Cloak) shows a
## full shadow with the seconds it has left.
func _update_cooldowns(p: Player) -> void:
	var runner: SkillRunner = p.skill_runner
	if runner == null:
		return
	for key in cd_icons:
		var ic: SpellIcon = cd_icons[key]
		if not is_instance_valid(ic):
			continue
		var active := runner.active_left(key)
		if active > 0.0:
			ic.set_cooldown(1.0, active)
			continue
		var left := float(runner.timers.get(key, 0.0))
		var full := float(runner.cd_full.get(key, 0.0))
		ic.set_cooldown(left / maxf(full, left) if left > 0.0 and full > 0.0 else 0.0)


## A spell, ultimate or item slot: its icon, how many upgrade cards it has in
## the corner, and a tooltip when you point at it.
func _slot(id: String, def: Dictionary, state: Dictionary, kind := "skill") -> Control:
	var ic := SpellIcon.make(id, def, 42, kind == "ult")
	if def.is_empty():
		return ic
	if kind != "item":
		cd_icons["ult" if kind == "ult" else id] = ic
	ic.set_tip(SpellIcon.tooltip_for(def, state, kind == "ult", kind == "item"))
	ic.mouse_entered.connect(_show_tip.bind(ic))
	ic.mouse_exited.connect(_hide_tip)
	var cards: int = state.get("cards", 0)
	if cards > 0:
		var l := _label(12, "+%d" % cards)
		l.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
		l.add_theme_constant_override("outline_size", 4)
		l.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		l.offset_right = -3
		l.offset_bottom = 1
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.add_child(l)
	return ic


# ------------------------------------------------------------- level up --

const CARD_BG := Color(0.075, 0.07, 0.065, 0.97)
const CARD_EDGE := Color(0.55, 0.53, 0.5)
const TITLE_GOLD := Color(1.0, 0.86, 0.5)
const COMMON_GLOW := Color(0.86, 0.84, 0.8)

var levelup_badge: Label
var choice_sub: Label
var levelup_bar: HBoxContainer
var rays: Control
var ray_color := COMMON_GLOW
var ray_target := COMMON_GLOW
var ray_spin := 0.0
var tip_panel: Control


func _build_levelup(root: Control) -> void:
	levelup_panel = ColorRect.new()
	levelup_panel.color = Color(0, 0, 0, 0.84)
	levelup_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	levelup_panel.visible = false
	root.add_child(levelup_panel)
	# Soft light rays behind the cards, tinted by the card you're on
	rays = Control.new()
	rays.set_anchors_preset(Control.PRESET_FULL_RECT)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rays.draw.connect(_draw_rays)
	levelup_panel.add_child(rays)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	levelup_panel.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	center.add_child(v)

	var badge := PanelContainer.new()
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.98, 0.8, 0.35)
	bsb.set_corner_radius_all(3)
	bsb.content_margin_left = 14
	bsb.content_margin_right = 14
	bsb.content_margin_top = 2
	bsb.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", bsb)
	levelup_badge = _label(14)
	levelup_badge.add_theme_color_override("font_color", Color(0.15, 0.1, 0.04))
	levelup_badge.add_theme_constant_override("outline_size", 0)
	badge.add_child(levelup_badge)
	v.add_child(badge)

	choice_title = _label(50, "Level Up!")
	choice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice_title.add_theme_color_override("font_color", TITLE_GOLD)
	choice_title.add_theme_color_override("font_outline_color", Color(0.25, 0.12, 0.02))
	choice_title.add_theme_constant_override("outline_size", 10)
	v.add_child(choice_title)
	choice_sub = _label(17)
	choice_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice_sub.add_theme_color_override("font_color", Color(0.85, 0.78, 0.6))
	v.add_child(choice_sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	v.add_child(gap)

	cards_row = HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 22)
	v.add_child(cards_row)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 16)
	v.add_child(gap2)

	# Bottom: the spells you have (hover for details) and the reroll button
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 8)
	v.add_child(bottom)
	var sl := _label(14, "S P E L L S")
	sl.add_theme_color_override("font_color", Color(0.8, 0.75, 0.62))
	sl.custom_minimum_size = Vector2(90, 0)
	bottom.add_child(sl)
	levelup_bar = HBoxContainer.new()
	levelup_bar.add_theme_constant_override("separation", 6)
	bottom.add_child(levelup_bar)
	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(26, 0)
	bottom.add_child(gap3)
	reroll_button = Button.new()
	reroll_button.custom_minimum_size = Vector2(150, 42)
	reroll_button.focus_mode = Control.FOCUS_NONE
	reroll_button.add_theme_font_size_override("font_size", 19)
	reroll_button.add_theme_color_override("font_color", TITLE_GOLD)
	reroll_button.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.75))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.3, 0.07, 0.05) if state != "hover" else Color(0.45, 0.12, 0.07)
		if state == "disabled":
			sb.bg_color = Color(0.18, 0.12, 0.1)
		sb.border_color = Color(0.8, 0.55, 0.3)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		reroll_button.add_theme_stylebox_override(state, sb)
	reroll_button.pressed.connect(_reroll)
	bottom.add_child(reroll_button)

	# Restoke Torch: a smaller button beside Reroll. Taking it uses up the level-up.
	restoke_button = Button.new()
	restoke_button.custom_minimum_size = Vector2(0, 34)
	restoke_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	restoke_button.focus_mode = Control.FOCUS_NONE
	restoke_button.add_theme_font_size_override("font_size", 14)
	restoke_button.add_theme_color_override("font_color", Color(1.0, 0.78, 0.45))
	restoke_button.add_theme_color_override("font_hover_color", Color(1, 0.92, 0.7))
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.22, 0.1, 0.04) if state != "hover" else Color(0.36, 0.16, 0.06)
		sb.border_color = Color(0.95, 0.55, 0.2)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 34
		sb.content_margin_right = 10
		restoke_button.add_theme_stylebox_override(state, sb)
	var torch_icon := SpellIcon.make("restoke", {"color": Color(1.0, 0.55, 0.2)}, 24, false)
	torch_icon.position = Vector2(5, 5)
	torch_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	restoke_button.add_child(torch_icon)
	restoke_button.tooltip_text = "Refill your torch to full instead of taking a card."
	restoke_button.pressed.connect(_restoke)
	bottom.add_child(restoke_button)

	levelup_hint = _label(12, "")
	levelup_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	levelup_hint.add_theme_color_override("font_color", Color(0.65, 0.62, 0.55))
	v.add_child(levelup_hint)


func _draw_rays() -> void:
	var c := rays.size * Vector2(0.5, 0.42)
	var reach := rays.size.length()
	for i in 14:
		var a := ray_spin + TAU * i / 14.0
		var w := 0.07
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a - w) * reach, c + Vector2.from_angle(a + w) * reach])
		rays.draw_colored_polygon(pts, Color(ray_color, 0.07))
	for i in 6:
		rays.draw_circle(c, 420.0 - i * 60.0, Color(ray_color, 0.025))


func _levelup_process(delta: float) -> void:
	ray_spin += delta * 0.05
	ray_color = ray_color.lerp(ray_target, minf(1.0, delta * 6.0))
	rays.queue_redraw()


func show_level_up(opts: Array, badge: String, title: String, sub: String, restoke := false) -> void:
	choices = opts
	# Letter-spaced word, number left as is: "L E V E L   11"
	var words := badge.split(" ")
	levelup_badge.text = " ".join(words[0].split("")) + ("   " + " ".join(words.slice(1)) if words.size() > 1 else "")
	choice_title.text = title
	choice_sub.text = sub
	for c in cards_row.get_children():
		cards_row.remove_child(c)
		c.queue_free()
	var first: Button = null
	for i in opts.size():
		var card := _card(opts[i], i)
		cards_row.add_child(card)
		if first == null:
			first = card
	var left: int = main.player.rerolls
	reroll_button.text = "Reroll  %d   [R]" % left
	reroll_button.disabled = left <= 0
	restoke_button.visible = restoke
	restoke_button.text = "Restoke Torch  %d%%   [T]" % roundi(main.player.torch_ratio() * 100.0)
	levelup_hint.text = "Click a card or press its number.  R to reroll." + ("  T to restoke your torch instead." if restoke else "")
	_fill_levelup_bar()
	levelup_panel.visible = true
	if first:
		_focus_card.call_deferred(first)


func _focus_card(card: Button) -> void:
	# The card may already have been replaced by a reroll
	if is_instance_valid(card) and card.is_inside_tree():
		card.grab_focus()


## Take a full torch instead of a card.
func _restoke() -> void:
	if not levelup_panel.visible or not restoke_button.visible:
		return
	UiSound.click()
	_hide_tip()
	levelup_panel.visible = false
	main.choose({"type": "restoke", "id": ""})


func _reroll() -> void:
	if levelup_panel.visible:
		UiSound.click()
		_hide_tip()
		main.reroll()


## Your current numbers for the spell, item or ultimate a card upgrades.
func _choice_state(c: Dictionary) -> Dictionary:
	var p: Player = main.player
	match c["type"]:
		"skill":
			return p.skills.get(c["id"], {})
		"item":
			return p.items.get(c["id"], {})
		"ultimate":
			return p.ult_state
	return {}


## The definition (name, colour, description) behind a choice.
func _choice_def(c: Dictionary) -> Dictionary:
	match c["type"]:
		"skill":
			return GameData.SKILLS[c["id"]]
		"item":
			return GameData.ITEMS[c["id"]]
		"ultimate":
			return GameData.ULTIMATES[c["id"]]
		"restoke":
			return {"color": Color(1.0, 0.55, 0.2)}
	return {"color": Color(0.9, 0.3, 0.3)}


func _card(c: Dictionary, index: int) -> Button:
	var def := _choice_def(c)
	var p: Player = main.player
	var rarity: int = c.get("rarity", 0)
	var r: Dictionary = GameData.RARITIES[rarity]
	var is_ult: bool = c["type"] == "ultimate"
	# Name colour, and the glow when the card is picked out
	var accent: Color = Color(0.92, 0.9, 0.86) if rarity == 0 else r["color"].lightened(0.25)
	# The glow is the rarity's own colour (made brighter, not paler) so you can tell it at a glance
	var glow: Color = COMMON_GLOW if rarity == 0 else Color.from_hsv(r["color"].h, minf(1.0, r["color"].s * 1.05), maxf(r["color"].v, 0.95))
	var rarity_text: String = r["name"]
	if is_ult:
		accent = Color(1.0, 0.8, 0.3)
		glow = accent
		if c.get("new", false):
			rarity_text = "Ultimate"
	elif c["type"] == "restoke":
		rarity_text = "Torch"
		accent = Color(1.0, 0.65, 0.3)
		glow = accent
	elif c["type"] == "heal":
		rarity_text = "Food"

	var b := Button.new()
	b.custom_minimum_size = Vector2(206, 336)
	b.focus_mode = Control.FOCUS_ALL
	var edge: Color = CARD_EDGE if rarity == 0 else r["color"]
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = CARD_BG
		sb.border_color = edge
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
		if state != "normal":
			sb.bg_color = CARD_BG.lerp(glow, 0.12)
			sb.border_color = glow
			sb.set_border_width_all(4)
			sb.shadow_color = Color(glow, 0.7)
			sb.shadow_size = 20
		b.add_theme_stylebox_override(state, sb)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(_card_lift.bind(b, true, glow))
	b.focus_exited.connect(_card_lift.bind(b, false, glow))
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12
	v.offset_right = -12
	v.offset_top = 15
	v.offset_bottom = -10
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)

	var icon_row := CenterContainer.new()
	icon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_id: String = c["id"] if c["id"] != "" else c["type"]
	icon_row.add_child(SpellIcon.make(ic_id, def, 58, is_ult))
	v.add_child(icon_row)
	v.add_child(_spacer(6))
	var rl := _card_label(12, " ".join(rarity_text.to_upper().split("")), Color(0.85, 0.82, 0.76) if rarity == 0 and not is_ult else accent)
	v.add_child(rl)
	v.add_child(_card_label(19, c["title"], accent))
	var sub := "Upgrade"
	match c["type"]:
		"skill":
			sub = "New spell" if c.get("new", false) else "Upgrade"
		"item":
			sub = "New item" if c.get("new", false) else "Upgrade"
		"ultimate":
			sub = "New ultimate" if c.get("new", false) else "Upgrade"
		"restoke":
			sub = "Refill"
		"heal":
			sub = "Heal"
	v.add_child(_card_label(13, sub, Color(0.72, 0.68, 0.6)))
	v.add_child(_rule())

	var desc := RichTextLabel.new()
	desc.bbcode_enabled = true
	desc.fit_content = true
	desc.scroll_active = false
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.add_theme_font_size_override("normal_font_size", 13)
	desc.add_theme_color_override("default_color", Color(0.93, 0.91, 0.86))
	var text := ""
	if c.has("card"):
		var parts := []
		for part in c["card"]["parts"]:
			parts.append(Upgrades.part_bbcode(part, _choice_state(c)))
		text = "\n".join(parts)
	elif def.has("desc"):
		text = def["desc"]
		if def.has("range"):
			text += "\n\n[color=#a89f8c][font_size=13]%s[/font_size][/color]" % ("Only hits in your light" if def["range"] == "light" else "Only affects you" if def["range"] == "self" else "Reaches past your light")
	else:
		text = c["text"]
	if text.length() > 160:
		desc.add_theme_font_size_override("normal_font_size", 11)
	elif text.length() > 115:
		desc.add_theme_font_size_override("normal_font_size", 12)
	desc.text = "[center]%s[/center]" % text
	v.add_child(desc)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)
	v.add_child(_rule())
	var foot := ""
	match c["type"]:
		"skill":
			foot = _spell_slot_text(p, c["id"]) if c.get("new", false) else "Improves a spell you know"
		"item":
			foot = "Takes an item slot · %d/%d" % [p.items.size() + 1, p.max_items] if c.get("new", false) else "Improves an item you carry"
		"ultimate":
			foot = "Takes your Ultimate slot" if c.get("new", false) else "Improves your Ultimate"
		"restoke":
			foot = "Doesn't use a slot"
		"heal":
			foot = "Doesn't use a slot"
	v.add_child(_card_label(12, foot, Color(0.7, 0.66, 0.58)))

	# Number in the top-left corner, NEW badge in the top-right
	var num := Label.new()
	num.text = str(index + 1)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.position = Vector2(10, 10)
	num.size = Vector2(28, 28)
	num.add_theme_font_size_override("font_size", 14)
	num.add_theme_color_override("font_color", Color(0.85, 0.82, 0.76))
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.13, 0.12, 0.11)
	nsb.border_color = Color(0.4, 0.38, 0.35)
	nsb.set_border_width_all(2)
	nsb.set_corner_radius_all(14)
	num.add_theme_stylebox_override("normal", nsb)
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(num)
	if c.get("new", false):
		var tag := Label.new()
		tag.text = "NEW"
		tag.add_theme_font_size_override("font_size", 12)
		var dark := rarity == 0 and not is_ult
		tag.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color(0.9, 0.9, 0.88) if dark else glow
		tsb.set_corner_radius_all(3)
		tsb.content_margin_left = 8
		tsb.content_margin_right = 8
		tsb.content_margin_top = 1
		tsb.content_margin_bottom = 1
		tag.add_theme_stylebox_override("normal", tsb)
		tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tag.offset_right = -11
		tag.offset_top = 12
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
	b.pressed.connect(_pick.bind(index))
	return b


## Lifts the card you're on and tints the background rays to its rarity.
func _card_lift(b: Button, on: bool, glow: Color) -> void:
	b.z_index = 1 if on else 0
	var tw := b.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(b, "scale", Vector2.ONE * (1.06 if on else 1.0), 0.12).set_trans(Tween.TRANS_QUAD)
	if on:
		ray_target = glow


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _rule() -> Control:
	var wrap := MarginContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override("margin_left", 30)
	wrap.add_theme_constant_override("margin_right", 30)
	wrap.add_theme_constant_override("margin_top", 5)
	wrap.add_theme_constant_override("margin_bottom", 5)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0, 1)
	line.color = Color(0.45, 0.42, 0.36, 0.6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(line)
	return wrap


## Which slot a new spell would take, for the foot of its card.
func _spell_slot_text(p: Player, id: String) -> String:
	var slots := p.spell_slots()
	if Player.is_utility(id) and slots.back() == "":
		return "Takes your defence / movement / utility slot"
	var normal := slots.slice(0, -1)
	return "Takes a spell slot · %d/%d" % [normal.size() - normal.count("") + 1, normal.size()]


func _card_label(sz: int, text: String, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The spells you have, along the bottom of the level-up screen.
func _fill_levelup_bar() -> void:
	for c in levelup_bar.get_children():
		levelup_bar.remove_child(c)
		c.queue_free()
	var p: Player = main.player
	var ids := p.spell_slots()
	for i in ids.size():
		if i == ids.size() - 1:
			levelup_bar.add_child(_slot_gap(UTILITY_GAP))
		if ids[i] != "":
			var d: Dictionary = GameData.SKILLS[ids[i]]
			levelup_bar.add_child(_tip_icon(ids[i], d, SpellIcon.tooltip_for(d, p.skills[ids[i]], false), false))
		else:
			var blank := SpellIcon.make("", {}, 40)
			if i == ids.size() - 1:
				_utility_tip(blank)
			levelup_bar.add_child(blank)
	levelup_bar.add_child(_slot_gap(8))
	if p.ultimate != "":
		var ud: Dictionary = GameData.ULTIMATES[p.ultimate]
		levelup_bar.add_child(_tip_icon(p.ultimate, ud, SpellIcon.tooltip_for(ud, p.ult_state, true), true))
	else:
		var e := SpellIcon.make("", {}, 40, true)
		levelup_bar.add_child(e)


func _tip_icon(id: String, def: Dictionary, tip: Dictionary, ult: bool) -> SpellIcon:
	var ic := SpellIcon.make(id, def, 40, ult)
	ic.set_tip(tip)
	ic.mouse_entered.connect(_show_tip.bind(ic))
	ic.mouse_exited.connect(_hide_tip)
	return ic


func _show_tip(ic: SpellIcon) -> void:
	_hide_tip()
	tip_panel = ic.make_tooltip()
	if tip_panel == null:
		return
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.z_index = 10
	(levelup_panel if levelup_panel.visible else levelup_panel.get_parent()).add_child(tip_panel)
	tip_panel.reset_size()
	var at := ic.global_position + Vector2(ic.size.x * 0.5 - tip_panel.size.x * 0.5, -tip_panel.size.y - 12)
	var vp := get_viewport().get_visible_rect().size
	at.x = clampf(at.x, 8, vp.x - tip_panel.size.x - 8)
	at.y = maxf(at.y, 8)
	tip_panel.global_position = at


func _hide_tip() -> void:
	if is_instance_valid(tip_panel):
		tip_panel.queue_free()
	tip_panel = null


func _pick(index: int) -> void:
	if not levelup_panel.visible or index >= choices.size():
		return
	UiSound.click()
	_hide_tip()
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
	pause_buttons = VBoxContainer.new()
	pause_buttons.add_theme_constant_override("separation", 12)
	v.add_child(pause_buttons)
	pause_buttons.add_child(_pause_button("Resume", func(): _set_paused(false)))
	pause_buttons.add_child(_pause_button("Main menu", func(): _pause_confirm(true)))
	# Asked before leaving: going to the menu ends the run
	pause_confirm = VBoxContainer.new()
	pause_confirm.add_theme_constant_override("separation", 12)
	pause_confirm.visible = false
	v.add_child(pause_confirm)
	var q := _label(20, "Are you sure you want to end your current run?")
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_confirm.add_child(q)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_confirm.add_child(row)
	row.add_child(_pause_button("Yes, end run", func(): main.go_to_menu()))
	row.add_child(_pause_button("No, keep playing", func(): _pause_confirm(false)))


func _pause_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(on_press)
	return b


func _set_paused(on: bool) -> void:
	pause_panel.visible = on
	get_tree().paused = on
	_pause_confirm(false)


## Swaps the pause menu's buttons for the "end your current run?" question, or back.
func _pause_confirm(on: bool) -> void:
	pause_confirm.visible = on
	pause_buttons.visible = not on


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
	over_title = _label(28)
	over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(over_title)
	# What hit you in the last few seconds: one row per source
	var recap_bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.06, 0.85)
	sb.border_color = Color(0.45, 0.15, 0.12)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	recap_bg.add_theme_stylebox_override("panel", sb)
	recap_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(recap_bg)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	recap_bg.add_child(rv)
	over_recap_head = _label(18)
	over_recap_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(over_recap_head)
	over_recap = GridContainer.new()
	over_recap.columns = 4
	over_recap.add_theme_constant_override("h_separation", 16)
	over_recap.add_theme_constant_override("v_separation", 6)
	rv.add_child(over_recap)
	over_label = _label(22)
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
	var killer := p.killed_by if p.killed_by != "" else "The darkness"
	over_title.text = "You died.\nKilled by %s" % _with_article(killer)
	_fill_recap(p)
	over_label.text = "Survived %d:%02d     Level %d     %d monsters slain" % [secs / 60, secs % 60, p.level, p.kills]
	var got := Stash.run_text()
	over_label.text += "\n\nKept for crafting:\n" + (got if got != "" else "nothing this time")
	over_panel.visible = true


## The death screen's recap: damage taken in the last few seconds, per source.
func _fill_recap(p: Player) -> void:
	for c in over_recap.get_children():
		c.queue_free()
	var rows: Array = p.damage_recap()
	var total := 0.0
	for row in rows:
		total += row["amount"]
	over_recap_head.text = "Damage taken in the last %d seconds: %d" % [int(Player.RECAP_SECONDS), roundi(total)]
	if rows.is_empty():
		return
	var top: float = maxf(rows[0]["amount"], 1.0)
	for row in rows:
		var killer: bool = row["source"] == p.killed_by
		var name_l := _label(17, row["source"] + ("  (final blow)" if killer else ""))
		if killer:
			name_l.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
		over_recap.add_child(name_l)
		var bar_box := Control.new()
		bar_box.custom_minimum_size = Vector2(180, 14)
		bar_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bar := ColorRect.new()
		bar.color = Color(0.75, 0.2, 0.15) if killer else Color(0.55, 0.22, 0.18)
		bar.size = Vector2(maxf(3.0, 180.0 * row["amount"] / top), 14)
		bar_box.add_child(bar)
		over_recap.add_child(bar_box)
		var hits: int = row["hits"]
		over_recap.add_child(_label(17, "%d hit%s" % [hits, "" if hits == 1 else "s"] if hits > 0 else "over time"))
		var amt := _label(17, str(roundi(row["amount"])))
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amt.custom_minimum_size = Vector2(44, 0)
		over_recap.add_child(amt)


func _with_article(source: String) -> String:
	if source.begins_with("The ") or source.begins_with("Night Horror's"):
		return ("the " + source.substr(4)) if source.begins_with("The ") else "the " + source
	if source == source.to_lower():
		return source
	return ("an " if source[0] in "AEIOU" else "a ") + source


func _restart() -> void:
	UiSound.click()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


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
