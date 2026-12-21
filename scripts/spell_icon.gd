class_name SpellIcon
extends Control
## A framed square icon for a spell, ultimate or item, drawn in code (the
## game has no image files). Used on level-up cards and in the spell bar.
## Give it a `tip` (from SpellIcon.tooltip_for) to show a tooltip on hover.

const GOLD := Color(0.95, 0.75, 0.3)

var id := ""
var def: Dictionary = {}
var ult := false
var empty := false
var tip: Dictionary = {}   # {"title", "right", "lines": [[text, color], ...]}
var cooldown := 0.0        # share of the cooldown still to go (1 = just cast)


var active_left := 0.0     # seconds left while the spell is running (shown as a number)


## Sets the cooldown shadow (1 = full shadow, 0 = ready), and the seconds
## left on a running spell, if any. Redraws only on change.
func set_cooldown(frac: float, active := 0.0) -> void:
	frac = clampf(frac, 0.0, 1.0)
	var shown_changed := _secs_text(active) != _secs_text(active_left)
	if absf(frac - cooldown) > 0.002 or (frac == 0.0 and cooldown != 0.0) or shown_changed:
		cooldown = frac
		active_left = active
		queue_redraw()
	active_left = active


static func _secs_text(t: float) -> String:
	if t <= 0.0:
		return ""
	# Rounded up, so it never shows 0.0 while still running
	return "%.1f" % (ceilf(t * 10.0) / 10.0) if t < 10.0 else str(ceili(t))


static func make(p_id: String, p_def: Dictionary, size_px: float, p_ult := false) -> SpellIcon:
	var ic := SpellIcon.new()
	ic.id = p_id
	ic.def = p_def
	ic.ult = p_ult
	ic.empty = p_def.is_empty()
	ic.custom_minimum_size = Vector2(size_px, size_px)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## Turns on hovering (the HUD shows the tooltip, so it works while paused).
func set_tip(t: Dictionary) -> void:
	tip = t
	mouse_filter = Control.MOUSE_FILTER_STOP


## Builds the tooltip panel for this icon.
func make_tooltip() -> Control:
	if tip.is_empty():
		return null
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.1, 0.96)
	sb.border_color = Color(0.55, 0.55, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.custom_minimum_size = Vector2(320, 0)
	panel.add_child(v)
	var head := HBoxContainer.new()
	var t := Label.new()
	t.text = tip["title"]
	t.add_theme_font_size_override("font_size", 17)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var r := Label.new()
	r.text = tip.get("right", "")
	r.add_theme_color_override("font_color", Color(0.85, 0.78, 0.6))
	r.add_theme_font_size_override("font_size", 13)
	head.add_child(r)
	v.add_child(head)
	for line in tip.get("lines", []):
		if line[0] == "":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 6)
			v.add_child(gap)
			continue
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = line[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(320 if line.size() < 3 else 170, 0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override("font_color", line[1])
		l.add_theme_font_size_override("font_size", 13)
		row.add_child(l)
		if line.size() >= 3:  # a right-hand note on the same row
			var rr := Label.new()
			rr.text = line[2]
			rr.add_theme_color_override("font_color", Color(0.75, 0.72, 0.65))
			rr.add_theme_font_size_override("font_size", 13)
			row.add_child(rr)
		v.add_child(row)
	return panel


## Tooltip contents for a spell or ultimate the player has.
static func tooltip_for(p_def: Dictionary, state: Dictionary, is_ult: bool, is_item := false) -> Dictionary:
	var lines := []
	var v: Dictionary = state["v"]
	if is_item:
		lines.append(["Item - always active", Color(0.9, 0.9, 0.9)])
	else:
		var reach := "Reaches past your light" if p_def.get("range", "") == "area" else "Only in your light"
		if p_def.get("range", "") == "self":
			reach = "Only affects you"
		lines.append([reach, Color(0.9, 0.9, 0.9)])
		var cd := ""
		if v.has("cooldown"):
			cd = "%.1f sec cooldown" % float(v["cooldown"])
		lines.append(["Ultimate - automatic" if is_ult else "Automatic", Color(0.9, 0.9, 0.9), cd])
	lines.append([p_def["desc"], Color(1.0, 0.82, 0.3)])
	var bonus := []
	var base: Dictionary = p_def["base"]
	for k in base:
		if not v.has(k) or typeof(base[k]) == TYPE_BOOL:
			continue
		var b := float(base[k])
		var now := float(v[k])
		if is_equal_approx(b, now):
			continue
		var a := _stat_attr(p_def, k)
		var nm := str(a.get("name", k.capitalize())).to_lower()
		if a.get("type", "") in ["legendary", "unlock", "once"] and typeof(base[k]) == TYPE_INT:
			bonus.append(str(a.get("name", k)))
		elif typeof(base[k]) == TYPE_INT:
			bonus.append("+%d %s" % [int(now - b), nm])
		elif a.get("unit", "") == "s":
			bonus.append("+%s s %s" % [Upgrades._num(now - b), nm])
		elif a.has("show"):
			# Percentage stats: show where it is now, e.g. "dodge chance 14%"
			bonus.append("%s %s%%" % [nm, Upgrades._num(Upgrades.shown(a, now))] + (" fuel" if a["show"] == "fuel" else ""))
		elif a.get("op", "mul") in ["add", "sub"]:
			bonus.append("%+d%% %s" % [roundi((now - b) * 100.0), nm])
		elif b != 0.0 and a.get("op", "mul") == "faster":
			bonus.append("+%d%% %s" % [roundi((b / now - 1.0) * 100.0), nm])
		elif b != 0.0 and a.get("op", "mul") == "less":
			bonus.append("-%d%% %s" % [roundi((1.0 - now / b) * 100.0), nm])
		elif b != 0.0:
			bonus.append("%+d%% %s" % [roundi((now / b - 1.0) * 100.0), nm])
	if not bonus.is_empty():
		lines.append(["", Color.WHITE])
		lines.append(["Your upgrades: " + ", ".join(bonus), Color(0.35, 0.95, 0.35)])
	var cards: int = state.get("cards", 0)
	return {"title": p_def["name"], "right": "%d upgrade%s" % [cards, "" if cards == 1 else "s"], "lines": lines}


static func _stat_attr(p_def: Dictionary, stat: String) -> Dictionary:
	for a in p_def.get("upgrades", []):
		if a.get("stat", "") == stat:
			return a
	return {}


# ------------------------------------------------------------------ draw --

func _draw() -> void:
	var s := size.x
	var r := Rect2(Vector2.ZERO, size)
	var col: Color = def.get("color", Color(0.4, 0.4, 0.4))
	if empty:
		draw_rect(r, Color(0, 0, 0, 0.55))
		draw_rect(r.grow(-1), Color(0.35, 0.32, 0.28), false, 2.0)
		return
	# Background: dark, glowing in the spell's colour toward the middle
	draw_rect(r, col.darkened(0.82))
	var steps := 7
	for i in steps:
		var f := 1.0 - float(i) / steps
		draw_circle(size * 0.5, s * 0.5 * f, Color(col.r, col.g, col.b, 0.09).darkened(0.2))
	draw_set_transform(size * 0.5, 0.0, Vector2(s, s) / 100.0)
	_glyph(col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if cooldown > 0.0:
		_draw_cooldown(r)
	# Bevelled frame
	var frame := GOLD if ult else Color(0.62, 0.6, 0.58)
	draw_rect(r.grow(-1.5), frame, false, 3.0)
	draw_rect(r.grow(-4.5), Color(0, 0, 0, 0.6), false, 1.5)
	draw_line(Vector2(3, 3), Vector2(s - 3, 3), Color(1, 1, 1, 0.35), 1.5)


## A shadow over the part of the cooldown still to go. It starts as a full
## shadow and clears clockwise from 12 o'clock as the spell comes back.
func _draw_cooldown(r: Rect2) -> void:
	var c := r.get_center()
	var reach := r.size.length()
	var start := -PI / 2 + TAU * (1.0 - cooldown)
	var pie := PackedVector2Array([c])
	var steps := maxi(2, ceili(cooldown * 48.0))
	for i in steps + 1:
		pie.append(c + Vector2.from_angle(start + TAU * cooldown * i / steps) * reach)
	var box := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for poly in Geometry2D.intersect_polygons(pie, box):
		draw_colored_polygon(poly, Color(0, 0, 0, 0.72))
	if active_left > 0.0:
		# Running: full shadow with the seconds left, no clearing edge
		var txt := _secs_text(active_left)
		var font := ThemeDB.fallback_font
		var fs := int(r.size.y * 0.42)
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := Vector2(c.x - w * 0.5, c.y + fs * 0.35)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.92, 0.6))
		return
	# A bright edge where the shadow is clearing
	var d := Vector2.from_angle(start)
	var to_edge := minf(r.size.x * 0.5 / maxf(absf(d.x), 0.001), r.size.y * 0.5 / maxf(absf(d.y), 0.001))
	draw_line(c, c + d * to_edge, Color(1, 0.9, 0.6, 0.55), 1.5)


# Glyphs are drawn in a 100x100 box centred on (0,0).

func _blade(at: Vector2, ang: float, length: float, c: Color) -> void:
	var d := Vector2.from_angle(ang)
	var n := d.orthogonal()
	var w := length * 0.11
	var tip := at + d * length * 0.6
	var base := at - d * length * 0.05
	draw_colored_polygon(PackedVector2Array([tip, base + n * w, base - n * w]), c)
	draw_line(tip, base, c.lightened(0.5), 1.2)
	draw_line(base + n * w * 1.9, base - n * w * 1.9, GOLD.darkened(0.2), length * 0.06)
	draw_line(base, base - d * length * 0.28, Color(0.35, 0.22, 0.12), length * 0.08)
	draw_circle(base - d * length * 0.31, length * 0.05, GOLD.darkened(0.2))


func _cloud(at: Vector2, sc: float, c: Color) -> void:
	for p in [Vector2(-18, 6), Vector2(0, -6), Vector2(18, 4), Vector2(-6, 12), Vector2(10, 14)]:
		draw_circle(at + p * sc, 15.0 * sc, c)


func _flame(at: Vector2, sc: float) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		var k := (1.0 - sin(t)) * 0.5  # taller at the top
		var p := Vector2(cos(t) * 16.0 * (0.6 + 0.4 * (1.0 - k)), sin(t) * 16.0 - k * k * 22.0)
		outer.append(at + p * sc)
		inner.append(at + (p * 0.55 + Vector2(0, 6)) * sc)
	draw_colored_polygon(outer, Color(1.0, 0.45, 0.1))
	draw_colored_polygon(inner, Color(1.0, 0.9, 0.4))


func _star(at: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(at + Vector2.from_angle(TAU * i / 8.0 - PI / 2) * (r if i % 2 == 0 else r * 0.35))
	draw_colored_polygon(pts, c)


func _glyph(col: Color) -> void:
	var steel := Color(0.85, 0.88, 0.95)
	match id:
		"dagger":
			_blade(Vector2(-6, 8), -PI / 4, 70, steel)
		"orbit":
			draw_arc(Vector2.ZERO, 26, 0, TAU, 40, Color(col, 0.5), 3.0)
			for i in 3:
				var a := TAU * i / 3.0
				_blade(Vector2.from_angle(a) * 26, a + PI / 2, 30, col.lightened(0.4))
			draw_circle(Vector2.ZERO, 8, Color(0.1, 0.05, 0.15))
		"backstab":
			_blade(Vector2(-4, 6), -PI / 4, 64, steel)
			for i in 3:
				draw_line(Vector2(6 + i * 9, -30), Vector2(-16 + i * 9, 34), Color(0.95, 0.15, 0.15, 0.85), 4.0)
		"poison":
			var drop := PackedVector2Array()
			for i in 20:
				var t := TAU * i / 20.0
				drop.append(Vector2(cos(t) * 20, sin(t) * 20 + 8) if sin(t) > -0.2 else Vector2(cos(t) * 20 * (1.0 + sin(t)) * 1.2, sin(t) * 40 + 8))
			draw_colored_polygon(drop, Color(0.4, 0.9, 0.25))
			draw_circle(Vector2(-6, 10), 5, Color(0.8, 1.0, 0.7))
			_blade(Vector2(10, -16), -PI / 5, 34, steel)
		"wake":
			var strip := PackedVector2Array([Vector2(-38, 4), Vector2(30, -22), Vector2(38, -6), Vector2(-30, 20)])
			draw_colored_polygon(strip, Color(0.25, 0.18, 0.14))
			strip.append(strip[0])
			draw_polyline(strip, Color(0.05, 0.05, 0.05), 2.0)
			for i in 6:
				for j in 2:
					var p := Vector2(-28 + i * 11, 8 - i * 4.2 + j * 9 - 6)
					draw_colored_polygon(PackedVector2Array([p + Vector2(-3, 0), p + Vector2(3, 0), p + Vector2(0, -10)]), steel)
		"grenade":
			for i in 8:
				var a := TAU * i / 8.0
				_blade(Vector2.from_angle(a) * 8, a, 30, steel)
			draw_circle(Vector2.ZERO, 15, Color(0.05, 0.05, 0.05))
			draw_circle(Vector2.ZERO, 12, Color(0.38, 0.36, 0.34))
			draw_circle(Vector2(-4, -4), 4, Color(0.7, 0.68, 0.65))
		"fan":
			for i in 5:
				_blade(Vector2(0, 18), -PI / 2 + (i - 2) * 0.38, 56, steel)
		"step":
			draw_arc(Vector2.ZERO, 26, 0.5, 5.2, 30, col.lightened(0.3), 6.0)
			_star(Vector2(22, -14), 12, col.lightened(0.5))
		"smoke":
			_cloud(Vector2(0, 4), 1.1, Color(0.6, 0.6, 0.65))
			_cloud(Vector2(4, -2), 0.7, Color(0.8, 0.8, 0.85))
		"blur":
			# Three hooded figures sliding apart, the middle one solid
			for i in [-2, 2, -1, 1, 0]:
				var c := Color(col.lightened(0.25), 1.0 if i == 0 else 0.45 if absi(i) == 1 else 0.22)
				var o := Vector2(i * 13, 4)
				draw_colored_polygon(PackedVector2Array([o + Vector2(0, -20), o + Vector2(13, -6), o + Vector2(18, 34), o + Vector2(-18, 34), o + Vector2(-13, -6)]), c)
				draw_circle(o + Vector2(0, -20), 14, c)
			draw_circle(Vector2(0, -15), 9, Color(0.03, 0.04, 0.08))
			draw_circle(Vector2(-4, -16), 2, Color(0.9, 0.95, 1.0))
			draw_circle(Vector2(4, -16), 2, Color(0.9, 0.95, 1.0))
		"cloak":
			var hood := PackedVector2Array([Vector2(0, -40), Vector2(30, -10), Vector2(36, 40), Vector2(-36, 40), Vector2(-30, -10)])
			draw_colored_polygon(hood, Color(0.18, 0.18, 0.3))
			draw_circle(Vector2(0, -2), 18, Color(0.02, 0.02, 0.05))
			draw_circle(Vector2(-7, -4), 3, Color(0.7, 0.8, 1.0))
			draw_circle(Vector2(7, -4), 3, Color(0.7, 0.8, 1.0))
		"nova":
			for i in 12:
				var a := TAU * i / 12.0
				draw_line(Vector2.from_angle(a) * 10, Vector2.from_angle(a) * 42, Color(1.0, 0.6, 0.15), 5.0)
			draw_circle(Vector2.ZERO, 14, Color(1.0, 0.9, 0.45))
		"bomb":
			draw_circle(Vector2(-4, 8), 26, Color(0.15, 0.13, 0.12))
			draw_circle(Vector2(-12, 0), 7, Color(1, 1, 1, 0.25))
			draw_line(Vector2(12, -12), Vector2(24, -30), Color(0.6, 0.5, 0.35), 4.0)
			_star(Vector2(26, -33), 10, Color(1.0, 0.8, 0.3))
		"blade_storm":
			for i in 6:
				var a := TAU * i / 6.0
				_blade(Vector2.from_angle(a) * (14 + i * 3), a + PI / 2 + 0.4, 34, steel)
			draw_arc(Vector2.ZERO, 38, 0, 4.5, 30, Color(GOLD, 0.7), 3.0)
		"assassinate":
			draw_arc(Vector2.ZERO, 30, 0, TAU, 40, Color(0.95, 0.2, 0.2), 4.0)
			for a in [0.0, PI / 2, PI, PI * 1.5]:
				draw_line(Vector2.from_angle(a) * 20, Vector2.from_angle(a) * 42, Color(0.95, 0.2, 0.2), 4.0)
			_blade(Vector2(-2, 6), -PI / 2, 50, steel)
		"nightfall":
			draw_circle(Vector2(4, -4), 28, Color(0.9, 0.9, 0.75))
			draw_circle(Vector2(16, -12), 26, col.darkened(0.82))
			_star(Vector2(-26, 26), 8, Color(0.9, 0.9, 1.0))
			_star(Vector2(28, 30), 6, Color(0.9, 0.9, 1.0))
		"toxic_cloud":
			_cloud(Vector2(0, 2), 1.15, Color(0.3, 0.7, 0.2))
			_cloud(Vector2(2, -2), 0.65, Color(0.6, 0.95, 0.4))
		"dagger_rain":
			for i in 5:
				_blade(Vector2(-34 + i * 17, -10 + (i % 2) * 22), PI / 2, 34, steel)
		"frenzy":
			for i in 3:
				var o := Vector2(-16 + i * 16, 0)
				draw_line(o + Vector2(12, -36), o + Vector2(-10, 36), Color(1.0, 0.25, 0.2), 6.0)
		"oil":
			draw_rect(Rect2(-18, -10, 36, 42), Color(0.55, 0.35, 0.15))
			draw_rect(Rect2(-8, -26, 16, 16), Color(0.45, 0.3, 0.12))
			draw_rect(Rect2(-12, 2, 24, 20), Color(0.95, 0.7, 0.2))
		"lens":
			draw_circle(Vector2(-6, -6), 26, Color(0.7, 0.85, 1.0, 0.5))
			draw_arc(Vector2(-6, -6), 26, 0, TAU, 40, GOLD, 5.0)
			draw_line(Vector2(12, 12), Vector2(36, 36), Color(0.4, 0.25, 0.12), 8.0)
			draw_arc(Vector2(-6, -6), 16, 3.6, 4.6, 10, Color(1, 1, 1, 0.8), 3.0)
		"wick":
			draw_rect(Rect2(-12, -6, 24, 42), Color(0.92, 0.88, 0.75))
			draw_line(Vector2(0, -6), Vector2(0, -14), Color(0.15, 0.1, 0.05), 3.0)
			_flame(Vector2(0, -16), 0.7)
		"pouch":
			draw_circle(Vector2(0, 10), 26, Color(0.55, 0.38, 0.22))
			draw_rect(Rect2(-12, -24, 24, 14), Color(0.5, 0.34, 0.2))
			draw_line(Vector2(-14, -12), Vector2(14, -12), Color(0.85, 0.7, 0.3), 4.0)
			_flame(Vector2(0, 14), 0.6)
		"boots":
			var boot := PackedVector2Array([Vector2(-14, -36), Vector2(8, -36), Vector2(8, 14), Vector2(34, 22), Vector2(34, 36), Vector2(-14, 36)])
			draw_colored_polygon(boot, Color(0.4, 0.3, 0.22))
			draw_line(Vector2(-14, 30), Vector2(34, 30), Color(0.2, 0.15, 0.1), 4.0)
		"stew":
			for i in 3:
				draw_arc(Vector2(-14 + i * 14, -22), 6, PI / 2, PI * 1.5, 8, Color(1, 1, 1, 0.5), 2.5)
			draw_arc(Vector2(0, 0), 32, 0.0, PI, 24, Color(0.6, 0.4, 0.25), 12.0)
			draw_rect(Rect2(-32, -4, 64, 8), Color(0.75, 0.45, 0.2))
		"charm":
			draw_arc(Vector2(0, -30), 14, 0.3, PI - 0.3, 12, GOLD, 3.0)
			var gem := PackedVector2Array([Vector2(0, -14), Vector2(22, 8), Vector2(0, 36), Vector2(-22, 8)])
			draw_colored_polygon(gem, Color(0.3, 0.75, 0.85))
			draw_polyline(gem + PackedVector2Array([gem[0]]), GOLD, 3.0)
		"flint":
			draw_colored_polygon(PackedVector2Array([Vector2(-36, 20), Vector2(-14, 0), Vector2(4, 24), Vector2(-18, 36)]), Color(0.45, 0.45, 0.5))
			draw_rect(Rect2(8, -30, 12, 44), Color(0.6, 0.6, 0.65))
			for i in 5:
				draw_line(Vector2(0, 0), Vector2.from_angle(-PI / 2 - 0.9 + i * 0.4) * 22, Color(1.0, 0.8, 0.3), 2.5)
		"lantern":
			draw_rect(Rect2(-18, -22, 36, 48), Color(0.25, 0.2, 0.15))
			draw_rect(Rect2(-12, -16, 24, 36), Color(1.0, 0.8, 0.35))
			draw_arc(Vector2(0, -26), 12, PI, TAU, 12, Color(0.4, 0.35, 0.3), 3.0)
			_flame(Vector2(0, 6), 0.45)
		"armor":
			# A chest plate
			var plate := PackedVector2Array([Vector2(-30, -26), Vector2(-12, -32), Vector2(0, -24), Vector2(12, -32), Vector2(30, -26),
				Vector2(26, 6), Vector2(16, 34), Vector2(-16, 34), Vector2(-26, 6)])
			draw_colored_polygon(plate, Color(0.55, 0.52, 0.5))
			draw_polyline(plate + PackedVector2Array([plate[0]]), Color(0.3, 0.28, 0.27), 3.0)
			draw_line(Vector2(0, -20), Vector2(0, 30), Color(0.38, 0.36, 0.35), 3.0)
			draw_line(Vector2(-22, 2), Vector2(22, 2), Color(0.38, 0.36, 0.35), 3.0)
		"timestone":
			# A glowing gem with a clock hand
			var gem2 := PackedVector2Array([Vector2(0, -34), Vector2(28, -8), Vector2(18, 30), Vector2(-18, 30), Vector2(-28, -8)])
			draw_colored_polygon(gem2, Color(0.3, 0.6, 0.85))
			draw_polyline(gem2 + PackedVector2Array([gem2[0]]), Color(0.75, 0.9, 1.0), 3.0)
			draw_arc(Vector2(0, 2), 14, 0, TAU, 24, Color(0.9, 0.97, 1.0), 2.5)
			draw_line(Vector2(0, 2), Vector2(0, -8), Color(0.9, 0.97, 1.0), 2.5)
			draw_line(Vector2(0, 2), Vector2(8, 6), Color(0.9, 0.97, 1.0), 2.5)
		"shimmer":
			# A hooded cloak, half faded, with a shimmer down its edge
			var cloak := PackedVector2Array([Vector2(0, -34), Vector2(16, -20), Vector2(24, 32), Vector2(-24, 32), Vector2(-16, -20)])
			draw_colored_polygon(cloak, Color(0.45, 0.5, 0.75, 0.75))
			draw_colored_polygon(PackedVector2Array([Vector2(0, -26), Vector2(9, -16), Vector2(0, -8), Vector2(-9, -16)]), Color(0.08, 0.08, 0.14))
			for i in 4:
				_star(Vector2(14 - i * 3, -10 + i * 12), 4.0, Color(0.85, 0.95, 1.0, 0.9))
		"pitch":
			# A clay pot of pitch with flame on top
			draw_colored_polygon(PackedVector2Array([Vector2(-22, -2), Vector2(22, -2), Vector2(16, 32), Vector2(-16, 32)]), Color(0.45, 0.28, 0.18))
			draw_rect(Rect2(-24, -6, 48, 6), Color(0.2, 0.14, 0.1))
			_flame(Vector2(0, -8), 1.1)
		"mirror":
			# Two hand mirrors side by side
			for sx in [-14, 14]:
				draw_line(Vector2(sx, 8), Vector2(sx, 34), Color(0.55, 0.45, 0.35), 5.0)
				draw_circle(Vector2(sx, -8), 15, Color(0.75, 0.6, 0.35))
				draw_circle(Vector2(sx, -8), 11, Color(0.75, 0.9, 1.0))
		"amp":
			# A lens sending out widening rings
			for i in 3:
				draw_arc(Vector2(6, 0), 18.0 + i * 9.0, -0.7, 0.7, 12, Color(0.85, 0.7, 1.0, 0.9 - i * 0.25), 3.0)
			draw_circle(Vector2(-14, 0), 16, Color(0.65, 0.5, 0.9, 0.7))
			draw_arc(Vector2(-14, 0), 16, 0, TAU, 24, GOLD, 4.0)
			draw_line(Vector2(-26, 12), Vector2(-38, 30), Color(0.4, 0.25, 0.12), 6.0)
		"whetstone":
			draw_rect(Rect2(-36, 12, 72, 22), Color(0.5, 0.5, 0.55))
			_blade(Vector2(-14, 4), -PI / 6, 56, steel)
			_star(Vector2(10, 8), 8, Color(1, 1, 0.8))
		"restoke":
			_flame(Vector2(0, 12), 1.4)
		"heal":
			draw_circle(Vector2(-12, -6), 16, Color(0.9, 0.2, 0.25))
			draw_circle(Vector2(12, -6), 16, Color(0.9, 0.2, 0.25))
			draw_colored_polygon(PackedVector2Array([Vector2(-27, 0), Vector2(27, 0), Vector2(0, 32)]), Color(0.9, 0.2, 0.25))
		_:
			var l: String = def.get("abbr", "?")
			draw_string(ThemeDB.fallback_font, Vector2(-30, 10), l, HORIZONTAL_ALIGNMENT_CENTER, 60, 26, col.lightened(0.4))
