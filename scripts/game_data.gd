class_name GameData
extends RefCounted
## Tunable numbers and the definitions of every skill and item.
## Change values here to rebalance the game.

const WORLD_HALF := 2600.0          # world goes from -WORLD_HALF to +WORLD_HALF
const DARKNESS := Color(0.10, 0.09, 0.13)  # how dark the unlit world is (0 = pitch black)
const MAX_SKILL_SLOTS := 4
const MAX_ITEM_SLOTS := 6
const MAX_ENEMIES := 350

# Torch
const TORCH_MAX_FUEL := 100.0       # seconds of light at base burn rate
const TORCH_BASE_RADIUS := 300.0

# Darkness
const DARK_DPS := 5.0               # health lost per second in darkness...
const DARK_DPS_GROWTH := 0.5        # ...plus this much more for every second you stay there

# Fires
const WORLD_FIRE_COUNT := 13
const WORLD_FIRE_FUEL_MIN := 300.0  # seconds
const WORLD_FIRE_FUEL_MAX := 600.0
const PLACED_FIRE_FUEL := 75.0      # seconds, before Ember Pouch bonuses
const WORLD_ITEM_COUNT := 6         # items lying in the dark at the start
const FIRE_KIT_DROP_CHANCE := 0.01  # chance per monster killed (the only way to get fire kits)

# Skills: active abilities that fire automatically. "desc" lists what each level gives.
const SKILLS := {
	"dagger": {
		"name": "Thrown Daggers", "abbr": "DGR", "max": 5, "color": Color(0.75, 0.78, 0.85),
		"desc": [
			"Hurl a dagger at the nearest monster.",
			"+4 damage and throw faster.",
			"Throw an extra dagger.",
			"Daggers pierce one more monster.",
			"Another dagger and +4 damage.",
		],
	},
	"orbit": {
		"name": "Shadow Blades", "abbr": "BLD", "max": 5, "color": Color(0.55, 0.45, 0.75),
		"desc": [
			"Two blades of shadow circle you, cutting what they touch.",
			"+1 blade, +3 damage.",
			"+1 blade, +3 damage, wider circle.",
			"+1 blade, +3 damage, spin faster.",
			"+1 blade, +3 damage.",
		],
	},
	"nova": {
		"name": "Ember Nova", "abbr": "NOV", "max": 5, "color": Color(1.0, 0.55, 0.2),
		"desc": [
			"Every few seconds a ring of embers bursts from you, lighting the dark.",
			"Bigger, stronger and more often.",
			"Bigger, stronger and more often.",
			"Bigger, stronger and more often.",
			"Bigger, stronger and more often.",
		],
	},
	"bomb": {
		"name": "Firebomb", "abbr": "BMB", "max": 5, "color": Color(0.95, 0.35, 0.15),
		"desc": [
			"Lob a flask of oil. It explodes and leaves a burning, glowing patch.",
			"+8 damage, burns longer.",
			"+8 damage, burns longer.",
			"+8 damage, burns longer.",
			"+8 damage, burns longer.",
		],
	},
}

# Items: passive upgrades. You can hold 6 different items.
const ITEMS := {
	"oil": {
		"name": "Whale Oil Flask", "abbr": "OIL", "max": 3, "color": Color(0.85, 0.7, 0.35),
		"desc": ["Your torch burns 20% slower.", "Torch burns another 20% slower.", "Torch burns another 20% slower."],
	},
	"lens": {
		"name": "Polished Reflector", "abbr": "LNS", "max": 3, "color": Color(0.9, 0.9, 0.7),
		"desc": ["Your torch light reaches 20% further.", "Torch light +20% further.", "Torch light +20% further."],
	},
	"wick": {
		"name": "Brimstone Wick", "abbr": "WCK", "max": 3, "color": Color(1.0, 0.4, 0.2),
		"desc": ["Monsters close to your torch burn (6 damage/sec).", "Torch burn 12 damage/sec.", "Torch burn 20 damage/sec."],
	},
	"pouch": {
		"name": "Ember Pouch", "abbr": "PCH", "max": 3, "color": Color(0.8, 0.45, 0.3),
		"desc": ["Fires you place last 40% longer.", "Placed fires last another 40% longer.", "Placed fires last another 40% longer."],
	},
	"boots": {
		"name": "Quiet Boots", "abbr": "BTS", "max": 3, "color": Color(0.55, 0.45, 0.35),
		"desc": ["Move 12% faster.", "Move another 12% faster.", "Move another 12% faster."],
	},
	"stew": {
		"name": "Hearty Stew", "abbr": "STW", "max": 3, "color": Color(0.75, 0.4, 0.35),
		"desc": ["+25 max health, regenerate 0.5/sec while in light.", "+25 max health, more regen.", "+25 max health, more regen."],
	},
	"charm": {
		"name": "Lodestone Charm", "abbr": "CHM", "max": 3, "color": Color(0.5, 0.65, 0.8),
		"desc": ["Pick things up from 40% further away.", "Pickup range +40%.", "Pickup range +40%."],
	},
}

static var _light_tex: Texture2D


## A soft round light texture shared by every light in the game.
static func light_texture() -> Texture2D:
	if _light_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 256
		t.height = 256
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_light_tex = t
	return _light_tex


## Makes a PointLight2D whose light reaches `radius` pixels.
static func make_light(radius: float, color: Color, energy: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.texture = light_texture()
	l.texture_scale = radius / 128.0
	l.color = color
	l.energy = energy
	return l
