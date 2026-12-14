class_name MapLayout
extends RefCounted
## The shape of the world, traced from the design drawing (docs/map_layout.png).
##
## Everything here is in the drawing's pixel coordinates; MapLayout turns it
## into world coordinates: (pixel - ORIGIN) * SCALE. ORIGIN is the star on the
## drawing, where the run starts. To change the map, edit the points below.
##
## OUTLINE: the edge of the walkable land (thick forest outside it).
## OBSTACLES: areas nobody can walk through. "grove" = dense trees,
## "rocks" = boulder piles, "fountain" = a round stone fountain.

## World pixels per drawing pixel. 7.02 = 30% bigger than the original 5.4.
const SCALE := 7.02
const ORIGIN := Vector2(530, 490)

const OUTLINE := [
	Vector2(112, 55), Vector2(385, 55), Vector2(387, 88), Vector2(762, 88), Vector2(762, 57),
	Vector2(1013, 57), Vector2(1013, 418), Vector2(757, 418), Vector2(757, 566), Vector2(1015, 566),
	Vector2(1013, 950), Vector2(62, 950), Vector2(55, 655), Vector2(115, 657),
]

const OBSTACLES := [
	{"kind": "grove", "rect": Rect2(175, 97, 39, 80)},
	{"kind": "rocks", "rect": Rect2(806, 136, 62, 35)},
	{"kind": "fountain", "center": Vector2(452, 278), "radius": 71.0},
	{"kind": "grove", "rect": Rect2(229, 433, 68, 354)},   # the L: upright part
	{"kind": "grove", "rect": Rect2(297, 667, 80, 120)},   # the L: foot
	{"kind": "rocks", "rect": Rect2(660, 668, 133, 79)},
	{"kind": "grove", "rect": Rect2(113, 781, 41, 73)},
]

static var _outline := PackedVector2Array()
static var _obstacles: Array = []
static var _bounds := Rect2()


static func _w(p: Vector2) -> Vector2:
	return (p - ORIGIN) * SCALE


static func _build() -> void:
	if not _outline.is_empty():
		return
	for p in OUTLINE:
		_outline.append(_w(p))
	_bounds = Rect2(_outline[0], Vector2.ZERO)
	for p in _outline:
		_bounds = _bounds.expand(p)
	for o in OBSTACLES:
		var d: Dictionary = o.duplicate()
		if o.has("rect"):
			var r: Rect2 = o["rect"]
			d["rect"] = Rect2(_w(r.position), r.size * SCALE)
		else:
			d["center"] = _w(o["center"])
			d["radius"] = o["radius"] * SCALE
		_obstacles.append(d)


## The walkable land's edge, in world coordinates.
static func outline() -> PackedVector2Array:
	_build()
	return _outline


static func obstacles() -> Array:
	_build()
	return _obstacles


## A box around the whole walkable land.
static func bounds() -> Rect2:
	_build()
	return _bounds


static func random_point(rng: RandomNumberGenerator) -> Vector2:
	var b := bounds()
	return Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))


## True if a circle of `margin` at p is fully on open, walkable ground.
static func is_open(p: Vector2, margin := 0.0) -> bool:
	_build()
	if not Geometry2D.is_point_in_polygon(p, _outline):
		return false
	if margin > 0.0 and _edge_dist(p) < margin:
		return false
	for o in _obstacles:
		if o.has("rect"):
			if (o["rect"] as Rect2).grow(margin).has_point(p):
				return false
		elif p.distance_to(o["center"]) < o["radius"] + margin:
			return false
	return true


static func _closest_on_edge(p: Vector2) -> Vector2:
	var best := _outline[0]
	var best_d := INF
	var n := _outline.size()
	for i in n:
		var c := Geometry2D.get_closest_point_to_segment(p, _outline[i], _outline[(i + 1) % n])
		var d := p.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best


static func _edge_dist(p: Vector2) -> float:
	return p.distance_to(_closest_on_edge(p))


## Moves a circle of radius r at p to the nearest spot where it doesn't
## overlap an obstacle or the forest edge. Sliding along walls comes from this.
static func resolve(p: Vector2, r: float) -> Vector2:
	_build()
	for pass_i in 2:
		for o in _obstacles:
			if o.has("rect"):
				var rect: Rect2 = o["rect"]
				var c := p.clamp(rect.position, rect.end)
				if c == p:
					# Inside the box: push out through the nearest side
					var dl := p.x - rect.position.x
					var dr := rect.end.x - p.x
					var dt := p.y - rect.position.y
					var db := rect.end.y - p.y
					var m := minf(minf(dl, dr), minf(dt, db))
					if m == dl: p.x = rect.position.x - r
					elif m == dr: p.x = rect.end.x + r
					elif m == dt: p.y = rect.position.y - r
					else: p.y = rect.end.y + r
				elif p.distance_squared_to(c) < r * r:
					p = c + (p - c).normalized() * r
			else:
				var ctr: Vector2 = o["center"]
				var rad: float = o["radius"] + r
				var d := p.distance_to(ctr)
				if d < rad:
					p = ctr + ((p - ctr) / d if d > 0.01 else Vector2.RIGHT) * rad
		var e := _closest_on_edge(p)
		var inside := Geometry2D.is_point_in_polygon(p, _outline)
		if not inside:
			var into := e - p
			p = e + into.normalized() * r if into.length() > 0.01 else e
		elif p.distance_to(e) < r:
			p = e + (p - e).normalized() * r
	return p


## True if a circle of radius `margin` can travel in a straight line from a
## to b without touching anything blocked (used to decide whether a monster
## can charge straight at you or has to path round).
static func segment_clear(a: Vector2, b: Vector2, margin := 0.0) -> bool:
	_build()
	var n := _outline.size()
	for i in n:
		if Geometry2D.segment_intersects_segment(a, b, _outline[i], _outline[(i + 1) % n]) != null:
			return false
	for o in _obstacles:
		if o.has("rect"):
			var r: Rect2 = (o["rect"] as Rect2).grow(margin)
			if r.has_point(a) or r.has_point(b):
				return false
			var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
			for k in 4:
				if Geometry2D.segment_intersects_segment(a, b, c[k], c[(k + 1) % 4]) != null:
					return false
		else:
			var ctr: Vector2 = o["center"]
			if ctr.distance_to(Geometry2D.get_closest_point_to_segment(ctr, a, b)) < o["radius"] + margin:
				return false
	return true
