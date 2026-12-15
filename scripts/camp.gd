extends Control
## The Camp, reached from the main menu: craft permanent upgrades from the
## components you've gathered (Stash). Every upgrade is shown from the start,
## with how many levels it has; only the next level's recipe is shown, and
## the one after it appears once that level is crafted. A craft can be undone,
## but you only get back half of each of its components (rounded up), so a
## single rare part always comes back.

const PAPER := Color(0.84, 0.77, 0.62)
const INK := Color(0.1, 0.08, 0.07)
const CARD_BG := Color(0.09, 0.08, 0.075, 0.97)
const CARD_EDGE := Color(0.42, 0.38, 0.32)
const OK_COL := Color(0.55, 0.85, 0.5)
const SHORT_COL := Color(0.95, 0.45, 0.4)
const TYPE_COL := {"Defence": Color(0.55, 0.7, 0.9), "Offence": Color(0.95, 0.5, 0.4), "Torch": Color(1.0, 0.7, 0.35),
	"Fire": Color(1.0, 0.5, 0.2), "Movement": Color(0.6, 0.85, 0.55), "Utility": Color(0.8, 0.7, 0.95)}

var comp_row: HFlowContainer
var grid: GridContainer
var confirm: ConfirmationDialog
var _undo_id := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Stash.load_stash()
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.045, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var glow := CampGlow.new()
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 24)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)

	var top := HBoxContainer.new()
	v.add_child(top)
	var back := _button("Back", 140)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_back)
	top.add_child(back)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	var title := _label(40, "Camp")
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	tv.add_child(title)
	tv.add_child(_label(15, "Craft upgrades that last for every run. Undoing a craft gives back only half of what it used (rounded up)."))
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(140, 0)
	top.add_child(pad)

	# Every component and how many you have
	comp_row = HFlowContainer.new()
	comp_row.alignment = FlowContainer.ALIGNMENT_CENTER
	comp_row.add_theme_constant_override("h_separation", 14)
	comp_row.add_theme_constant_override("v_separation", 2)
	v.add_child(comp_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	center.add_child(grid)

	confirm = ConfirmationDialog.new()
	confirm.title = "Undo craft?"
	confirm.ok_button_text = "Undo"
	confirm.confirmed.connect(_do_undo)
	add_child(confirm)
	_refresh()
	back.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not confirm.visible:
		_back()


func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _refresh() -> void:
	for c in comp_row.get_children():
		c.queue_free()
	for id in GameData.COMPONENTS:
		comp_row.add_child(_comp_chip(id, int(Stash.counts.get(id, 0))))
	for c in grid.get_children():
		c.queue_free()
	for id in GameData.RECIPES:
		grid.add_child(_card(id))


func _comp_chip(id: String, n: int) -> Control:
	var d: Dictionary = GameData.COMPONENTS[id]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	var ic := Hud.CompIcon.new()
	ic.id = id
	ic.custom_minimum_size = Vector2(26, 24)
	h.add_child(ic)
	var l := _label(14, "%s %d" % [d["name"], n])
	l.add_theme_color_override("font_color", Hud.COMP_RARITY_COLOR[d["rarity"]] if n > 0 else Color(0.45, 0.43, 0.4))
	h.add_child(l)
	return h


func _card(id: String) -> Control:
	var r: Dictionary = GameData.RECIPES[id]
	var lv := Stash.level(id)
	var mx := Stash.max_level(id)
	var tcol: Color = TYPE_COL.get(r["type"], PAPER)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(296, 236)
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_BG
	sb.border_color = tcol if lv >= mx else CARD_EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)

	var tag := _label(11, " ".join(r["type"].to_upper().split("")))
	tag.add_theme_color_override("font_color", tcol)
	v.add_child(tag)
	var name_l := _label(20, r["name"])
	name_l.add_theme_color_override("font_color", Color(0.97, 0.93, 0.85))
	v.add_child(name_l)
	# What the next level gives; once it's fully crafted, what it gives in all
	var desc := _label(14, _effect_text(id, lv) if lv < mx else _effect_text(id, -1) + (" in all" if mx > 1 and not r.get("total", false) else ""))
	desc.add_theme_color_override("font_color", Color(0.8, 0.76, 0.68))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	# Pips: one per level, filled for each one crafted
	var pip_row := HBoxContainer.new()
	pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pip_row.add_theme_constant_override("separation", 5)
	for i in mx:
		var pip := Pip.new()
		pip.filled = i < lv
		pip.color = tcol
		pip.custom_minimum_size = Vector2(16, 16)
		pip_row.add_child(pip)
	var lv_l := _label(13, "  Level %d / %d" % [lv, mx])
	lv_l.add_theme_color_override("font_color", Color(0.75, 0.71, 0.64))
	pip_row.add_child(lv_l)
	v.add_child(pip_row)
	v.add_child(_rule())

	# The recipe for the next level only
	var cost := Stash.next_cost(id)
	if cost.is_empty():
		var done := _label(15, "Fully crafted")
		done.add_theme_color_override("font_color", tcol)
		v.add_child(done)
	else:
		var head := _label(12, "LEVEL %d NEEDS" % (lv + 1))
		head.add_theme_color_override("font_color", Color(0.7, 0.66, 0.58))
		v.add_child(head)
		for c in cost:
			v.add_child(_cost_line(c, int(cost[c])))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fill)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 8)
	v.add_child(btns)
	if not cost.is_empty():
		var cb := _button("Craft", 120)
		cb.disabled = not Stash.can_craft(id)
		cb.pressed.connect(_craft.bind(id))
		btns.add_child(cb)
	if lv > 0:
		var ub := _button("Undo", 90, true)
		ub.pressed.connect(_ask_undo.bind(id))
		btns.add_child(ub)
	return p


## The recipe's effect for one level (its own number), or for every level
## together when `lv` is -1. Fractions are percentages (0.05 -> 5%).
func _effect_text(id: String, lv: int) -> String:
	var r: Dictionary = GameData.RECIPES[id]
	var v := 0.0
	if lv < 0:
		for x in r["per"]:
			v += float(x)
	elif r.get("total", false):
		for i in lv + 1:  # what you'll have once this level is crafted
			v += float(r["per"][i])
	else:
		v = float(r["per"][lv])
	var pct: bool = String(r["desc"]).contains("{v}%")
	var shown := v * 100.0 if pct else v
	return String(r["desc"]).replace("{v}", str(snappedf(shown, 0.1)).trim_suffix(".0"))


func _cost_line(c: String, need: int) -> Control:
	var have := int(Stash.counts.get(c, 0))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 4)
	var ic := Hud.CompIcon.new()
	ic.id = c
	ic.custom_minimum_size = Vector2(26, 22)
	h.add_child(ic)
	var l := _label(14, "%d %s" % [need, GameData.COMPONENTS[c]["name"]])
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	h.add_child(l)
	var hv := _label(13, "(%d)" % have)
	hv.add_theme_color_override("font_color", OK_COL if have >= need else SHORT_COL)
	h.add_child(hv)
	return h


func _craft(id: String) -> void:
	if Stash.craft(id):
		_refresh()


func _ask_undo(id: String) -> void:
	_undo_id = id
	var cost: Dictionary = GameData.RECIPES[id]["costs"][Stash.level(id) - 1]
	var back := Stash.undo_refund(id)
	var got := []
	var lost := []
	for c in cost:
		got.append("%d %s" % [back[c], GameData.COMPONENTS[c]["name"]])
		var n: int = int(cost[c]) - int(back[c])
		if n > 0:
			lost.append("%d %s" % [n, GameData.COMPONENTS[c]["name"]])
	confirm.dialog_text = "Take %s back down to level %d?\n\nYou get back: %s\nLost for good: %s" % [
		GameData.RECIPES[id]["name"], Stash.level(id) - 1, ", ".join(got), ", ".join(lost) if not lost.is_empty() else "nothing"]
	confirm.popup_centered()


func _do_undo() -> void:
	if Stash.undo(_undo_id):
		_refresh()


func _rule() -> Control:
	var c := ColorRect.new()
	c.color = Color(0.35, 0.32, 0.28, 0.6)
	c.custom_minimum_size = Vector2(0, 1)
	return c


func _button(text: String, w: float, quiet := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 36)
	b.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = (Color(0.25, 0.22, 0.2) if quiet else PAPER)
		if state == "hover" or state == "focus":
			sb.bg_color = sb.bg_color.lightened(0.12)
		if state == "disabled":
			sb.bg_color = Color(0.22, 0.2, 0.19)
		sb.set_corner_radius_all(5)
		b.add_theme_stylebox_override(state, sb)
	var fc := Color(0.92, 0.88, 0.8) if quiet else INK
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.47, 0.44))
	return b


func _label(sz: int, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 4)
	return l


## A level pip: a small diamond, filled once that level is crafted.
class Pip extends Control:
	var filled := false
	var color := Color.WHITE
	func _draw() -> void:
		var c := size * 0.5
		var pts := PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)])
		if filled:
			draw_colored_polygon(pts, color)
		pts.append(pts[0])
		draw_polyline(pts, color if filled else Color(0.45, 0.42, 0.38), 1.5)


## A warm campfire glow at the bottom of the screen.
class CampGlow extends Control:
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y + 60.0)
		for i in 8:
			draw_circle(c, 700.0 - i * 80.0, Color(1.0, 0.5, 0.15, 0.025))
