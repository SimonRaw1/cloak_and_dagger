class_name Upgrades
extends RefCounted
## Upgrade cards: rolls a card with a rarity for a spell or item, applies it,
## and describes it. The upgrade types are explained in game_data.gd.
##
## How rarity builds a card:
##   Percent upgrades (e.g. Damage 4-8%)
##     Common     rolls the range
##     Uncommon   x1.5
##     Rare       x2
##     Epic       Rare, plus a Common or Uncommon of another upgrade
##     Legendary  Rare on two different upgrades
##   Count upgrades (e.g. +1 blade)
##     Common     +1
##     Uncommon   +2
##     Rare       +1 and an Uncommon of another, or +2 and a Common of another
##     Epic       +2 and an Uncommon of another
##     Legendary  +3 and a Common of another
##   A card never adds more than an upgrade's "cap" (Targets, Darts and
##   Daggers are capped at +2): a capped Legendary is +2 and a Rare of another.
##   "Unlock" upgrades are always a Common card the first time.
##   "Legendary" upgrades only come on Legendary cards, once each.

const COMMON := 0
const UNCOMMON := 1
const RARE := 2
const EPIC := 3
const LEGENDARY := 4


## A fresh spell or item: its numbers start at the definition's "base".
static func new_state(def: Dictionary) -> Dictionary:
	return {"v": def["base"].duplicate(), "cards": 0, "unlocked": {}, "taken": {}}


## Chest luck (Areas tab): each rarity step up gets luck^step times its normal
## weight. 1 = the normal chances. Set while building a chest's cards.
static var luck := 1.0


static func roll_rarity(rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for i in GameData.RARITIES.size():
		total += GameData.RARITIES[i]["weight"] * pow(luck, i)
	var x := rng.randf() * total
	for i in GameData.RARITIES.size():
		x -= GameData.RARITIES[i]["weight"] * pow(luck, i)
		if x <= 0.0:
			return i
	return 0


## Upgrades that can go on a normal card now. With `others_only`, locked
## unlock-upgrades are left out (they can't ride along as a second upgrade).
## Move speed upgrades ("move": true) stop coming up once true: set by main
## when your move speed has reached the cap (GameData.MAX_SPEED_BONUS).
static var speed_capped := false


static func _normal(def: Dictionary, state: Dictionary, others_only: bool) -> Array:
	var out := []
	for a in def["upgrades"]:
		if a["type"] == "legendary":
			continue
		if speed_capped and a.get("move", false):
			continue
		if a["type"] == "once" and (others_only or state["taken"].has(a["id"])):
			continue
		if a["type"] == "unlock" and others_only and not state["unlocked"].has(a["id"]):
			continue
		out.append(a)
	return out


static func _legendaries(def: Dictionary, state: Dictionary) -> Array:
	var out := []
	for a in def["upgrades"]:
		if a["type"] == "legendary" and not state["taken"].has(a["id"]):
			out.append(a)
	return out


## Rolls one upgrade card. Returns {} if this spell or item has nothing to upgrade.
static func make_card(def: Dictionary, state: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var rarity := roll_rarity(rng)
	var legends := _legendaries(def, state)
	var pool := _normal(def, state, false)
	if not legends.is_empty() and (pool.is_empty() or (rarity == LEGENDARY and rng.randf() < 0.5)):
		var la: Dictionary = legends[rng.randi() % legends.size()]
		return {"rarity": LEGENDARY, "parts": [{"attr": la, "kind": "legendary", "amount": la["value"]}]}
	if pool.is_empty():
		return {}
	var a: Dictionary = pool[rng.randi() % pool.size()]
	if a["type"] == "unlock" and not state["unlocked"].has(a["id"]):
		return {"rarity": COMMON, "parts": [{"attr": a, "kind": "unlock", "amount": a["unlock"]}]}
	# A one-time card (any rarity can roll it; it's the same either way)
	if a["type"] == "once":
		return {"rarity": rarity, "parts": [{"attr": a, "kind": "once", "amount": a["value"]}]}

	var others := []
	for o in _normal(def, state, true):
		if o["id"] != a["id"]:
			others.append(o)
	var parts := []
	if a["type"] == "count":
		var cap: int = a.get("cap", 99)
		match rarity:
			COMMON:
				parts = [_count(a, 1, rng)]
			UNCOMMON:
				parts = [_count(a, 2, rng)]
			RARE:
				if rng.randf() < 0.5:
					parts = [_count(a, 1, rng), _other(others, UNCOMMON, rng)]
				else:
					parts = [_count(a, 2, rng), _other(others, COMMON, rng)]
			EPIC:
				parts = [_count(a, 2, rng), _other(others, UNCOMMON, rng)]
			LEGENDARY:
				if cap >= 3:
					parts = [_count(a, 3, rng), _other(others, COMMON, rng)]
				else:
					parts = [_count(a, 2, rng), _other(others, RARE, rng)]
	else:
		match rarity:
			COMMON, UNCOMMON, RARE:
				parts = [_pct(a, rarity, rng)]
			EPIC:
				parts = [_pct(a, RARE, rng), _other(others, COMMON if rng.randf() < 0.5 else UNCOMMON, rng)]
			LEGENDARY:
				parts = [_pct(a, RARE, rng), _other(others, RARE, rng)]
	# No other upgrade to pair with: the main one gets the extra instead
	var out := []
	for p in parts:
		if p.is_empty():
			var extra := _tier(a, RARE, rng)
			out[0]["amount"] += extra["amount"]
		else:
			out.append(p)
	for p in out:
		if p["kind"] == "count":
			p["amount"] = mini(int(p["amount"]), int(p["attr"].get("cap", 99)))
	return {"rarity": rarity, "parts": out}


## A count upgrade at step n (1 = Common, 2 = Uncommon, 3 = more). Counts
## with "lo"/"hi" roll that range at Common and "ulo"/"uhi" at Uncommon
## (Fan of Knives: 2-3 knives, then 4-5); step 3 adds a Common roll on top.
## Counts without a range give n.
static func _count(a: Dictionary, n: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var amt := n
	if a.has("lo") and rng != null:
		match n:
			1:
				amt = rng.randi_range(int(a["lo"]), int(a["hi"]))
			2:
				amt = rng.randi_range(int(a.get("ulo", a["lo"])), int(a.get("uhi", a["hi"])))
			_:
				amt = rng.randi_range(int(a.get("ulo", a["lo"])), int(a.get("uhi", a["hi"]))) + rng.randi_range(int(a["lo"]), int(a["hi"]))
	return {"attr": a, "kind": "count", "amount": mini(amt, int(a.get("cap", 99)))}


static func _pct(a: Dictionary, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	# "unit": "s" upgrades roll plain seconds; the rest roll percents
	var per := 1.0 if a.get("unit", "") == "s" else 100.0
	var amt: float = rng.randf_range(float(a["lo"]), float(a["hi"])) / per * float(GameData.PCT_MULT[tier])
	return {"attr": a, "kind": "pct", "amount": amt}


## An upgrade at a tier (Common, Uncommon or Rare), whatever its type.
static func _tier(a: Dictionary, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	if a["type"] == "count":
		return _count(a, 1 if tier == COMMON else 2, rng)
	return _pct(a, tier, rng)


static func _other(others: Array, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	if others.is_empty():
		return {}
	return _tier(others[rng.randi() % others.size()], tier, rng)


## Applies a card to a spell or item. Returns the parts so the caller can
## handle one-off effects (like Flint and Steel handing out fire kits).
static func apply(state: Dictionary, card: Dictionary) -> Array:
	var v: Dictionary = state["v"]
	for p in card["parts"]:
		var a: Dictionary = p["attr"]
		var stat: String = a["stat"]
		match p["kind"]:
			"count":
				v[stat] = v.get(stat, 0) + int(p["amount"])
			"unlock":
				v[stat] = p["amount"]
				state["unlocked"][a["id"]] = true
			"legendary", "once":
				v[stat] = p["amount"]
				state["taken"][a["id"]] = true
			"pct":
				var amt: float = p["amount"]
				v[stat] = changed(a, float(v[stat]), amt)
	state["cards"] += 1
	return card["parts"]


## A stat's value after a percent upgrade of `amt` (0.08 = 8%).
static func changed(a: Dictionary, now: float, amt: float) -> float:
	match a.get("op", "mul"):
		"less":
			return now * (1.0 - amt)
		"faster":  # a cooldown or time that gets amt faster
			return now / (1.0 + amt)
		"add":  # percentage points
			return now + amt
		"sub":
			return now - amt
	return now * (1.0 + amt)


static func _sign(a: Dictionary) -> String:
	return a.get("sign", "-" if a.get("op", "mul") in ["less", "sub"] else "+")


## How a "show" stat reads as a percent, so cards can show old -> new.
static func shown(a: Dictionary, v: float) -> float:
	var cs: Dictionary = GameData.CLASSES[GameData.selected_class]["stats"]
	match a.get("show", ""):
		"bonus":  # a speed multiplier: 1.1 = 10% faster
			return (v - 1.0) * 100.0
		"crit_chance":
			return float(cs.get("crit_chance", 0.0)) + v * 100.0
		"crit_damage":
			return float(cs.get("crit_damage", 150.0)) + v * 100.0
		"armour":
			return float(cs.get("armour", 0.0)) + v * 100.0
	return v * 100.0


static func _num(x: float) -> String:
	return ("%.1f" % x) if absf(x) < 10.0 and not is_equal_approx(x, roundf(x)) else ("%d" % roundi(x))


## " (10% -> 15%)" for upgrades that add percentage points, or "".
static func before_after(p: Dictionary, state: Dictionary) -> String:
	var a: Dictionary = p["attr"]
	if p["kind"] != "pct" or not a.has("show") or state.is_empty():
		return ""
	var now := float(state["v"].get(a["stat"], 0.0))
	var after := changed(a, now, p["amount"])
	var unit := "% fuel" if a["show"] == "fuel" else "%"
	return " (%s%s \u2192 %s%s)" % [_num(shown(a, now)), "%", _num(shown(a, after)), unit]


static func part_text(p: Dictionary) -> String:
	var a: Dictionary = p["attr"]
	match p["kind"]:
		"count":
			return "%s +%d" % [a["name"], int(p["amount"])]
		"unlock", "once":
			return "NEW: " + a["text"]
		"legendary":
			return a["name"] + ": " + a["text"]
	if a.get("unit", "") == "s":
		return "%s +%s s" % [a["name"], _num(float(p["amount"]))]
	var pct: float = p["amount"] * 100.0
	return "%s %s%s%%" % [a["name"], _sign(a), _num(pct)]


## One part of a card as BBCode for the level-up card: the number in green,
## then what it improves ("+12% damage").
static func part_bbcode(p: Dictionary, state := {}) -> String:
	var a: Dictionary = p["attr"]
	const G := "[color=#5ef25e]%s[/color] %s"
	match p["kind"]:
		"count":
			return G % ["+%d" % int(p["amount"]), str(a["name"]).to_lower()]
		"unlock", "once":
			return G % ["New:", a["text"]]
		"legendary":
			return "[color=#ff9a1f]%s:[/color] %s" % [a["name"], a["text"]]
	if a.get("unit", "") == "s":
		return G % ["+%s s" % _num(float(p["amount"])), str(a["name"]).to_lower()]
	var pct: float = p["amount"] * 100.0
	var num := "%s%s%%" % [_sign(a), _num(pct)]
	var extra := before_after(p, state)
	if extra != "":
		extra = "[color=#c8bfa8]%s[/color]" % extra
	return G % [num, str(a["name"]).to_lower()] + extra


static func card_text(card: Dictionary) -> String:
	var lines := []
	for p in card["parts"]:
		lines.append(part_text(p))
	return "\n".join(lines)
