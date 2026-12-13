# Cloak and Dagger

A roguelike survival game (in the "survivors" style) made in **Godot 4**, where
**light is your lifeline**. The world is dark. Your torch slowly burns down,
monsters close in, and you choose on every level-up between getting stronger
and keeping your light alive.

![Screenshot](docs/screenshot.png)

This is a playable prototype. All of the art is placeholder drawing done in
code, in a scratchy hand-inked style, so you can swap in your own art later.

## How to run it

1. Download **Godot 4.5 or newer**, the standard version, from <https://godotengine.org/download>. It was tested on 4.7.1.
2. Open Godot, click **Import**, and choose this folder's `project.godot`.
3. Press **F5**, or the ▶ button at the top right, to play.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | WASD / arrow keys | Left stick |
| Place a fire | E / Space | A |
| Pause / help | Esc / P | Start |
| Pick a level-up card | 1-4 or click | D-pad + A |
| Reroll level-up spells | R | Y |
| Restart after dying | R | |

## How the game works

- **Your torch** lights a circle around you. It burns down over about 100 seconds, and the circle shrinks as it does.
- **Darkness hurts.** When your torch is out and you aren't near any light, you lose health, and you lose it faster the longer you stay in the dark.
- **World campfires** (the ones with a ring of stones) are scattered across the map:
  - Getting close to any fire **instantly restokes your torch to 100%**.
  - Its light keeps the darkness from hurting you, but it **doesn't stop monsters**. You can't hide at a fire; you still have to fight.
  - They burn for 5 to 10 minutes, then go out for good, so the map gets darker as time passes.
- **Fire kits**: press E to build a small fire of your own. Like a campfire, it gives light and **restokes your torch to 100%** when you're close, but it burns out sooner. You start with none: the only way to get one is from monsters, and each monster you kill has a **1% chance** to drop one.
- **Monsters** are hard to see in the dark: you mostly spot their glowing eyes until they reach your light. The Night Horror boss appears every 5 minutes.
- **Level-up**: you get 3 spell cards: new spells while you still have a free spell slot, and only upgrades once all 4 slots are full. On the far right, in orange, is **Restoke Torch, which is always offered**, so taking the torch refill means giving up a spell. Below the cards is **Reroll**, which swaps the 3 choices for a new random set. You get 3 rerolls per run, shared between spell and item choices (press R or click).
- **Items** come from **chests**. Six are hidden in the darkness at the start, spread as far apart from each other as possible, and every Night Horror boss drops one more. Only a faint glint gives them away until your light reaches them. Walking onto a chest offers 3 items: new ones while you have a free item slot, and only upgrades once all 6 slots are full.
- **Minimap** (bottom right): shows the land you can walk on and where you are. It doesn't show fires, chests or monsters, so you still have to explore.
- **Slots**: 4 spell slots and 6 item slots.

### Spells (attack on their own, up to level 5)
| Spell | What it does |
|---|---|
| Thrown Daggers | Throws daggers at the nearest monster. You start with this. |
| Shadow Blades | Blades circle around you. |
| Ember Nova | A burst of embers around you that also flashes light. |
| Firebomb | Throws a flask that explodes and leaves a **burning patch that gives light**, so it also protects you from the dark. |

### Items (passive, up to level 3)

| Item | Effect |
|---|---|
| Whale Oil Flask | Your torch burns more slowly. |
| Polished Reflector | Your torch lights a bigger area. |
| Brimstone Wick | Your torch light burns monsters close to you. |
| Ember Pouch | Fires you place last longer. |
| Quiet Boots | Move faster. |
| Hearty Stew | More max health, and you heal while standing in light. |
| Lodestone Charm | Pick things up from further away. |

## Adding your own art

Put PNG files with these exact names in the `art/` folder. The game uses them
automatically in place of the drawn placeholders, and adds code animation:
a hop, a waddle, and flipping to face left or right.

| File | Used for | Drawn size in game |
|---|---|---|
| `art/player.png` | The player | 60 px tall |
| `art/enemy_crawler.png` | Small, fast swarm monster | 26 px tall |
| `art/enemy_hound.png` | Fast hunter | 34 px tall |
| `art/enemy_brute.png` | Slow, tanky monster | 60 px tall |
| `art/enemy_horror.png` | Boss | 110 px tall |

Tips:
- Draw characters **facing right**, standing on the bottom edge of the image, with a transparent background.
- Any image size works, because it's scaled to the height above. Drawing at 2–4× that size keeps it crisp.
- Custom monster art doesn't get the glowing eyes. If you want monsters to show up in the dark, paint the eyes bright, or ask for an "eyes" layer option.

## Where to change things

| To change | Edit |
|---|---|
| Darkness level, torch length, fire counts, how much darkness hurts | `scripts/game_data.gd`, at the top |
| Skill and item names and descriptions | `scripts/game_data.gd` (`SKILLS`, `ITEMS`) |
| Skill damage, cooldowns, sizes | `scripts/skill_runner.gd` |
| What items actually do | `scripts/player.gd`, in `recalc()` |
| Monster stats | `scripts/enemy.gd`, in `TYPES` |
| Spawn rate, waves, bosses, drops | `scripts/main.gd`, in `_spawn()` and `on_enemy_killed()` |
| Number of chests at the start | `WORLD_ITEM_COUNT` in `scripts/game_data.gd` |
| Screen layout and cards | `scripts/hud.gd` |

## Project layout

```
project.godot          Godot project settings
scenes/main.tscn       The one scene. main.gd builds everything else in code.
scripts/
  main.gd              World generation, spawning, level-ups, light checks
  game_data.gd         Tunable numbers and skill/item definitions
  player.gd            Movement, torch, darkness damage, XP
  skill_runner.gd      The four auto-firing skills
  enemy.gd             Monster behaviour and drawings
  campfire.gd          World campfires and placed fires
  pickup.gd            XP gems, fire kits, food, item chests
  dagger.gd, firebomb.gd, burn_patch.gd, nova_fx.gd   Skill effects
  glow_eyes.gd         Monster eyes that show up in the dark
  dark_tree.gd, ground_chunk.gd                       Scenery
  scribble.gd          Hand-inked drawing helpers
  hud.gd               All on-screen interface
  minimap.gd           The corner map
art/                   Put your PNGs here (see above)
```
