class_name GameData
extends RefCounted
## Tunable numbers and the definitions of every class, spell and item.
## Change values here to rebalance the game.

const DARKNESS := Color(0.10, 0.09, 0.13)  # how dark the unlit world is (0 = pitch black)
const MAX_SKILL_SLOTS := 5         # spells; the Ultimate has its own 6th slot
## The last spell slot only takes spells of these types (each spell's "type").
## Once it's taken, more of them can go in the normal slots like any other.
const UTILITY_TYPES := ["Defence", "Movement", "Utility"]
const MAX_ITEM_SLOTS := 5          # Second Satchel (crafting) adds a 6th
const MAX_ENEMIES := 350           # most alive at once; extra spawns wait their turn

# itch.io
## The game's itch.io page as "username/game-name" (from its address,
## username.itch.io/game-name). On the title menu an exported build asks
## itch which version was pushed last (tools/itch_push.ps1) and offers to
## quit so the itch app can update it. Empty: no check.
const ITCH_TARGET := ""


## This build's version (project.godot, application/config/version).
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


# Being hit
const HIT_SAFE_TIME := 0.25        # seconds after any hit before another monster can hit you
const SAME_MOB_HIT_GAP := 1.0      # seconds before the same monster can hit you again

# Levels
## XP to go from level L to L+1 (the Levelling tab of the design sheet):
## (XP_BASE + XP_PER_LEVEL * L + L ^ XP_CURVE) * XP_LEVEL_MULT, rounded down.
## Level 1 to 2 is XP_FIRST * XP_LEVEL_MULT instead.
const XP_FIRST := 5.0
const XP_BASE := 16.0
const XP_PER_LEVEL := 2.0
const XP_CURVE := 2.3
const XP_LEVEL_MULT := 2.0
## The level-up at this level offers 3 of your class's 6 ultimates instead of spells.
const ULT_LEARN_LEVEL := 6
## Level-ups at these levels offer 3 upgrade cards for your ultimate instead of spells.
const ULT_UPGRADE_LEVELS := [11, 16, 21, 25, 30]

# Player
## Fallback move speed before a class is applied. Each class's own speed is
## in CLASSES.
const PLAYER_BASE_SPEED := 165.0
## Move speed can never go more than this far above your class's base
## speed, whatever boots, crafted bonuses, Shadow Frenzy and so on add up to
## (0.6 = +60%). Faster than that, the map can't load ahead of you.
const MAX_SPEED_BONUS := 0.6
## Starting pickup range (px) for every class: 243 (it was 270, 10% shorter).
const BASE_PICKUP_RANGE := 243.0
## Item chests open when you come within this many px of them (they don't fly to you).
const CHEST_PICKUP_RANGE := 80.0
## Crafting components start sliding to you from this far (like XP gems);
## Lodestone Charm and Forager's Bag pickup range make it reach further.
const COMPONENT_PICKUP_RANGE := 90.0

# Monsters
## Monster health is set in Thrown Daggers hits at the start of a run
## (`hits` in Enemy.TYPES times the dagger's base damage).
## Every full minute adds health, faster the longer the run goes: 25% of
## their starting health a minute, 35% a minute from 6:00, 50% from 15:00 and
## 60% from 25:00 ([from minute, added each minute]). Bosses don't use this.
const MONSTER_GROWTH := [[1, 0.25], [6, 0.35], [15, 0.5], [25, 0.6]]
## Bosses get stronger with each one that comes instead, by more each time:
## the 2nd has 40% more health than the 1st, the 3rd 50% more than the 2nd,
## the 4th 60% more than the 3rd, and so on.
## Monster contact damage grows by a set 10% of its starting damage every full
## minute, however their health grows: a Bug's 4 is 4.4 at 1:00, 6 at 5:00
## and 16 at 30:00. (Monsters tab of the design sheet.)
const MONSTER_DAMAGE_PER_MINUTE := 0.10
## Bosses' hits grow with each one instead, by this share of their health
## growth: the 4th Horror has 3.36x the health and 2.53x the damage.
const BOSS_DAMAGE_SHARE := 0.65
# Boss mechanics (Mechanics tables on the Bosses tab of the design sheet).
# Damage is for the first one; later ones scale it like their contact damage.
const BOSS_MECHANICS := {
	"horror": {
		# 1. Shadow Cloak: a pool of shadow round the Horror. Other monsters in it
		# count as in the dark (light-only spells can't target them, even in
		# torch or campfire light) and move faster.
		"shadow_cloak": {"first": 15.0, "cooldown": 25.0, "duration": 4.0, "radius": 150.0, "speed_bonus": 0.10},
		# 2. Eye Beams: when you come within cast_range it stops and the beam's
		# path line shows for `tell` seconds (your chance to step off it). Then a
		# beam from all three eyes starts just in front of it, runs along the
		# line at run_speed (never further than max_range), then chases you at
		# chase_speed for the rest of the beam with no range limit, leaving a path
		# of purple flame. The first run out hits for hit_damage; once it's
		# chasing you it hits for chase_damage. Either way at most once a second.
		"eye_beams": {"cooldown": 20.0, "tell": 0.55, "duration": 6.0, "cast_range": 150.0, "max_range": 400.0,
			"hit_damage": 40.0, "chase_damage": 20.0, "flame_dps": 15.0, "flame_life": 3.0, "run_speed": 2400.0, "chase_speed": 142.0,
			"hit_radius": 16.0, "start_gap": 10.0, "overshoot": 60.0},
		# 3. Moonfall: as soon as the Eye Beams start chasing you, a moon starts
		# falling every `every` seconds on a random spot within `area` px of you.
		# A purple circle (radius px) shows where for `tell` seconds, then it
		# lands, hitting you for `damage` if you're still inside.
		"moonfall": {"cooldown": 20.0, "duration": 6.0, "every": 0.5, "tell": 1.2, "damage": 45.0,
			"radius": 40.0, "area": 250.0},
		# 4. Charge: every `cooldown` s, when you're within `distance` px and the
		# Eye Beams aren't firing, it rears back and scrapes the ground twice
		# (`windup` s, a red lane on the ground shows its path), then charges `distance` px
		# straight on at `speed`. Hit by it: `damage` and stunned for `stun` s.
		"charge": {"first": 10.0, "cooldown": 15.0, "windup": 0.5, "distance": 540.0, "speed": 800.0,
			"damage": 30.0, "stun": 1.0},
	},
}

# Boss growth (Bosses tab of the design sheet)
const BOSS_GROWTH_FROM := 2
const BOSS_GROWTH_FIRST := 0.4
const BOSS_GROWTH_STEP := 0.1


## Health multiplier for ordinary monsters `run_time` s into the run.
static func monster_damage_mult(run_time: float) -> float:
	return 1.0 + MONSTER_DAMAGE_PER_MINUTE * floorf(run_time / 60.0)


static func monster_hp_mult(run_time: float) -> float:
	var mult := 1.0
	for m in range(MONSTER_GROWTH[0][0], int(run_time / 60.0) + 1):
		var rate := 0.0
		for g in MONSTER_GROWTH:
			if m >= g[0]:
				rate = g[1]
		mult += rate
	return mult


## Health multiplier for the `n`th boss of its kind (1 = the first).
static func boss_hp_mult(n: int) -> float:
	var mult := 1.0
	for i in range(BOSS_GROWTH_FROM, n + 1):
		mult *= 1.0 + BOSS_GROWTH_FIRST + BOSS_GROWTH_STEP * (i - BOSS_GROWTH_FROM)
	return mult
## Wolves (hounds) run at this one fixed speed, slower than every class, so
## you can just outrun them but not get round them easily from in front.
const HOUND_SPEED := 158.0
## Spawning is a fixed schedule: the same monsters at the same times every
## run, however fast you kill. (The Spawning tab of the design sheet.)
##
## Steady spawns, one row per time window:
##   from / to: the window, in seconds (to = -1: forever after)
##   mobs: how many spawn together, every `every` seconds. A fraction
##        (6.67) carries over: the leftover part adds up across spawns, so
##        the mobs per minute come out exact
##   mix: percent of those mobs that are each monster (should add up to 100).
##        The mix is exact, not random: 60/40 means 6 of every 10, spread evenly.
const SPAWN_WINDOWS := [
	{"from": 0, "to": 30, "mobs": 5, "every": 5.0, "mix": {"crawler": 100}},
	{"from": 30, "to": 60, "mobs": 6, "every": 4.0, "mix": {"crawler": 65, "hound": 35}},
	{"from": 60, "to": 120, "mobs": 10, "every": 5.0, "mix": {"crawler": 65, "hound": 35}},
	{"from": 120, "to": 180, "mobs": 10, "every": 4.0, "mix": {"crawler": 65, "hound": 30, "brute": 5}},
	{"from": 180, "to": 240, "mobs": 6.67, "every": 5.0, "mix": {"crawler": 65, "hound": 25, "brute": 10}},
	{"from": 240, "to": 300, "mobs": 12.6, "every": 4.5, "mix": {"crawler": 60, "hound": 35, "brute": 5}},
	{"from": 300, "to": 360, "mobs": 14, "every": 4.0, "mix": {"crawler": 75, "hound": 25}},
	{"from": 360, "to": 420, "mobs": 14.4, "every": 4.5, "mix": {"crawler": 55, "hound": 30, "brute": 15}},
	{"from": 420, "to": 480, "mobs": 20, "every": 5.0, "mix": {"crawler": 85, "hound": 10, "brute": 5}},
	{"from": 480, "to": 540, "mobs": 16, "every": 4.0, "mix": {"crawler": 50, "hound": 20, "brute": 30}},
	{"from": 540, "to": 600, "mobs": 16, "every": 3.0, "mix": {"crawler": 65, "hound": 35}},
	{"from": 600, "to": 660, "mobs": 25, "every": 4.0, "mix": {"crawler": 60, "hound": 35, "brute": 5}},
	{"from": 660, "to": 720, "mobs": 24, "every": 3.0, "mix": {"crawler": 40, "hound": 35, "brute": 25}},
	{"from": 720, "to": 780, "mobs": 27, "every": 3.0, "mix": {"crawler": 75, "hound": 25}},
	{"from": 780, "to": 840, "mobs": 30, "every": 3.0, "mix": {"crawler": 50, "hound": 30, "brute": 20}},
	{"from": 840, "to": 900, "mobs": 34, "every": 3.0, "mix": {"crawler": 70, "hound": 25, "brute": 5}},
	{"from": 900, "to": 960, "mobs": 38, "every": 3.0, "mix": {"crawler": 35, "hound": 35, "brute": 30}},
	{"from": 960, "to": 1020, "mobs": 90, "every": 6.0, "mix": {"crawler": 85, "hound": 15}},
	{"from": 1020, "to": 1080, "mobs": 42, "every": 3.0, "mix": {"crawler": 40, "hound": 40, "brute": 20}},
	{"from": 1080, "to": 1140, "mobs": 46, "every": 3.0, "mix": {"crawler": 50, "hound": 40, "brute": 10}},
	{"from": 1140, "to": 1200, "mobs": 50, "every": 3.0, "mix": {"crawler": 55, "hound": 30, "brute": 15}},
	{"from": 1200, "to": 1260, "mobs": 54, "every": 3.0, "mix": {"crawler": 30, "hound": 35, "brute": 35}},
	{"from": 1260, "to": 1320, "mobs": 90, "every": 5.0, "mix": {"crawler": 60, "hound": 40}},
	{"from": 1320, "to": 1380, "mobs": 58, "every": 3.0, "mix": {"crawler": 30, "hound": 30, "brute": 40}},
	{"from": 1380, "to": 1440, "mobs": 62, "every": 3.0, "mix": {"crawler": 55, "hound": 40, "brute": 5}},
	{"from": 1440, "to": 1500, "mobs": 67, "every": 3.0, "mix": {"crawler": 50, "hound": 30, "brute": 20}},
	{"from": 1500, "to": 1560, "mobs": 72, "every": 3.0, "mix": {"crawler": 30, "hound": 25, "brute": 45}},
	{"from": 1560, "to": 1620, "mobs": 75, "every": 3.0, "mix": {"crawler": 45, "hound": 40, "brute": 15}},
	{"from": 1620, "to": 1680, "mobs": 78, "every": 3.0, "mix": {"crawler": 30, "hound": 25, "brute": 45}},
	{"from": 1680, "to": 1740, "mobs": 81, "every": 3.0, "mix": {"crawler": 55, "hound": 40, "brute": 5}},
	{"from": 1740, "to": 1800, "mobs": 84, "every": 3.0, "mix": {"crawler": 50, "hound": 25, "brute": 25}},
	{"from": 1800, "to": -1, "mobs": 87, "every": 3.0, "mix": {"crawler": 25, "hound": 25, "brute": 50}},
]
## Timed spawns: groups that arrive all at once at set times.
##   at: first time (seconds); every: repeat gap (0 = once);
##   mobs: how many of each monster; grow: extra per repeat; toast: message shown.
const FLY_TOAST := "A droning fills the dark... flies!"
## Bristle Fly speed (Enemy.TYPES "fly"): it drifts between FLY_SPEED_MIN and
## FLY_SPEED_MAX all the time, and every FLY_BURST_GAP [least, most] s it
## darts at FLY_BURST_SPEED for FLY_BURST_TIME s.
const FLY_SPEED_MIN := 120.0
const FLY_SPEED_MAX := 160.0
const FLY_BURST_SPEED := 180.0
const FLY_BURST_TIME := 1.5
const FLY_BURST_GAP := [2.0, 6.0]
const SPAWN_EVENTS := [
	{"name": "Bug swarm", "at": 60.0, "every": 120.0, "mobs": {"crawler": 6}, "grow": {"crawler": 4},
		"toast": "Something skitters in the dark... a swarm!"},
	{"name": "Wolf pack", "at": 150.0, "every": 180.0, "mobs": {"hound": 3}, "grow": {"hound": 2}, "toast": ""},
	# Bristle Flies only come in swarms (Fly swarms table on the Spawning tab):
	# ten set times, then from 30:00 a swarm every 2:15 that grows each time
	{"name": "Fly swarm 1", "at": 240.0, "every": 0.0, "mobs": {"fly": 1}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 2", "at": 300.0, "every": 0.0, "mobs": {"fly": 3}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 3", "at": 540.0, "every": 0.0, "mobs": {"fly": 5}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 4", "at": 720.0, "every": 0.0, "mobs": {"fly": 6}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 5", "at": 840.0, "every": 0.0, "mobs": {"fly": 3}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 6", "at": 960.0, "every": 0.0, "mobs": {"fly": 4}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 7", "at": 1260.0, "every": 0.0, "mobs": {"fly": 7}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 8", "at": 1380.0, "every": 0.0, "mobs": {"fly": 5}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 9", "at": 1560.0, "every": 0.0, "mobs": {"fly": 8}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarm 10", "at": 1680.0, "every": 0.0, "mobs": {"fly": 11}, "grow": {}, "toast": FLY_TOAST},
	{"name": "Fly swarms after 30:00", "at": 1935.0, "every": 135.0, "mobs": {"fly": 10}, "grow": {"fly": 1}, "toast": FLY_TOAST},
	# Bosses (Bosses tab of the design sheet)
	{"name": "Night Horror", "at": 180.0, "every": 240.0, "mobs": {"horror": 1}, "grow": {},
		"toast": "A Night Horror has woken."},
]
# Sound
## Loudness of all sound effects, in decibels (0 = as recorded, -6 = about half).
const SFX_VOLUME_DB := -8.0
## Each sound: its file, its own volume (dB) and how much its pitch varies
## each time it plays (0.08 = up to 8% higher or lower). Optional "copies"
## plays it several times overlapping, each starting "gap" [min, max] seconds
## after the one before. "variants": how many takes of it there are; then
## "file" has a %d (1, 2, 3...) and each play picks one at random.
const SOUNDS := {
	# Any button in a menu or on a card (scripts/ui_sound.gd)
	"ui_click": {"file": "res://sounds/ui_click.wav", "volume_db": -10.0},
	# A chest's lid swinging open (a short mechanical clunk), as you reach it
	"chest_open": {"file": "res://sounds/chest_open.wav", "volume_db": -6.0, "pitch_vary": 0.04},
	# A monster hitting you (a punch to the body; 4 takes, picked at random)
	"player_hit": {"file": "res://sounds/player_hit_%d.wav", "variants": 4, "volume_db": -6.0, "pitch_vary": 0.06},
	# Once per Backstab cast, as the blade goes in (a wet splat)
	"backstab_hit": {"file": "res://sounds/backstab.wav", "volume_db": -6.0, "pitch_vary": 0.06},
	# Once per Thrown Daggers cast, when its first dagger hits a monster
	"dagger_hit": {"file": "res://sounds/dagger_hit.wav", "volume_db": -10.0, "pitch_vary": 0.08},
	# Once per Poison Darts cast, when its first dart hits
	"poison_hit": {"file": "res://sounds/poison_hit.wav", "volume_db": -10.0, "pitch_vary": 0.08},
	# Every time a Shadow Blade cuts a monster. It happens a lot, so it is quiet,
	# at most one every 0.08 s and 2 at once. A wet splat, one of 10 takes.
	"blade_hit": {"file": "res://sounds/blade_hit_%d.wav", "variants": 10, "volume_db": -22.0, "pitch_vary": 0.12,
		"min_gap": 0.08, "max_voices": 2},
	# Smoke Bomb dropping: a quick heavy swing into a thud (2 s, plays once)
	"smoke_bomb": {"file": "res://sounds/smoke_bomb.wav", "volume_db": -7.0, "pitch_vary": 0.04},
	# Night Horror's Eye Beams: a deep synth buzz for as long as the beam fires,
	# from the start of the file; it fades out over the last "fade" seconds of
	# the beam. The file is 12 s: a longer beam needs a longer cut.
	"eye_beam": {"file": "res://sounds/eye_beam.wav", "volume_db": -8.0, "pitch_vary": 0.03, "fade": 0.6},
	# Night Horror's Moonfall: a clock's tock as each moon lands (one of several
	# takes). "lead": seconds of swell in the file before the tock, so the sound
	# starts that long before the landing.
	"moonfall": {"file": "res://sounds/moonfall_%d.wav", "variants": 9, "volume_db": -6.0, "pitch_vary": 0.06, "max_voices": 7, "lead": 0.2},
	# Campfires: a quiet crackle that loops and gets louder the closer you are
	# to a lit fire (full volume within "near" px, silent past "far" px).
	"fire_crackle": {"file": "res://sounds/fire_crackle.wav", "volume_db": -8.0, "loop": true, "near": 90.0, "far": 320.0},
	# Your torch: a very quiet flame that loops, quieter as the fuel runs down
	# and silent when it's out.
	"torch_loop": {"file": "res://sounds/torch_loop.wav", "volume_db": -26.0, "loop": true},
	# Each Fan of Knives cast: a quick flurry of blade sounds
	"fan_knives": {"file": "res://sounds/fan_knives.wav", "volume_db": -10.0, "pitch_vary": 0.12,
		"copies": 4, "gap": [0.03, 0.06]},
	# Blade Storm: the Fan of Knives sound on every volley (every 0.15 s), plus
	# an overlapping copy, so it sounds like each blade flying out. It keeps at
	# most 4 going, restarting its own oldest one rather than cutting others.
	"blade_storm": {"file": "res://sounds/fan_knives.wav", "volume_db": -12.0, "pitch_vary": 0.15,
		"copies": 2, "gap": [0.03, 0.07], "max_voices": 4, "steal_own": true},
	# Dagger Rain: a blade landing each time a dagger hits the ground (about
	# 10 a second), plus an overlapping copy 80% of the time, so the whole rain clatters. At
	# most one every 0.07 s and 4 going at once, restarting its own oldest.
	"dagger_rain": {"file": "res://sounds/dagger_rain.wav", "volume_db": -12.0, "pitch_vary": 0.15,
		"copies": 2, "copy_chance": 0.8, "gap": [0.03, 0.07], "min_gap": 0.07, "max_voices": 4, "steal_own": true},
	# Night Cloak: a quick flip of cloth when you vanish...
	"cloak_whoosh": {"file": "res://sounds/cloak_whoosh.wav", "volume_db": -2.0, "pitch_vary": 0.06},
	# ...and a rustle of cloth when you reappear
	"cloak_end": {"file": "res://sounds/cloak_end.wav", "volume_db": 0.0, "pitch_vary": 0.06},
}

# Healing from drops (Monsters tab, Healing section)
const HEALTH_ORB_HEAL := 0.05       # share of max health an orb heals
## Lodestone (a rare monster drop): picking it up pulls every XP gem, health
## orb and piece of food within this many px to you.
const MAGNET_RANGE := 4000.0
const FOOD_HEAL := 0.10             # share of max health a piece of food heals, before food healing bonuses

# Torch
const TORCH_MAX_FUEL := 100.0       # seconds of light at base burn rate
## How fast the torch burns before items (1.05 = 5% faster, so a full torch lasts ~95 s).
const TORCH_BURN_MULT := 1.05
const TORCH_BASE_RADIUS := 300.0  # used if a class has no torch_radius stat (CLASSES), and for pickup range
## Direct attacks (Thrown Daggers, Backstab, Poison Darts) only reach monsters
## inside this share of your torch light's radius: the part that is clearly lit.
const LIGHT_REACH := 0.85

# Darkness
## Darkness damage. You lose DARK_DPS health a second in the dark. From
## DARK_STEP_START into the run it goes up DARK_STEP_BONUS (of the starting
## amount) and again every DARK_STEP_EVERY after that. Stay in the dark longer
## than DARK_GRACE and it doubles every DARK_DOUBLE_TIME you stay there.
const DARK_DPS := 5.0
const DARK_STEP_START := 300.0      # s into the run (5:00)
const DARK_STEP_EVERY := 120.0      # s between increases (2 minutes)
const DARK_STEP_BONUS := 0.25       # +25% of the starting amount each time
const DARK_GRACE := 15.0            # s in the dark before it starts doubling
const DARK_DOUBLE_TIME := 5.0       # s for it to double after that


## Darkness damage a second, `run_time` s into the run, after `dark_time` s
## in the dark (before the player's own darkness multiplier).
static func dark_dps(run_time: float, dark_time: float) -> float:
	var steps := 0
	if run_time >= DARK_STEP_START:
		steps = 1 + int((run_time - DARK_STEP_START) / DARK_STEP_EVERY)
	var dps := DARK_DPS * (1.0 + DARK_STEP_BONUS * steps)
	if dark_time > DARK_GRACE:
		dps *= pow(2.0, (dark_time - DARK_GRACE) / DARK_DOUBLE_TIME)
	return dps

# World (Areas tab in the design sheet)
## Minutes to walk from one edge of the land to the other at the Rogue's base
## speed (170 px a second), both across and top to bottom. You start in the middle.
const WORLD_WALK_MINUTES := 16.5
const WORLD_AREA_SIZE := 5000.0     # px across, roughly; areas vary around this
const WORLD_BORDER_CLUMPS := 0.12   # share of the edges between areas with a clump of trees or rocks
## Rare areas (Moonlit rocks, Ruins: "rare" in AREAS) never come within this
## many areas of the one you start in; one rolled there becomes a common area.
const RARE_AREA_KEEP_OUT := 2
## Campfire and chest densities are per square this many px across (about 30 screens).
const DENSITY_SQUARE := 5000.0
## Area types. weight: how common. fires: per density square. chests:
## [least, most] per density square (each square picks its own number).
## luck: chest rarity luck (1 = normal; each rarity step up gets luck^step
## times its normal weight). blocked: % of the area that is obstacles.
## obstacle: what those obstacles are ("forest", "dead", "rocks", "moon").
## scatter: lone trees or rocks per density square, out on open ground;
## scatter_kind: which ("forest" trees, "dead" trees, "rocks", "moon"
## rocks or "ruin" broken pillars). beams: moon beams per density square (Moonlit rocks only).
## tint: ground colour, mixed over the normal ground.
## rare: kept away from the start (RARE_AREA_KEEP_OUT).
## grow: how much bigger than a normal area it pushes out (1 = normal size).
const AREAS := [
	{"name": "Clearing", "weight": 10.0, "fires": 3.0, "chests": [7.0, 9.0], "luck": 1.0, "blocked": 3.0,
		"obstacle": "forest", "scatter": 40.0, "scatter_kind": "forest", "tint": Color(0.36, 0.33, 0.22, 0.0)},
	{"name": "Grassland", "weight": 30.0, "fires": 2.5, "chests": [6.0, 7.0], "luck": 0.8, "blocked": 6.0,
		"obstacle": "forest", "scatter": 150.0, "scatter_kind": "forest", "tint": Color(0.3, 0.37, 0.17, 0.55)},
	{"name": "Deadwood", "weight": 30.0, "fires": 2.0, "chests": [5.0, 6.0], "luck": 1.25, "blocked": 22.0,
		"obstacle": "dead", "scatter": 120.0, "scatter_kind": "dead", "tint": Color(0.17, 0.14, 0.1, 0.55)},
	{"name": "Rocky flats", "weight": 25.0, "fires": 1.5, "chests": [4.0, 5.0], "luck": 1.4, "blocked": 18.0,
		"obstacle": "rocks", "scatter": 120.0, "scatter_kind": "rocks", "tint": Color(0.33, 0.32, 0.3, 0.6)},
	# Rare: dark purple rocks under sparkling moonlight. Hardly any campfires,
	# but moon beams (safe from the dark, though they don't refill your torch),
	# rich chests and Moonsilver. Always extra large (about 1.9x a normal area).
	{"name": "Moonlit rocks", "weight": 1.78, "rare": true, "grow": 1.6, "fires": 0.5, "chests": [1.0, 3.0], "luck": 2.4, "blocked": 16.0,
		"obstacle": "moon", "scatter": 90.0, "scatter_kind": "moon", "beams": 8.0, "tint": Color(0.2, 0.16, 0.32, 0.75)},
	# Pale flagstones, piles of fallen stone and the broken walls of old
	# buildings (ruin sites, see SITES). Few fires, but the best chests.
	{"name": "Ruins", "weight": 7.73, "rare": true, "fires": 1.0, "chests": [2.0, 4.0], "luck": 1.8, "blocked": 8.0,
		"obstacle": "rocks", "scatter": 60.0, "scatter_kind": "ruin", "tint": Color(0.44, 0.42, 0.38, 0.6)},
]
const MOONBEAM_RADIUS := 150.0   # px of safe light under a moon beam
const MOONBEAM_SPACING := 600.0  # moon beams are at least this far apart
## Moonsilver: each Moonlit rocks area has one in one of its moon beams, and
## this chance of a second in a different beam. (Ruined buildings also have
## their own tiny chance of a silver glint: SITES "glint".)
const MOONSILVER_SECOND_CHANCE := 0.2
## Marble Sentinels (Enemy.TYPES "sentinel"): every Moonlit rocks area has
## one (20% chance of two, MOONSILVER_SECOND_CHANCE), walking about anywhere
## in it but always at least EDGE_GAP px in from its edge. Come within AGGRO
## px of it (while you're in the Moonlit rocks) and it comes for you, and
## keeps coming until you leave the Moonlit rocks. Then it resets: walks back
## to where it started (taking at most RETURN_MAX s, or it just gets there)
## and is healed to full. It always drops a Moonsilver (MONSTER_COMPONENTS).
## It appears once you're within SPAWN_NEAR px and is put away (not killed)
## past DESPAWN px while it's only patrolling; killed, it stays dead.
const SENTINEL_EDGE_GAP := 400.0
const SENTINEL_MIN_TILES := 20      # a Moonlit rocks area needs this many open tiles that far in to get a Sentinel
const SENTINEL_PATROL_STEP := 900.0  # how far away its next patrol spot can be
const SENTINEL_AGGRO := 400.0
const SENTINEL_RETURN_MAX := 12.0
const SENTINEL_SPAWN_NEAR := 1500.0
const SENTINEL_DESPAWN := 2200.0
## Its Charge, like the Night Horror's: once it's after you, `first` s in and
## then every `cooldown` s while you're within `trigger` px, it rears back
## and scrapes the ground twice (`windup` s), then charges `distance` px
## straight at where you were at `speed`. Hit by it: `damage` (grows like its
## other hits) and stunned for `stun` s. No path is shown on the ground.
## It always stops short of the Moonlit rocks' edge, so it never charges out
## (it only resets when you leave the Moonlit rocks yourself).
const SENTINEL_CHARGE := {"first": 2.0, "cooldown": 8.0, "trigger": 450.0, "windup": 0.75,
	"distance": 1000.0, "speed": 900.0, "damage": 35.0, "stun": 1.0}

## Sites dotted inside the areas, from the Sites table on the Areas tab:
## old camps inside the other areas, and the ruined buildings that fill the
## Ruins area.
## count: how many in each DENSITY_SQUARE of each area (AREAS order). size:
## tiles from the middle to the edge. gap: tiles kept clear between sites
## (2 if not given).
## luck: chest luck there. chests / debris: [least, most] of each. fire:
## the chance of a campfire. glint: the chance of a Silver glint as well.
const SITES := {
	"camp": {"name": "Old camp", "count": [1.0, 1.5, 0.8, 0.5, 0.0, 0.4], "size": 4, "luck": 1.2, "chests": [0, 2], "fire": 0.6, "glint": 0.0,
		"debris": {"camp": [2, 3], "branches": [2, 4], "grass": [1, 2]}},
	"ruin": {"name": "Ruined building", "count": [0.0, 0.0, 0.0, 0.0, 0.0, 6.0], "size": 4, "gap": 0, "luck": 1.6, "chests": [0, 1], "fire": 0.0, "glint": 0.005,
		"debris": {"rubble": [3, 6], "stones": [0, 2]}},
}

# ----------------------------------------------------- crafting components --
# From the Crafting Components tab. Picked up during a run (walk over them)
# and kept for good, even if you die (Stash). Rare ones show on the minimap
# once seen in light. "look" is how it's drawn on the ground (Pickup).
const COMPONENTS := {
	"twig": {"name": "Twig", "rarity": "common", "look": "stick", "color": Color(0.45, 0.32, 0.18)},
	"stone": {"name": "Stone", "rarity": "common", "look": "stone", "color": Color(0.5, 0.49, 0.46)},
	"fibre": {"name": "Plant Fibre", "rarity": "common", "look": "fibre", "color": Color(0.55, 0.6, 0.3)},
	"flint": {"name": "Flint", "rarity": "common", "look": "shard", "color": Color(0.3, 0.3, 0.33)},
	"ash": {"name": "Ash", "rarity": "common", "look": "pile", "color": Color(0.6, 0.6, 0.6)},
	"chitin": {"name": "Bug Chitin", "rarity": "uncommon", "look": "plate", "color": Color(0.32, 0.22, 0.35)},
	"fang": {"name": "Wolf Fang", "rarity": "uncommon", "look": "fang", "color": Color(0.92, 0.9, 0.82)},
	"leather": {"name": "Leather Scrap", "rarity": "uncommon", "look": "patch", "color": Color(0.5, 0.33, 0.2)},
	"bone": {"name": "Brute Bone", "rarity": "uncommon", "look": "bone", "color": Color(0.85, 0.82, 0.72)},
	"resin": {"name": "Resin", "rarity": "uncommon", "look": "blob", "color": Color(0.9, 0.6, 0.15)},
	"glass": {"name": "Glass Shard", "rarity": "uncommon", "look": "shard", "color": Color(0.65, 0.85, 0.9)},
	"iron": {"name": "Iron Scrap", "rarity": "uncommon", "look": "bar", "color": Color(0.42, 0.4, 0.42)},
	"ember": {"name": "Ember Stone", "rarity": "rare", "look": "nugget", "color": Color(1.0, 0.45, 0.15)},
	"moonsilver": {"name": "Moonsilver", "rarity": "rare", "look": "nugget", "color": Color(0.85, 0.9, 1.0)},
	"essence": {"name": "Shadow Essence", "rarity": "rare", "look": "wisp", "color": Color(0.6, 0.3, 0.9)},
}

## Monster drop chances per kill (0.01 = 1%), from the Crafting Components tab.
const MONSTER_COMPONENTS := {
	"crawler": {"chitin": 0.0075},
	"hound": {"fang": 0.01, "leather": 0.005},
	"brute": {"bone": 0.05, "iron": 0.0075},
	"horror": {"essence": 0.5},
	"sentinel": {"moonsilver": 1.0},
}
const CHEST_EMBER_CHANCE := 0.15  # chests with an Ember Stone lying beside them
const FIRE_ASH := 1               # Ash left where a fire burns out

## Debris, from the Debris tab. "count": how many in each DENSITY_SQUARE of
## each area, in AREAS order. "find": the chance a piece has components
## beside it at all; then "loot": [component, chance, min, max] for each.
## "dark": only this far (px) or more from any campfire.
const DEBRIS := {
	"branches": {"name": "Fallen branches", "count": [24, 24, 32, 8, 3, 4], "find": 0.25,
		"loot": [["twig", 0.7, 1, 2], ["fibre", 0.25, 1, 1]]},
	"grass": {"name": "Grass clump", "count": [20, 40, 4, 4, 2, 4], "find": 0.25,
		"loot": [["fibre", 0.7, 1, 2], ["twig", 0.15, 1, 1]]},
	"stones": {"name": "Stone pile", "count": [8, 8, 8, 40, 10, 12], "find": 0.25,
		"loot": [["stone", 0.7, 1, 2], ["flint", 0.55, 1, 2]]},
	"stump": {"name": "Dead stump", "count": [0, 0, 28, 4, 0, 0], "find": 0.25,
		"loot": [["resin", 0.6, 1, 1], ["twig", 0.3, 1, 2]]},
	"camp": {"name": "Abandoned camp", "count": [0, 0, 0, 0, 0, 0], "find": 0.25,
		"loot": [["twig", 0.3, 1, 1], ["flint", 0.3, 1, 1], ["fibre", 0.2, 1, 1], ["ash", 0.6, 1, 2], ["leather", 0.5, 1, 2], ["glass", 0.4, 1, 1]]},
	"rubble": {"name": "Rubble", "count": [0, 0, 0, 4, 2, 24], "find": 0.25,
		"loot": [["stone", 0.7, 1, 1], ["glass", 0.45, 1, 1], ["iron", 0.4, 1, 1]]},
	"glint": {"name": "Silver glint", "count": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "find": 1.0, "dark": 1200.0,
		"loot": [["moonsilver", 1.0, 1, 1]]},
}

# -------------------------------------------------------------- crafting --
# Permanent upgrades crafted at the Camp (main menu) from the components you
# keep between runs. From the Crafting Recipes tab. Each level is crafted on
# its own and adds its effect again.
#   type: the group shown on the Camp screen. desc: what a level gives, with
#   {v} for that level's own number (a % for stats under 1, e.g. 0.05 -> 5),
#   or with "total": true, for everything up to and including that level.
#   stat: what it changes (Player.recalc and main.gd read it, via Stash.craft_total).
#   per: what each level adds, one number per level (so a level can add more
#        than the others). costs: what each level costs, one per level.
# Undoing a craft gives back the last level's components, minus half of each
# (rounded down): a single rare part always comes back, but of 2 you lose 1.
const RECIPES := {
	"padded": {"name": "Padded Clothes", "type": "Defence", "desc": "+{v} max health", "stat": "hp",
		"per": [10, 10, 10, 10, 10], "costs": [
			{"fibre": 10, "leather": 2},
			{"fibre": 15, "leather": 4},
			{"fibre": 20, "leather": 6, "bone": 3},
			{"fibre": 25, "leather": 8, "bone": 5},
			{"fibre": 30, "leather": 10, "bone": 8, "essence": 1}]},
	"chitin": {"name": "Chitin Plates", "type": "Defence", "desc": "+{v} armour", "stat": "armour",
		"per": [2, 2, 2], "costs": [
			{"chitin": 4, "fibre": 10},
			{"chitin": 8, "iron": 2},
			{"chitin": 12, "iron": 4, "essence": 1}]},
	"bonecharm": {"name": "Bone Charm", "type": "Defence", "desc": "+{v}% healing from food", "stat": "food",
		"per": [0.1, 0.1, 0.1], "costs": [
			{"bone": 3, "twig": 10},
			{"bone": 6, "fibre": 5},
			{"bone": 10, "moonsilver": 1}]},
	"whetted": {"name": "Whetted Edge", "type": "Offence", "desc": "+{v}% damage", "stat": "damage",
		"per": [0.05, 0.05, 0.05], "costs": [
			{"stone": 10, "flint": 3},
			{"stone": 15, "iron": 3},
			{"stone": 20, "iron": 6, "essence": 1}]},
	"fang": {"name": "Fang Necklace", "type": "Offence", "desc": "+{v}% crit chance", "stat": "crit",
		"per": [0.02, 0.02, 0.02], "costs": [
			{"fang": 3, "fibre": 5},
			{"fang": 6, "iron": 2},
			{"fang": 10, "moonsilver": 1}]},
	"prismatic": {"name": "Prismatic Stone", "type": "Offence", "desc": "{v}% cooldown reduction", "stat": "cdr",
		"per": [0.05, 0.05, 0.05, 0.05, 0.05], "costs": [
			{"glass": 3, "stone": 4, "moonsilver": 1},
			{"glass": 6, "stone": 6},
			{"glass": 8, "stone": 4, "moonsilver": 1},
			{"glass": 8, "stone": 4, "ember": 1, "moonsilver": 1},
			{"glass": 10, "stone": 4, "ember": 2, "moonsilver": 2}]},
	"handle": {"name": "Sturdy Handle", "type": "Torch", "desc": "+{v}% torch burn time", "stat": "burn",
		"per": [0.05, 0.05, 0.05, 0.05, 0.05], "costs": [
			{"twig": 15, "resin": 2},
			{"twig": 15, "resin": 6, "leather": 2},
			{"twig": 20, "resin": 10, "ember": 1},
			{"twig": 25, "resin": 15, "ember": 1},
			{"twig": 30, "resin": 20, "ember": 2}]},
	"lensglass": {"name": "Clear Lantern Glass", "type": "Torch", "desc": "+{v}% torch light radius", "stat": "light",
		"per": [0.04, 0.04, 0.04], "costs": [
			{"glass": 3, "flint": 3},
			{"glass": 6, "flint": 8},
			{"glass": 10, "ember": 1}]},
	"kindling": {"name": "Kindling Bundle", "type": "Fire", "desc": "Start each run with +{v} fire kit", "stat": "kits",
		"per": [1, 1], "costs": [
			{"twig": 20, "fibre": 10, "flint": 4},
			{"twig": 30, "resin": 5, "flint": 5}]},
	"firepowder": {"name": "Fire Powder", "type": "Fire", "desc": "Campfires heal you {v} health a second", "total": true, "stat": "fire_heal",
		"per": [2, 3, 5], "costs": [
			{"ash": 8, "resin": 4, "ember": 1},
			{"ash": 20, "resin": 10, "ember": 1},
			{"ash": 30, "resin": 5, "ember": 2}]},
	"boots": {"name": "Light Boots", "type": "Movement", "desc": "+{v}% move speed", "stat": "speed",
		"per": [0.03, 0.03, 0.03, 0.05], "costs": [
			{"leather": 2, "fibre": 15},
			{"leather": 4, "chitin": 4},
			{"leather": 6, "chitin": 5},
			{"leather": 8, "chitin": 6, "moonsilver": 1}]},
	"bag": {"name": "Forager's Bag", "type": "Utility", "desc": "+{v}% pickup range", "stat": "pickup",
		"per": [0.1, 0.1, 0.1], "costs": [
			{"fibre": 15, "leather": 2},
			{"fibre": 20, "leather": 4},
			{"fibre": 30, "leather": 6, "glass": 2}]},
	"lens": {"name": "Scholar's Lens", "type": "Utility", "desc": "+{v}% XP", "stat": "xp",
		"per": [0.05, 0.05, 0.05, 0.05], "costs": [
			{"glass": 4, "stone": 10},
			{"glass": 8, "iron": 4},
			{"glass": 12, "moonsilver": 1},
			{"glass": 14, "moonsilver": 2, "essence": 1}]},
	"lucky": {"name": "Lucky Stone", "type": "Utility", "desc": "+{v} reroll each run", "stat": "rerolls",
		"per": [1, 1, 1], "costs": [
			{"stone": 10, "glass": 2},
			{"stone": 15, "glass": 4, "moonsilver": 1},
			{"stone": 15, "glass": 8, "moonsilver": 1, "essence": 1}]},
	"satchel": {"name": "Second Satchel", "type": "Utility", "desc": "+{v} item slot", "stat": "slots",
		"per": [1], "costs": [
			{"leather": 10, "moonsilver": 3, "essence": 2}]},
}

# Fires
const WORLD_FIRE_SPACING := 750.0   # campfires are at least this far apart
const WORLD_FIRE_FUEL_MIN := 300.0  # seconds
const WORLD_FIRE_FUEL_MAX := 600.0
const PLACED_FIRE_FUEL := 75.0      # seconds, before item bonuses
const PLACED_FIRE_RADIUS := 220.0
## Seconds you stand still to build a fire from a kit (Flint and Steel shortens it).
## Moving cancels it and you keep the kit.
const FIRE_PLACE_TIME := 1.5
## Chests are placed at random, at least this far from each other and from
## where you start, and never inside a campfire's light.
const CHEST_MIN_SPACING := 700.0
## Drop chances (health orbs, food, fire kits, item chests) are per monster:
## see Enemy.TYPES in enemy.gd.

# The class picked on the menu. Kept between runs so "Try again" keeps it.
static var selected_class := "rogue"
## Testing: the next run starts just before the first Night Horror, levelled
## to 6 with 2 items (you pick them all). Set by the menu's debug button.
static var debug_boss_start := false
const DEBUG_BOSS_LEVEL := 6
const DEBUG_BOSS_ITEMS := 2
const DEBUG_BOSS_LEAD := 10.0  # seconds before the boss arrives

const CLASSES := {
	"rogue": {
		"name": "Rogue", "playable": true, "start": "dagger", "color": Color(0.62, 0.6, 0.75),
		"desc": "Blades, poison and shadows. Strikes fast and slips away.",
		# Base stats: speed (px/s), hp, hp_per_level (max health gained each
		# level-up), regen (health/sec while in light),
		# armour (percent less damage from monsters), crit_chance (percent of
		# spell hits that crit), crit_damage (a crit deals this percent of normal
		# damage), torch_radius (how far the torch lights when full, px)
		"stats": {"speed": 170.0, "hp": 100.0, "hp_per_level": 1.0, "regen": 0.25, "armour": 5.0, "crit_chance": 10.0, "crit_damage": 160.0, "torch_radius": 250.0},
		"spells": ["dagger", "orbit", "backstab", "poison", "fan", "step", "smoke", "cloak", "grenade", "wake", "blur"],
		"ultimates": ["blade_storm", "assassinate", "nightfall", "toxic_cloud", "dagger_rain", "frenzy"],
	},
	"firelighter": {
		"name": "Fire Lighter", "playable": false, "start": "nova", "color": Color(1.0, 0.55, 0.2),
		"desc": "Fire that burns monsters and lights the dark.",
		# Base stats: speed (px/s), hp, hp_per_level (max health gained each
		# level-up), regen (health/sec while in light),
		# armour (percent less damage from monsters), crit_chance (percent of
		# spell hits that crit), crit_damage (a crit deals this percent of normal
		# damage), torch_radius (how far the torch lights when full, px)
		"stats": {"speed": 165.0, "hp": 100.0, "hp_per_level": 1.0, "regen": 0.25, "armour": 0.0, "crit_chance": 0.0, "crit_damage": 150.0, "torch_radius": 280.0},
		"spells": ["nova", "bomb"],
	},
	"survivalist": {
		"name": "Survivalist", "playable": false, "start": "", "color": Color(0.5, 0.7, 0.4),
		"desc": "Traps, beasts and living off the land.",
		# Base stats: speed (px/s), hp, hp_per_level (max health gained each
		# level-up), regen (health/sec while in light),
		# armour (percent less damage from monsters), crit_chance (percent of
		# spell hits that crit), crit_damage (a crit deals this percent of normal
		# damage), torch_radius (how far the torch lights when full, px)
		"stats": {"speed": 165.0, "hp": 100.0, "hp_per_level": 1.0, "regen": 1.0, "armour": 20.0, "crit_chance": 5.0, "crit_damage": 150.0, "torch_radius": 230.0},
		"spells": [],
	},
}

# ------------------------------------------------------------- rarities --
# Every upgrade card has a rarity. How each rarity builds a card is in
# upgrades.gd; the weights here set how often each one turns up.
const RARITIES := [
	{"name": "Common", "color": Color(0.55, 0.52, 0.47), "weight": 37.0},
	{"name": "Uncommon", "color": Color(0.2, 0.6, 0.25), "weight": 29.0},
	{"name": "Rare", "color": Color(0.2, 0.42, 0.85), "weight": 19.0},
	{"name": "Epic", "color": Color(0.58, 0.25, 0.78), "weight": 10.0},
	{"name": "Legendary", "color": Color(0.95, 0.55, 0.05), "weight": 5.0},
]
# Percent upgrades: Common rolls the range from the sheet, then these multiply it.
const PCT_MULT := [1.0, 1.3, 1.7]

# ---------------------------------------------------------------- spells --
# "base" holds the spell's starting numbers. Each entry in "upgrades" is one
# upgrade card type:
#   pct:       stat changes by lo-hi %. The rule for every card:
#              - Most stats grow RELATIVE to what they are now (op "mul" raises,
#                "less" lowers, "faster" makes a cooldown/time that much faster):
#                damage, radius, duration, speed, healing, fuel, cooldowns and
#                drop rates. +10% damage on 20 damage = 22.
#              - Stats that are themselves a percentage (chances, armour,
#                cooldown reduction, crit damage, slows, "X% faster" bonuses)
#                add PERCENTAGE POINTS (op "add", or "sub" to lower): +5% dodge
#                on 10% dodge = 15%. These set "show" so the card shows the
#                old and new value, e.g. "(10% -> 15%)".
#   count:     stat goes up by a whole number; "cap" limits one card
#   unlock:    the first card turns the effect on at "unlock" (and says
#              "text"); after that it is a pct upgrade
#   legendary: only on Legendary cards, and only once
# "type" is the sheet's Type column (see UTILITY_TYPES for the last slot).
# "range" is "light" for direct attacks that only reach monsters in your
# torch light, "area" for spells that reach past it, or "self".
const SKILLS := {
	"dagger": {
		"name": "Thrown Daggers", "type": "Projectile", "abbr": "DGR", "class": "rogue", "range": "light", "color": Color(0.75, 0.78, 0.85),
		"desc": "Hurl a dagger at the nearest monster in your light.",
		"base": {"damage": 12.0, "cooldown": 1.0, "count": 1, "pierce": 0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "count", "name": "Daggers", "type": "count", "stat": "count", "cap": 2},
			{"id": "pierce", "name": "Pierce", "type": "count", "stat": "pierce"},
		],
	},
	"orbit": {
		"name": "Shadow Blades", "type": "Orbit", "abbr": "BLD", "class": "rogue", "range": "area", "color": Color(0.55, 0.45, 0.75),
		"desc": "Two shadow blades circle you, cutting anything between you and their tips.",
		"base": {"damage": 15.0, "count": 2, "spin": 2.6, "knockback": 10.0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 5, "hi": 10},
			{"id": "count", "name": "Blades", "type": "count", "stat": "count"},
			{"id": "spin", "name": "Spin speed", "type": "pct", "stat": "spin", "lo": 5, "hi": 10},
			{"id": "knockback", "name": "Knockback", "type": "pct", "stat": "knockback", "lo": 15, "hi": 20},
		],
	},
	"backstab": {
		"name": "Backstab", "type": "Melee", "abbr": "BST", "class": "rogue", "range": "light", "color": Color(0.8, 0.3, 0.3),
		"desc": "Strike the strongest monster in your light from behind for heavy damage. Bosses first.",
		"base": {"damage": 30.0, "cooldown": 3.0, "count": 1},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "count", "name": "Targets", "type": "count", "stat": "count", "cap": 2},
		],
	},
	"poison": {
		"name": "Poison Darts", "type": "Projectile", "abbr": "PSN", "class": "rogue", "range": "light", "color": Color(0.45, 0.8, 0.3),
		"desc": "Fire a dart that flies after the monster with the highest max health in your light that isn't poisoned yet, and poisons it for 4 seconds.",
		"base": {"damage": 10.0, "duration": 4.0, "cooldown": 1.2, "count": 1, "spread": 0},
		"upgrades": [
			{"id": "damage", "name": "Poison damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "duration", "name": "Poison duration", "type": "pct", "stat": "duration", "lo": 9, "hi": 14},
			{"id": "count", "name": "Darts", "type": "count", "stat": "count", "cap": 2},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 9, "hi": 14},
			{"id": "spread", "name": "Spreading poison", "type": "legendary", "stat": "spread", "value": 1,
				"text": "When a poisoned monster dies, the poison spreads to the nearest monster."},
		],
	},
	"fan": {
		"name": "Fan of Knives", "type": "Area", "abbr": "FAN", "class": "rogue", "range": "area", "color": Color(0.7, 0.7, 0.6),
		"desc": "Throw 20 knives out all around you.",
		"base": {"damage": 14.0, "cooldown": 4.0, "count": 20, "pierce": 0, "radius": 260.0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "pierce", "name": "Pierce", "type": "count", "stat": "pierce"},
			{"id": "radius", "name": "Radius", "type": "pct", "stat": "radius", "lo": 7, "hi": 11},
		],
	},
	"grenade": {
		"name": "Dagger Grenade", "type": "Projectile", "abbr": "GRN", "class": "rogue", "range": "light", "color": Color(0.8, 0.6, 0.35),
		"desc": "Throw a grenade at the strongest monster in your light. It bursts into 20 tiny daggers that fly out 150 px, each hitting the first monster it meets.",
		# damage: per dagger. count: daggers. radius: how far they fly (px).
		"base": {"damage": 16.0, "cooldown": 5.5, "count": 20, "pierce": 0, "radius": 150.0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "count", "name": "Daggers", "type": "count", "stat": "count", "lo": 3, "hi": 5, "ulo": 6, "uhi": 8},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "pierce", "name": "Pierce", "type": "count", "stat": "pierce"},
			{"id": "radius", "name": "Radius", "type": "pct", "stat": "radius", "lo": 7, "hi": 11},
		],
	},
	"wake": {
		"name": "Razor Wake", "type": "Trap", "abbr": "RZW", "class": "rogue", "range": "area", "color": Color(0.7, 0.55, 0.45),
		"desc": "Throw a spiked mat down behind you, across your path. Monsters walking over it take 18 damage a second. Lasts 4 seconds.",
		# damage: per second on the mat. length/width: the mat (px), both grown by Size.
		# barbed: how much monsters on it are slowed (Legendary card).
		"base": {"damage": 18.0, "cooldown": 4.5, "length": 110.0, "width": 30.0, "size": 1.0, "duration": 4.0, "barbed": 0.0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 9, "hi": 14},
			{"id": "size", "name": "Size", "type": "pct", "stat": "size", "lo": 4, "hi": 9},
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 9, "hi": 14},
			{"id": "barbed", "name": "Barbed", "type": "legendary", "stat": "barbed", "value": 0.3,
				"text": "Monsters on the mat are slowed by 30%."},
		],
	},
	"step": {
		"name": "Shadow Step", "type": "Movement", "abbr": "STP", "class": "rogue", "range": "area", "color": Color(0.4, 0.35, 0.6),
		"desc": "Blink a short way in the direction you move, cutting monsters you pass through.",
		# distance: how far you blink (px)
		"base": {"damage": 22.0, "cooldown": 6.0, "distance": 187.0, "slow": 0.0, "trail": 0.0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "trail", "name": "Blade trail", "type": "unlock", "stat": "trail", "unlock": 2.0, "lo": 11, "hi": 17,
				"text": "Leave a trail of blades that deals 90% of the dash's damage each second, for 2 seconds."},
			{"id": "distance", "name": "Range", "type": "pct", "stat": "distance", "lo": 7, "hi": 11},
		],
	},
	"smoke": {
		"name": "Smoke Bomb", "type": "Defence", "abbr": "SMK", "class": "rogue", "range": "area", "color": Color(0.6, 0.62, 0.66),
		"desc": "When you are hit, drop smoke. Monsters inside lose track of you for 2 seconds and try to run out of it.",
		"base": {"cooldown": 8.0, "duration": 2.0, "radius": 130.0, "flee": 1.0, "touch": 0.0},
		"upgrades": [
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "flee", "name": "Run-out speed", "type": "unlock", "stat": "flee", "unlock": 1.10, "op": "add", "show": "bonus", "lo": 10, "hi": 14,
				"text": "Monsters run out of the smoke 10% faster."},
			{"id": "touch", "name": "Damage in smoke", "type": "unlock", "stat": "touch", "unlock": 5.0, "lo": 7, "hi": 11,
				"text": "Any monster that touches the smoke takes 5 damage."},
			{"id": "radius", "name": "Radius", "type": "pct", "stat": "radius", "lo": 7, "hi": 11},
		],
	},
	"cloak": {
		"name": "Night Cloak", "type": "Defence", "abbr": "CLK", "class": "rogue", "range": "area", "color": Color(0.3, 0.3, 0.45),
		"desc": "Every few seconds, vanish for 1 second. Monsters lose you and wander off, and your light is hidden. New attacks wait until you reappear; Shadow Blades and running spells carry on.",
		"base": {"cooldown": 10.0, "duration": 1.0, "move": 1.0, "attack": 0},
		"upgrades": [
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "move", "name": "Move speed while hidden", "move": true, "type": "unlock", "stat": "move", "unlock": 1.10, "op": "add", "show": "bonus", "lo": 7, "hi": 11,
				"text": "Run 10% faster while hidden."},
			{"id": "attack", "name": "Cloaked attack", "type": "legendary", "stat": "attack", "value": 1,
				"text": "Your spells keep attacking while you are cloaked."},
		],
	},
	"blur": {
		"name": "Blur", "type": "Defence", "abbr": "BLR", "class": "rogue", "range": "self", "color": Color(0.45, 0.65, 0.85),
		"desc": "After a monster hits you, become unhittable for the next 1 second. The darkness can still hurt you.",
		"base": {"cooldown": 6.0, "duration": 1.0},
		"upgrades": [
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 9, "hi": 14},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
		],
	},
	# Fire Lighter spells: kept for when that class opens up. Not offered yet.
	"nova": {
		"name": "Ember Nova", "abbr": "NOV", "class": "firelighter", "range": "area", "color": Color(1.0, 0.55, 0.2),
		"desc": "Every few seconds a ring of embers bursts from you, lighting the dark.",
		"base": {"damage": 14.0, "cooldown": 4.0, "radius": 110.0},
		"upgrades": [],
	},
	"bomb": {
		"name": "Firebomb", "abbr": "BMB", "class": "firelighter", "range": "area", "color": Color(0.95, 0.35, 0.15),
		"desc": "Lob a flask of oil. It explodes and leaves a burning, glowing patch.",
		"base": {"damage": 18.0, "cooldown": 4.5, "patch_time": 3.0, "patch_dps": 10.0},
		"upgrades": [],
	},
}

# ------------------------------------------------------------- ultimates --
# Learned at ULT_LEARN_LEVEL, then upgraded with the same upgrade cards as
# spells at ULT_UPGRADE_LEVELS. They cast on their own when monsters are near
# (or, for "light" ones, when a monster is inside your light).
const ULTIMATES := {
	"blade_storm": {
		"name": "Blade Storm", "abbr": "STM", "class": "rogue", "range": "area", "color": Color(0.85, 0.85, 0.95),
		"desc": "For 4 seconds, knives fly out all around you without stopping.",
		"base": {"damage": 15.0, "cooldown": 25.0, "duration": 4.0, "count": 4, "pierce": 1},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 13},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 16, "hi": 21},
			{"id": "count", "name": "Knives per volley", "type": "count", "stat": "count"},
			{"id": "pierce", "name": "Pierce", "type": "count", "stat": "pierce"},
		],
	},
	"assassinate": {
		"name": "Assassinate", "abbr": "ASN", "class": "rogue", "range": "light", "color": Color(0.9, 0.2, 0.25),
		"desc": "Strike the 5 strongest monsters in your light for 60 damage each.",
		"base": {"damage": 60.0, "cooldown": 20.0, "count": 5, "execute": 0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 13},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "count", "name": "Targets", "type": "count", "stat": "count", "cap": 2},
			{"id": "execute", "name": "Execute", "type": "legendary", "stat": "execute", "value": 1,
				"text": "Monsters left below 25% health die at once (not bosses)."},
		],
	},
	"nightfall": {
		"name": "Nightfall", "abbr": "NGT", "class": "rogue", "range": "light", "color": Color(0.45, 0.3, 0.8),
		"desc": "For 5 seconds, every monster in your light is slowed by 40% and takes 20 damage a second.",
		"base": {"damage": 20.0, "cooldown": 15.0, "duration": 5.0, "slow": 0.4},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 13},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 16, "hi": 21},
			{"id": "slow", "name": "Slow", "type": "pct", "stat": "slow", "op": "add", "show": "pct", "lo": 9, "hi": 14},
		],
	},
	"toxic_cloud": {
		"name": "Toxic Cloud", "abbr": "TOX", "class": "rogue", "range": "area", "color": Color(0.5, 0.85, 0.3),
		"desc": "Release a poison cloud around you for 6 seconds. Monsters inside are poisoned for 30 damage a second.",
		"base": {"damage": 30.0, "cooldown": 22.0, "duration": 6.0, "radius": 200.0},
		"upgrades": [
			{"id": "damage", "name": "Poison damage", "type": "pct", "stat": "damage", "lo": 9, "hi": 13},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 16, "hi": 21},
			{"id": "radius", "name": "Radius", "type": "pct", "stat": "radius", "lo": 9, "hi": 14},
		],
	},
	"dagger_rain": {
		"name": "Dagger Rain", "abbr": "RAN", "class": "rogue", "range": "light", "color": Color(0.7, 0.75, 0.85),
		"desc": "Daggers rain down in a 150 px circle on the strongest monster in your light: 10 a second for 2 seconds, 30 damage each. The circle stays put, even in the dark.",
		# rate: daggers a second. duration: seconds. radius: of the circle (px).
		"base": {"damage": 30.0, "cooldown": 25.0, "rate": 10.0, "duration": 2.0, "radius": 150.0, "gather": 0},
		"upgrades": [
			{"id": "gather", "name": "Gathering rain", "type": "once", "stat": "gather", "value": 1,
				"text": "Dagger Rain pulls in every drop lying in its circle."},
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "rate", "name": "Daggers per second", "type": "pct", "stat": "rate", "lo": 19, "hi": 29},
			{"id": "radius", "name": "Radius", "type": "pct", "stat": "radius", "lo": 9, "hi": 14},
			# "unit": "s" rolls plain seconds (1-2 s at Common) instead of a percent
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "op": "add", "unit": "s", "lo": 1, "hi": 2},
		],
	},
	"frenzy": {
		"name": "Shadow Frenzy", "abbr": "FRZ", "class": "rogue", "range": "area", "color": Color(0.95, 0.5, 0.9),
		"desc": "For 6 seconds, all your other spells recharge twice as fast.",
		"base": {"cooldown": 30.0, "duration": 6.0, "speed": 2.0, "move": 1.0},
		"upgrades": [
			{"id": "cooldown", "name": "Cooldown Reduction", "type": "pct", "stat": "cooldown", "op": "less", "lo": 4, "hi": 9},
			{"id": "duration", "name": "Duration", "type": "pct", "stat": "duration", "lo": 14, "hi": 19},
			{"id": "speed", "name": "Recharge speed", "type": "pct", "stat": "speed", "lo": 14, "hi": 21},
			{"id": "move", "name": "Move speed in frenzy", "move": true, "type": "unlock", "stat": "move", "unlock": 1.2, "op": "add", "show": "bonus", "lo": 19, "hi": 29,
				"text": "Move 20% faster during the frenzy."},
		],
	},
}

# ----------------------------------------------------------------- items --
# Passive items from chests. Same card system as spells. "class" is "any" or
# the one class that can find it. "cut": true keeps an item out of chests.
const ITEMS := {
	"oil": {
		"name": "Whale Oil Flask", "cut": true, "abbr": "OIL", "class": "any", "color": Color(0.85, 0.7, 0.35),
		"desc": "Your torch burns 20% slower.",
		"base": {"burn_time": 1.25, "max_fuel": 1.0, "kill_fuel": 0.0, "restoke": 1.0, "dark_resist": 1.0},
		"upgrades": [
			{"id": "burn", "name": "Torch burn time", "type": "pct", "stat": "burn_time", "lo": 5, "hi": 7},
			{"id": "fuel", "name": "Max fuel", "type": "pct", "stat": "max_fuel", "lo": 5, "hi": 7},
		],
	},
	"lens": {
		"name": "Polished Reflector", "abbr": "LNS", "class": "any", "color": Color(0.9, 0.9, 0.7),
		"desc": "Your torch light reaches 10% further.",
		"base": {"radius": 1.1, "brightness": 1.0, "fire_radius": 1.0, "chest_reveal": 0.0, "eyes": 1.0},
		"upgrades": [
			{"id": "radius", "name": "Light radius", "type": "pct", "stat": "radius", "lo": 4, "hi": 6},
		],
	},
	"pouch": {
		"name": "Ember Pouch", "abbr": "PCH", "class": "any", "color": Color(0.8, 0.45, 0.3),
		"desc": "Campfires heal you 0.5 health a second.",
		# fire_heal: health a second near any lit fire
		"base": {"fire_heal": 0.5},
		"upgrades": [
			{"id": "heal", "name": "Healing at fires", "type": "pct", "stat": "fire_heal", "lo": 4, "hi": 6},
		],
	},
	"boots": {
		"name": "Quick Boots", "abbr": "BTS", "class": "any", "color": Color(0.55, 0.45, 0.35),
		"desc": "Move 5% faster.",
		"base": {"speed": 1.05, "dark_speed": 1.0, "hit_speed": 0.0},
		"upgrades": [
			{"id": "speed", "name": "Move speed", "move": true, "type": "pct", "stat": "speed", "lo": 4, "hi": 6},
			{"id": "hit", "name": "Speed after being hit", "move": true, "type": "unlock", "stat": "hit_speed", "unlock": 0.20, "op": "add", "show": "pct", "lo": 5, "hi": 10,
				"text": "Move 20% faster for 1.5 seconds after you are hit."},
		],
	},
	"stew": {
		"name": "Hearty Stew", "abbr": "STW", "class": "any", "color": Color(0.75, 0.4, 0.35),
		"desc": "+10 max health, regenerate 0.25/sec while in light.",
		"base": {"hp_bonus": 10.0, "hp_mult": 1.0, "regen": 0.25, "food": 1.0, "armour": 1.0, "dark_resist": 1.0},
		"upgrades": [
			{"id": "hp", "name": "Max health", "type": "pct", "stat": "hp_mult", "lo": 1, "hi": 2},
			{"id": "regen", "name": "Regen in light", "type": "pct", "stat": "regen", "lo": 1, "hi": 2},
			{"id": "food", "name": "Food healing", "type": "pct", "stat": "food", "lo": 1, "hi": 3},
		],
	},
	"charm": {
		"name": "Lodestone Charm", "abbr": "CHM", "class": "any", "color": Color(0.5, 0.65, 0.8),
		"desc": "Pick things up from 10% further away.",
		# food_drop / chest_drop multiply every monster's own drop chance
		"base": {"pickup": 1.1, "xp": 1.0, "pull": 1.0, "food_drop": 1.0, "chest_drop": 1.0, "chest_reveal": 0.0},
		"upgrades": [
			{"id": "range", "name": "Pickup range", "type": "pct", "stat": "pickup", "lo": 4, "hi": 6},
		],
	},
	"flint": {
		"name": "Flint and Steel", "abbr": "FLT", "class": "any", "color": Color(0.7, 0.7, 0.75),
		"desc": "Gain a fire kit now. Fire kits drop 25% more often and take 20% less time to place.",
		"base": {"kits": 1, "kit_chance": 1.25, "place_time": 0.8},
		"upgrades": [
			{"id": "kits", "name": "Fire kits", "type": "count", "stat": "kits", "grant": "kits"},
			{"id": "chance", "name": "More fire kit drops", "type": "pct", "stat": "kit_chance", "lo": 10, "hi": 15},
			{"id": "place", "name": "Placing speed", "type": "pct", "stat": "place_time", "op": "faster", "lo": 12, "hi": 18},
		],
	},
	"lantern": {
		"name": "Glass Lantern", "abbr": "LTN", "class": "any", "color": Color(0.85, 0.9, 0.95),
		"desc": "Your torch light stays full size until it is down to 70% fuel, and your torch burns 10% longer.",
		"base": {"full_until": 0.7, "radius": 1.0, "burn_time": 1.1, "brightness": 1.0, "dark_resist": 1.0},
		"upgrades": [
			{"id": "full", "name": "Stays full size until", "type": "pct", "stat": "full_until", "op": "sub", "show": "fuel", "lo": 8, "hi": 10},
			{"id": "burn", "name": "Torch burn time", "type": "pct", "stat": "burn_time", "lo": 5, "hi": 7},
		],
	},
	"armor": {
		"name": "Light Armour", "abbr": "ARM", "class": "any", "color": Color(0.6, 0.55, 0.5),
		"desc": "+2 armour (take 2% less damage from monsters).",
		# armour: added to the class's armour (0.05 = 5 points). burn: damage a
		# monster that hits you takes, burning over 2 seconds.
		"base": {"armour": 0.02, "burn": 0.0},
		"upgrades": [
			{"id": "armour", "name": "Armour", "type": "pct", "stat": "armour", "op": "add", "show": "armour", "lo": 4, "hi": 6},
			{"id": "burn", "name": "Burn attackers", "type": "unlock", "stat": "burn", "unlock": 6.0, "lo": 6, "hi": 11,
				"text": "Monsters that hit you burn for 6 damage."},
		],
	},
	"timestone": {
		"name": "Time Stone", "abbr": "TIM", "class": "any", "color": Color(0.45, 0.75, 0.95),
		"desc": "All your cooldowns are 10% shorter.",
		# cdr: cooldown reduction (0.1 = 10% shorter, at most 60%).
		"base": {"cdr": 0.10},
		"upgrades": [
			{"id": "cdr", "name": "Cooldown Reduction", "type": "pct", "stat": "cdr", "op": "add", "show": "pct", "lo": 4, "hi": 6},
		],
	},
	"amp": {
		"name": "Amplifier Glass", "abbr": "AMP", "class": "any", "color": Color(0.75, 0.55, 0.95),
		"desc": "The range/radius of all your area of effect abilities is 10% bigger.",
		# area: radius of area spells.
		"base": {"area": 1.1},
		"upgrades": [
			{"id": "area", "name": "Radius", "type": "pct", "stat": "area", "lo": 5, "hi": 8},
		],
	},
	"shimmer": {
		"name": "Shimmer Cloak", "abbr": "SHM", "class": "any", "color": Color(0.85, 0.8, 0.7),
		"desc": "5% chance to dodge a monster's hit.",
		# dodge: chance a monster's hit misses (0.05 = 5%)
		"base": {"dodge": 0.05},
		"upgrades": [
			{"id": "dodge", "name": "Dodge chance", "type": "pct", "stat": "dodge", "op": "add", "show": "pct", "lo": 4, "hi": 6},
		],
	},
	"pitch": {
		"name": "Pitch Pot", "abbr": "PIT", "class": "any", "color": Color(0.9, 0.45, 0.2),
		"desc": "Campfires you place deal 10 damage a second to monsters in their light.",
		# fire_burn: damage a second from fires you place
		"base": {"fire_burn": 10.0},
		"upgrades": [
			{"id": "burn", "name": "Fire damage", "type": "pct", "stat": "fire_burn", "lo": 5, "hi": 10},
		],
	},
	"mirror": {
		"name": "Twin Mirror", "abbr": "TWN", "class": "any", "color": Color(0.7, 0.85, 0.95),
		"desc": "Your attack spells have a 10% chance to cast a second time.",
		# double: chance an attack spell (Thrown Daggers, Backstab, Poison
		# Darts, Fan of Knives, Dagger Grenade) casts twice
		"base": {"double": 0.10},
		"upgrades": [
			{"id": "double", "name": "Double cast", "type": "pct", "stat": "double", "op": "add", "show": "pct", "lo": 5, "hi": 8},
		],
	},
	"whetstone": {
		"name": "Whetstone", "abbr": "WHT", "class": "rogue", "color": Color(0.6, 0.65, 0.7),
		"desc": "Blade and dagger spells deal 10% more damage.",
		# damage: the Damage card, raising blade and dagger spells together
		"base": {"blade": 1.10, "dagger": 1.10, "damage": 1.0, "crit": 0.0, "crit_dmg": 0.0, "pierce": 0},
		"upgrades": [
			{"id": "damage", "name": "Damage", "type": "pct", "stat": "damage", "lo": 5, "hi": 10},
			{"id": "crit", "name": "Crit chance", "type": "unlock", "stat": "crit", "unlock": 0.05, "op": "add", "show": "crit_chance", "lo": 1, "hi": 2,
				"text": "Your spells gain 5% crit chance."},
			{"id": "critdmg", "name": "Crit damage", "type": "pct", "stat": "crit_dmg", "op": "add", "show": "crit_damage", "lo": 5, "hi": 8},
			{"id": "pierce", "name": "Pierce", "type": "count", "stat": "pierce"},
		],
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
