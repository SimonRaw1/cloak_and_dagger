# Cloak and Dagger

A roguelike survival game (in the "survivors" style) made in **Godot 4**, where
**light is your lifeline**. The world is dark. Your torch slowly burns down,
monsters close in, and you choose on every level-up between getting stronger
and keeping your light alive.

![Screenshot](docs/screenshot.png)

This is a playable prototype. All of the art is placeholder drawing done in
code, in a scratchy hand-inked style, so you can swap in your own art later.

## How to run it

1. Download **Godot 4.8**, the standard version, from <https://godotengine.org/download>.
2. Open Godot, click **Import**, and choose this folder's `project.godot`.
3. Press **F5**, or the ▶ button at the top right. Pick a class on the menu (only the **Rogue** is playable for now) and press **Start run**.

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | WASD / arrow keys | Left stick |
| Place a fire | E / Space | A |
| Pause / help | Esc / P | Start |
| Pick a level-up card | 1-4 or click | D-pad + A |
| Reroll level-up spells | R | Y |
| Restart after dying | R | |
| Resume | Pause screen: **Resume** (or Esc / P again) | Start |
| Back to the class menu | Death screen: **Main menu**. Pause screen: **Main menu** asks "Are you sure you want to end your current run?" first (**Yes, end run** / **No, keep playing**; Esc also backs out) | |

The level-up screen shows each choice as a card: icon, rarity, name, and "New spell" or "Upgrade", with NEW in the corner for a spell you don't have yet. The card you point at lifts and glows in its rarity's colour. Along the bottom are the spells you have; hover one to see what it does and the upgrades it has. See `docs/level_up.png`.

## How the game works

- **Your torch** lights a circle around you. It burns down over about 95 seconds (`TORCH_BURN_MULT` in `game_data.gd`), and the circle shrinks as it does.
- **Darkness hurts.** When your torch is out and you aren't near any light, you lose 5 health a second. From 5:00 into the run that goes up by 25% of the starting amount, and again every 2 minutes after (6.25 at 5:00, 7.5 at 7:00, 8.75 at 9:00...). Stay in the dark more than 15 seconds and it doubles every 5 seconds you stay there (`dark_dps` in `game_data.gd`).
- **World campfires** (the ones with a ring of stones): you start beside one, and the rest are scattered across the map. How many depends on the area (see **The map** below), and they are always at least 750 px apart:
  - Getting close to any fire **instantly restokes your torch to 100%**.
  - Its light keeps the darkness from hurting you, but it **doesn't stop monsters**. You can't hide at a fire; you still have to fight.
  - They burn for 5 to 10 minutes, then go out for good, so the map gets darker as time passes. Their flames shrink as their fuel runs down, so you can see which fires are about to die. A campfire only burns while you're within a few screens of it: far-off fires wait for you.
- **Fire kits**: press E to build a small fire of your own. You stand still for 1.5 seconds while a ring above your head fills up (moving cancels it and you keep the kit; `FIRE_PLACE_TIME` in `game_data.gd`). Like a campfire, it gives light and **restokes your torch to 100%** when you're close, but it burns out sooner. You start with none: the only way to get one is from monsters, and monsters drop them now and then (Bugs 0.1%, Wolves 0.5%, Brutes 1%, Night Horrors 10%).
- **Monsters** are hard to see in the dark: you mostly spot their glowing eyes until they reach your light. The Night Horror boss first appears at 3:00, then every 4 minutes.
- **Bristle Flies**: big hairy flies with black bristles: a big, long front section with two small wings and a small flat stub behind (90 health, 25 contact damage, 8 XP). They never come in the steady spawns, only in **fly swarms** at set times: ten swarms (4:00, 5:00, 9:00, 12:00, 14:00, 16:00, 21:00, 23:00, 26:00, 28:00 with 1, 3, 5, 6, 3, 4, 7, 5, 8, 11 flies; Fly swarms table on the Spawning tab), then from 32:15 a swarm every 2:15 for the rest of the run, 10 flies and one more each time. Their speed never settles: it drifts between 120 and 160 px a second, and every 2-6 s a fly darts at 180 px a second for 1.5 s (`FLY_*` in `game_data.gd`, the `Fly swarm` entries in `SPAWN_EVENTS`).
- **Marble Sentinels** guard the Moonlit rocks: a pale marble figure with two legs, two arms, a triangle head and a torso of three separate triangles (500 health, 25 contact damage, a quarter of the knockback, 40 XP, and always a Moonsilver when it dies). Every Moonlit rocks area has one (20% chance of two); it walks about anywhere in its area but always at least 400 px in from the edge. Come within 400 px while you're in the Moonlit rocks and it chases you (145 px a second) until you leave the Moonlit rocks yourself; then it walks back to where it started and heals to full. While chasing, 2 s in and then every 8 s when you're within 450 px, it **charges** like the Night Horror: scrapes the ground twice (0.75 s, no path shown), then runs 1000 px straight at where you were, hitting for 35 and stunning you for 1 s. The charge always stops short of the Moonlit rocks' edge, so it can't carry itself out and reset. Killed ones stay dead for the run. Numbers are `SENTINEL_*` in `game_data.gd` and `sentinel` in `Enemy.TYPES`.
  - **Bugs** (crawlers) have 14 health and **wolves** (hounds) 18 at the start, so each takes 2 Thrown Daggers (12 damage). Every full minute, all monsters get 25% more health.
  - **Being hit**: after any monster hits you, nothing can hit you for 0.25 seconds (`HIT_SAFE_TIME`), and the same monster can't hit you again for 1 second (`SAME_MOB_HIT_GAP`), whichever attack it uses. So one monster hits at most once a second, but a crowd can hit up to 4 times a second.
  - **Wolves** always run at a fixed 158, slower than every class, so you can just outrun them. Crowds of monsters can't push them any faster.
- **Spawning is a fixed schedule**, the same every run however fast you kill:
  - **Steady spawns** follow a table of time windows (`SPAWN_WINDOWS`): each window says how many mobs spawn together, how often, and what percent of them are each monster. Spawns come in bigger groups every few seconds rather than a trickle: it starts at 5 Bugs every 5 seconds (60 a minute) and climbs to 87 mobs every 3 seconds (1740 a minute) from 30:00, which it keeps for the rest of the run, with more Brutes as it goes (half of them from 30:00). A group size can be a fraction (6.67); the leftover part carries over to the next spawn, so the mobs per minute come out exact. The mix is exact, not random (60/40 means 6 of every 10, spread evenly). The Spawning tab of the design sheet holds the same table.
  - **Timed spawns** arrive all at once at set times: a Bug swarm of 6 from 1:00 every 2 minutes and a Wolf pack of 3 from 2:30 every 3 minutes (each growing by the same number every time), and a Night Horror from 3:00, every 4 minutes. Bosses have their own Bosses tab on the design sheet (stats, timings and mechanics). The Night Horror has four mechanics (`horror_mechanics.gd`, numbers in `GameData.BOSS_MECHANICS`): **Shadow Cloak**, from 15 s after it wakes and every 25 s, spreads a 150 px pool of true darkness round it for 4 s (solid black inside a purple outline, with only the glowing eyes of the monsters in it showing; you and the Horror stay visible), and other monsters inside count as in the dark (light-only spells can't target them, even in torch or campfire light) and move 10% faster; and **Eye Beams**, every 20 s when you come within 150 px, it stops, its eyes flare and a bright line on the floor shows the beam's path for 0.55 s, then it fires a beam from all three eyes, meeting at one spot just in front of it, that runs out fast along the line (2400 px a second) to 60 px past where you were when it started casting (400 px at most), then chases you at 142 px a second (just under your base speed) for the rest of 6 s, however far you get from the Horror; the first run out hits for 40 and the chasing beam for 20, at most once a second either way, and it leaves a path of purple flame (15 a second while you stand in it, lasting 3 s); and **Moonfall**, as soon as the beam starts chasing you (every 20 s at most), twelve moons fall, one every 0.5 s, on random spots within 250 px of you (every other one aims at where you'll be when it lands if you keep running the same way, the rest at where you are now), each shown first by an 80 px purple circle on the ground for 1.2 s, hitting for 45 if you're still inside when it lands; and **Charge**, from 10 s after it wakes and every 15 s, when you're within 540 px and the beam isn't firing, it rears back and scrapes the ground twice (0.5 s, kicking up dust, with a red lane on the ground showing its path), then charges 540 px straight on, hitting for 30 and stunning you for 1 s (you can't move) if it catches you. It stops dead at the first tree or rock it touches. Any monster pinned against trees or rocks for 1.5 s (trying to move but getting nowhere) hops to the nearest open spot with a clear way to you, or is moved back near you if there's none (`_check_stuck` in `enemy.gd`). Later Horrors scale all these damages like their contact damage. Night Horrors start at 1300 health (Bugs 14, Wolves 18, Brutes 120, Bristle Flies 90) and each new one is stronger by more than the last: the 2nd has 40% more than the 1st, the 3rd 50% more than the 2nd, the 4th 60% more, and so on (instead of growing every minute like other monsters). Other monsters gain 25% of their starting health every minute, 35% a minute from 6:00, 50% a minute from 15:00 and 60% a minute from 25:00 (`MONSTER_GROWTH`; about 2.6x at 6:00, 5.9x at 15:00, 11x at 25:00). Their hits get harder by a set 10% of their starting damage every full minute, whatever their health does (`MONSTER_DAMAGE_PER_MINUTE`): a Bug hits for 4 at the start, 4.4 at 1:00, 6 at 5:00, 10 at 15:00 and 16 at 30:00 (Wolves 8, Brutes 16 to start). Night Horrors instead hit harder with each one, by 65% of their health growth (`BOSS_DAMAGE_SHARE`): from 20 up to about 51 for the 4th. Add new ones to `SPAWN_EVENTS` in `game_data.gd`.
  - At most 350 monsters are alive at once. Anything past that waits and comes in as soon as there's room, so killing slowly means they pile up.
- **Drops** are set per monster (`TYPES` in `enemy.gd`): Bugs 2% health orb, 0.5% food, 0.1% fire kit; Wolves 4% orb, 1.5% food, 0.5% kit, 1% lodestone; Brutes 8% orb, 5% food, 1% kit, 2% lodestone (no item chests from any of them). Picking up a **lodestone** pulls every XP gem, health orb and piece of food within 4000 px to you (`MAGNET_RANGE`); the Night Horror always drops an orb, food and a chest. A health orb heals 5% of your max health and food heals 10% of it (`HEALTH_ORB_HEAL`, `FOOD_HEAL`; food healing bonuses multiply the food heal).
- **Pickup range** starts at 243 px for every class (`BASE_PICKUP_RANGE`; it was 270). XP gems inside it fly to you.
- **Level-up**: you get 3 cards from your class's spells: a new spell while you still have a free slot it can go in (see Slots), or an **upgrade card** for a spell you have (see below). Once all 5 slots are full, you only get upgrade cards. Below the cards is **Reroll**, which swaps the 3 choices for a new random set, and beside it a smaller orange **Restoke Torch** button (press T), which refills your torch instead of taking a card, so taking it means giving up a spell. You get 3 rerolls per run, shared between spell and item choices (press R or click).
- **Items** come from **chests**. Thousands are hidden in the darkness across the map: how many depends on the area, and they are at least 700 px apart, away from where you start and never in a campfire's light. Each area also has its own **chest luck**, which makes rarer cards likelier (Moonlit rocks have the best, 2.4, then Ruins, 1.8; Areas tab). Every Night Horror drops one too. Only a faint glint gives them away until your light reaches them. Walk within 80 px and the lid swings open with a metal clank; the item choice comes up 0.4 s later. Walking onto a chest offers 3 cards: new items while you have a free item slot, or upgrade cards for items you have.
- **The map** is a huge island, made at random for every run. It takes about 16.5 minutes to walk from one side to the other (`WORLD_WALK_MINUTES`), both ways, and you start in the middle, so you can't explore it all in one run. A rocky cliff with water beyond it runs all round the edge.
  - It is split into **areas** of about 4 screens across. Areas meet along soft, uneven edges where the ground colour changes, with the odd clump of trees or rocks along them (12% of the edges; `WORLD_BORDER_CLUMPS`). Every area can be reached. Each area type looks different and has its own amount of campfires and chests, its own chest luck, its own clumps of obstacles and its own lone trees or rocks dotted about: **Clearing** (you always start in one), **Grassland** (lots of lone trees), **Deadwood** (clumps of dead trees), **Rocky flats** (boulder piles), **Ruins** (pale ground filled with ruined buildings: broken walls with doorways, rubble and lone broken pillars; few fires, but the best chests) and the rare **Moonlit rocks** (dark purple rocks under sparkling moonlight, hardly any campfires, but **moon beams**: standing in one keeps the dark from hurting you like a fire does, but it never refills your torch; rich chests, and a Marble Sentinel carrying its Moonsilver; always extra large, about twice the size of other areas, from its `grow` in `AREAS`). Moonlit rocks and Ruins are the rare areas (1.7% and 7.4% of all areas): they never appear within 2 areas of the one you start in (`RARE_AREA_KEEP_OUT`), so you have to travel to find them. **Old camps** are found inside the other areas: cold fire rings, lean-tos and crates, sometimes with a campfire still burning. **Chests** are drawn a bit bigger than life with a gold lid and little sparkles that glitter in your light, and open when you come within 80 px of them: the lid swings back with gold light and a burst of sparkle (about 0.65 s), then the item choice comes up (`CHEST_PICKUP_RANGE`). **Crafting components** slide to you like XP once you're within 90 px (`COMPONENT_PICKUP_RANGE`), and Lodestone Charm and Forager's Bag pickup range push that further. **Moonsilver** is carried by the **Marble Sentinels**: each Moonlit rocks area has one and a 20% chance of a second (`_place_moonsilver`), and each always drops one when it dies. None lies on the ground in the Moonlit rocks. **Notifications**: what you pick up shows halfway between the top message and your head; swarms, packs and bosses just above that. **Campfires** are spread evenly, not dropped at random: each area type lays its own grid over the map, sized from its campfires per square on the sheet (about 3,200 px apart in Grassland, 2,900 in Clearings), and puts one fire in each grid square that falls in that area, moving it to nearby open ground if the spot is blocked. So the common areas have a fire every two or three screens, and the counts match the sheet. Fires are never closer than 750 px (`WORLD_FIRE_SPACING`), including the ones at old camps. All of this is set in `AREAS` and `SITES` in `scripts/game_data.gd`, from the Areas tab of the design sheet.
  - Obstacles are worked out on a grid of 64 px cells, so clumps of trees and rocks have rounded, ragged edges rather than squares, and the dark ground under them fades out softly. There is always a way between open patches: the middle of open ground is never closed off.
  - Only the part near you is built at any time, and it is built a little at a time as you walk, so the huge map stays fast. Whatever happened to campfires and chests far away is remembered.
  - Nobody can cross the obstacles, neither you nor monsters. Monsters that can see you charge straight at you; when something is in the way, they follow the shortest path round it (a path map that updates as you move), so obstacles slow a chase but won't trap them. Thrown spells fly over them. Lone trees and rocks block the way too, but they're always spaced so there's room to pass.
- **Death screen**: says what killed you, then recaps the damage you took in the last 10 seconds, one row per source (each monster type, each Night Horror attack, the darkness, beam flames) with a bar, the number of hits (or "over time" for the darkness and flames) and the health it took; the final blow is in red. The player keeps the log (`damage_log`, `RECAP_SECONDS` in `player.gd`); every `take_hit` and `hurt` call names its source.
- **Crafting components** (for permanent upgrades crafted at the Camp): twigs, stones, plant fibre, flint, resin, glass, iron and so on lie on the ground beside some **debris**: fallen branches, grass clumps, stone piles, dead stumps, abandoned camps, rubble, and silver glints (a 1 in 200 chance at each ruined building). Debris is everywhere and drawn big so it stands out, but only about 1 in 4 pieces has components beside it (Silver glints always do). Each area has its own mix (Rubble in Ruins, Stumps in Deadwood, Stone piles in Rocky flats, Abandoned camps at Old camps). Walk over a component to pick it up; a soft pale ring under each one marks it. Monsters drop some (Bug Chitin, Wolf Fang, Brute Bone, Shadow Essence from the Night Horror), 15% of chests have an Ember Stone beside them, and every fire leaves Ash when it burns out. Everything you pick up is saved straight away and kept even if you die. A list down the right side of the screen shows each component you've picked up this run and how many, with names coloured by rarity; the game over screen lists them too. Rare ones (Ember Stone, Moonsilver, Shadow Essence) glint in the dark; Ember Stone and Shadow Essence show on the minimap once seen (Moonsilver never does). Debris and loot are set in `DEBRIS`, `COMPONENTS` and `MONSTER_COMPONENTS` in `game_data.gd`, from the Debris and Crafting Components tabs of the design sheet.
- **Speed cap**: however much boots, crafted bonuses, Shadow Frenzy and the rest add up to, you never move more than 60% faster than your class's base speed (`MAX_SPEED_BONUS`). Once your move speed (boots and crafted bonuses) reaches the cap, move speed cards (Quick Boots' Move speed and Speed after being hit, Night Cloak's and Shadow Frenzy's move speed) stop coming up. Movement is also done in small steps, so a long frame can't carry you through a tree or rock.
- **Where you can't walk**: clumps of trees, rocks, walls and cliffs have a dark floor, and each side where they meet walkable ground is lined with small stones, so a gap between trees that looks passable but isn't is plain to see. Where two clumps touch only corner to corner, their dark floors meet at the corner and close it, so there's never a squeeze that you fit through but monsters can't follow. Lone trees and rocks stand on plain ground. What stops you is pulled in from each open side to fit what's drawn (MapLayout.INSETS): most at the top, since trees and rocks stand near the bottom of their square and you can walk up behind them; a little at the sides and bottom (more for thin dead trees, barely any for wide rocks). Sides between two blocked squares stay put, so clumps have no gaps.
- **Minimap** (bottom right): shows the land around you, about 4,000 px across, and moves as you move, with you as an arrow in the middle pointing the way you last moved: area colours, what you can't cross, the cliffs and the water. Campfires show as little orange flames (grey once burnt out), and fires you build as orange dots until they go out. A chest is marked with a gold square once any light has shone on it, and stays marked until you pick it up, so you can come back for ones you missed. When a chest you've seen is off the minimap, a gold arrow on its edge points the way (the nearest 5). Monsters are never shown.
- **Loading screen**: pressing Start run (or Play again) shows a loading screen while the world is built: a torch-orange bar with a flame on its leading edge, the percent, and a new message every 0.9 s ("Gathering bugs...", "Sharpening daggers...", "Waking the wolves..."). The map and its fires, chests and sites are built on a background thread (`MapLayout.generate` and `WorldChunks.populate` report their progress) while the game scene loads on another, then the run starts with that world (`Main.pre_chunks`). Running `main.tscn` directly still builds its own world.
- **Settings** (the cog in the top right of the main menu): a volume slider for every sound (kept between sessions in `user://settings.cfg`), and, for testing, a Reset all crafting button that throws away every crafted upgrade and every component you've collected (press it twice to confirm).
- **Debug: start at the boss** (small button under Start run, for testing the Night Horror): the run starts at 2:50, 10 s before the first Night Horror, as if you'd played that long (Bug swarms and Wolf packs already counted, monsters as strong as at 2:50). First you go through the normal level-up screens for levels 2 to 6 (level 6 is your Ultimate), then 2 Item Found screens. Change `DEBUG_BOSS_LEVEL`, `DEBUG_BOSS_ITEMS` and `DEBUG_BOSS_LEAD` in `game_data.gd`.
- **The Camp** (from the main menu): craft permanent upgrades from the components you've gathered, kept for every run after. Every upgrade is shown from the start with a pip for each of its levels and what its next level gives (once fully crafted, what it gives in all), but only the next level's recipe is shown; the one after appears once that level is crafted. Each ingredient shows how many you have (green when you have enough). **Undo** takes an upgrade down one level and gives back that level's components minus half of each, rounded down: a single rare part always comes back, but of 2 you lose 1. The upgrades (from the Crafting Recipes tab, `RECIPES` in `game_data.gd`): Padded Clothes (+10 max health a level), Chitin Plates (+2 armour), Bone Charm (+10% food healing), Whetted Edge (+5% damage with everything), Fang Necklace (+2% crit chance), Prismatic Stone (5% cooldown reduction, sharing Time Stone's 60% cap), Sturdy Handle (+5% torch burn time), Clear Lantern Glass (+4% torch light), Kindling Bundle (+1 fire kit at the start of each run), Fire Powder (campfires heal you 2 / 5 / 10 health a second), Light Boots (+3% speed a level, +5% at level 4), Forager's Bag (+10% pickup range), Scholar's Lens (+5% XP), Lucky Stone (+1 reroll each run) and Second Satchel (+1 item slot). Crafted levels are saved with your components (`Stash`).
- **Class stats**: each class has its own movement speed, HP, max HP gained per level, health regen (while in light), armour (% less damage from monster hits), crit chance (% of spell hits that crit), crit damage (% of normal damage a crit deals) and starting torch radius (how far a full torch lights: Rogue 250 px, Fire Lighter 280, Survivalist 230). The Rogue has 170 speed, 100 HP, 0.25 health a second regen, 5% armour, 10% crit chance and 160% crit damage. Every class gains 1 max HP each level-up (`hp_per_level`; you're healed by the same amount, and Hearty Stew's Max health cards multiply it too). The two classes still to come are placeholders at 165 speed and 100 HP (Fire Lighter 0.25 regen, Survivalist 1); the Fire Lighter has no armour and 0% crit chance, the Survivalist 20% armour and 5% crit chance, both with 150% crit damage. Light Armour adds armour on top. Whetstone adds crit chance on top, and its Crit damage cards raise the class's crit damage. Wolves run at a fixed 158, so keep every class faster than that.
- **Slots**: 5 spell slots, 1 **Ultimate** slot (edged in gold) and 5 item slots (Second Satchel, crafted at the Camp, adds a 6th). The **5th spell slot**, set a little apart from the first 4, only takes a **defence, movement or utility** spell (Smoke Bomb, Night Cloak, Blur and Shadow Step for now; `UTILITY_TYPES` and each spell's `type` in `game_data.gd`). The first one you learn goes there; any more go in the normal slots like other spells. So you can have at most 4 attack spells.
- **Levelling** (the Levelling tab of the design sheet): going from level L to L+1 needs (16 + 2 × L + L^2.3) × 2 XP, rounded down; level 1 to 2 needs 5 × 2 = 10. That's 10, 49, 69, 96, 133, 179, 235 … (the steep curve makes late levels much slower). Monsters give Bugs 2, Wolves 6, Brutes 12, Bristle Flies 8, Marble Sentinels 40 and Night Horrors 300 XP. The numbers are `XP_FIRST`, `XP_BASE`, `XP_PER_LEVEL`, `XP_CURVE` and `XP_LEVEL_MULT` in `game_data.gd`.

### Range: your light is your reach

- **Direct attacks** aim at one monster: **Thrown Daggers, Backstab and Poison Darts**. They can only target monsters **inside your torch light**, so a bigger light means a longer reach. When your torch is out, they can't fire at all. The exact reach is 85% of the light's radius, the clearly lit part (`LIGHT_REACH` in `game_data.gd`).
- **Area spells** don't target anyone: **Shadow Blades, Fan of Knives and Smoke Bomb**. They can reach past the edge of your light.

### Upgrade cards and rarity

Spells and items don't have fixed levels. Each one has up to 5 things you can upgrade (damage, cooldown, number of blades and so on). Every upgrade card names one of them and has a rarity:

| Rarity | Chance | Percent upgrade (e.g. Cooldown Reduction 8-12%) | Count upgrade (e.g. +1 blade) |
|---|---|---|---|
| Common | 37% | rolls the range (8-12%) | +1 |
| Uncommon | 29% | ×1.3 (10.4-15.6%) | +2 |
| Rare | 19% | ×1.7 (13.6-20.4%) | +1 and an Uncommon of another upgrade, or +2 and a Common of another |
| Epic | 10% | Rare, plus a Common or Uncommon of another upgrade | +2 and an Uncommon of another |
| Legendary | 5% | Rare on two different upgrades | +3 and a Common of another |

- Some counts are **capped at +2 per card** (extra Daggers, Backstab Targets, Darts). Above that, a card stays at +2 and adds another upgrade instead.
- **"First card" upgrades** (for example Smoke Bomb's damage in smoke) switch the effect on the first time you take them. After that, they upgrade by a percent like any other.
- **Legendary-only upgrades** (Spreading poison, Cloaked attack, Spreading flame) only show up on Legendary cards, once each.
- **What a percent means.** Most percent upgrades grow a stat relative to what it is now: +10% damage on 20 damage makes 22. That covers damage, radius, duration, speed, healing, fuel, cooldowns and drop rates ("+6% more food drops" means food drops 6% more often than before). Stats that are a percentage themselves add percentage points instead: crit chance, crit damage, dodge, double cast, armour, cooldown reduction, slows, "X% faster" bonuses and the Glass Lantern's full-size threshold. Those cards show the old and new value, e.g. "+5% dodge chance (10% → 15%)". Armour tops out at 80% and cooldown reduction at 60%.
- How often each rarity appears is set by `RARITIES` in `game_data.gd`; the Uncommon/Rare multipliers are `PCT_MULT`. The rules are in `scripts/upgrades.gd`.
- The slots in the corner show how many upgrade cards each spell or item has taken (+3 and so on).

### Rogue spells

| Spell | Range | What it does |
|---|---|---|
| Thrown Daggers | Light | Throws a dagger at the nearest monster in your light. You start with this. |
| Shadow Blades | Area | Two shadow blades circle you, cutting anything between you and their tips, even monsters right on top of you. Their reach is fixed at 82 px: more blades, items and area upgrades never make the circle bigger. Each hit knocks a monster back 10 px (Knockback cards push 15-20% further; Brutes and the Night Horror go a quarter as far). |
| Backstab | Light | Stabs the strongest monster in your light for heavy damage: bosses first, then the highest max health. |
| Poison Darts | Light | Poisons a monster in your light for 10 damage a second over 4 seconds. It goes for the monster with the highest max health (bosses first) that isn't poisoned yet, then the next highest; one with a dart already on its way counts as poisoned. Only when everything in light is poisoned does it pick the strongest poisoned one. Each dart flies after its own monster and passes through any others in the way. |
| Fan of Knives | Area | Every 4 s, throws 20 knives out all around you, 14 damage each. It has no Knives card. (Shadow Blades' Blades card: 1 blade, then 2, 3 at Legendary.) |
| Shadow Step | Area | Every 6 seconds while you're moving, you dash 187 px the way you're going in a lunge (0.43 s, fast then easing in), leaving fading purple afterimages and cutting every monster you pass through for 22 damage. You take no damage of any kind (monsters or darkness) during the dash and for 0.5 s after it. The dash goes through monsters, trees and rocks, but if the spot it would land on is blocked (a rock pile, a grove, water) it stops at the furthest point along the way with room to stand (`MapLayout.dash_target`), so it can never leave you stuck inside anything. Upgrades can leave a trail of blades behind you (90% of the dash's damage a second, for 2 seconds) and make the dash longer (Range). |
| Smoke Bomb | Area | When you're hit, drops smoke. Monsters in it lose you and run out of it. |
| Blur | — | When a monster hits you, no monster can hit you for the next 1 second: touches, charges, beams, moons and the Night Horror's flames all miss (the darkness still hurts). You shake into pale blue copies while it lasts, and its icon counts down. Ready again 6 seconds after the hit that set it off. Upgrades: Duration, Cooldown. Its 1 second starts after the 0.25 seconds of safety every hit gives, so you're safe for 1.25 seconds in all. |
| Night Cloak | — | Every 10 seconds you vanish for 1 second (its icon shows the seconds left, and its cooldown starts when you reappear): your light goes out and monsters wander off. While hidden you don't start new attacks (unless you get the Legendary **Cloaked attack**), but nothing is wasted: Shadow Blades keep cutting, anything already running (Blade Storm, Dagger Rain, Nightfall, Toxic Cloud, Shadow Frenzy) carries on, and cooldowns keep counting down. A spell that's ready while you're hidden fires the moment the cloak ends. |
| Dagger Grenade | Light | Every 5.5 s, lobs a grenade at the strongest monster in your light. It bursts into 20 tiny daggers (16 damage each) that fly out 150 px. The burst hits the monster it lands on once, for one dagger's damage; the daggers then fly out past it (so a tough target can't soak them all up), each hitting the first other living monster it meets, in light or dark. Several can hit the same one, but once a monster has taken enough to die the rest fly on past it. Upgrades: Damage, Daggers (3-5 at Common, 6-8 at Uncommon), Cooldown, Pierce, Radius. |
| Razor Wake | Area | Every 4.5 s while you're moving, throws a spiked mat down just behind you, lying across your path (110 px long, 30 px deep), so whatever chases you has to cross it. Monsters on it take 18 damage a second for 4 seconds, light or dark. Upgrades: Damage, Cooldown, Size (grows length and depth), Duration, and the Legendary Barbed card (monsters on the mat slowed 30%). Waits while you stand still. |

### Rogue ultimates

At **level 6** the level-up offers 3 of these 6 ultimates instead of spells. At **levels 11, 16, 21, 25 and 30** it offers 3 upgrade cards for your ultimate instead (same rarity rules as spells). Ultimates cast on their own when monsters are near; "Light" ones need a monster inside your light.

| Ultimate | Range | What it does | Cooldown |
|---|---|---|---|
| Blade Storm | Area | For 4 seconds, knives fly out all around you without stopping, 15 damage each. | 25 s |
| Assassinate | Light | Strikes the 5 strongest monsters in your light for 60 damage each. Legendary **Execute**: monsters left under 25% health die. | 25 s |
| Nightfall | Light | For 5 seconds, monsters in your light are slowed by 40% and take 20 damage a second. | 15 s |
| Toxic Cloud | Area | A poison cloud (200 px radius) around you for 6 seconds: 30 damage a second to monsters inside. | 22 s |
| Dagger Rain | Area | A soft 150 px pool of pale light appears on the strongest monster in your light (bosses first, then highest max health) and daggers rain into it: 10 a second for 2 seconds, 25 damage each, each one landing on a monster in the circle. The circle stays where it was cast for the whole rain and keeps hitting anything inside, even if that spot falls into darkness. Upgrades: damage, Cooldown Reduction, daggers per second (20-30%), radius (10-15%) and duration (+1-2 seconds). | 28 s Its one-time Gathering rain card makes the rain pull in every drop lying in its circle (it replaces the Damage card). |
| Shadow Frenzy | — | For 6 seconds, all your other spells recharge twice as fast. | 35 s |

The ultimate levels are `ULT_LEARN_LEVEL` and `ULT_UPGRADE_LEVELS` in `game_data.gd`; the ultimates themselves are in `ULTIMATES`.

The Fire Lighter's **Ember Nova** and **Firebomb** are still in the code, waiting for that class to open up. The Survivalist has no spells yet.

### Items (passive, found in chests)

| Item | Who | Effect |
|---|---|---|
| Polished Reflector | Any | Your torch light reaches 10% further (so direct attacks reach further too). |
| Ember Pouch | Any | Campfires heal you 0.5 health a second. Its cards raise the healing. |
| Quick Boots | Any | Move 5% faster. Its Speed after being hit card makes you 20% faster for 1.5 s after a hit. |
| Hearty Stew | Any | +10 max health, and you heal while standing in light. |
| Lodestone Charm | Any | Pick things up from 10% further away. |
| Flint and Steel | Any | Gives you a fire kit now. Fire kits drop 25% more often and take 20% less time to place. |
| Glass Lantern | Any | Your light stays full size until your torch is down to 70% fuel, and your torch burns 10% longer. |
| Light Armour | Any | +2 armour. Its Burn attackers card sets monsters that hit you on fire for 6 damage. |
| Time Stone | Any | All your cooldowns are 10% shorter. |
| Amplifier Glass | Any | The range/radius of all area of effect abilities (Fan of Knives, Smoke Bomb, Toxic Cloud, Dagger Rain) is 10% bigger. |
| Shimmer Cloak | Any | 5% chance to dodge a monster's hit. Its cards add 4-6 points. |
| Pitch Pot | Any | Campfires you place deal 10 damage a second to monsters in their light. |
| Twin Mirror | Any | Attack spells (Thrown Daggers, Backstab, Poison Darts, Fan of Knives, Dagger Grenade) have a 10% chance to cast twice. Its cards add 5-8 points. |
| Whetstone | Rogue | Blade and dagger spells deal 10% more damage. Its Damage card raises both together. |

Each item's 5 upgrades and their amounts are in `ITEMS` in `game_data.gd`, and in the Items tab of the design sheet.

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
| Darkness level, torch length, fire counts, how much darkness hurts, how far direct attacks reach | `scripts/game_data.gd`, at the top |
| Classes: base stats (speed, HP, HP per level, regen, armour, crit chance, crit damage), spells and ultimates | `CLASSES` in `scripts/game_data.gd` |
| Ultimates, and the levels that offer them | `ULTIMATES`, `ULT_LEARN_LEVEL`, `ULT_UPGRADE_LEVELS` in `scripts/game_data.gd` |
| How fast you level up | `XP_FIRST`, `XP_BASE`, `XP_PER_LEVEL`, `XP_CURVE`, `XP_LEVEL_MULT` in `scripts/game_data.gd` |
| Sound effects: files, volume, pitch variation | `SOUNDS` and `SFX_VOLUME_DB` in `scripts/game_data.gd` (files go in `sounds/`) |
| Spell and item names, starting numbers and upgrade amounts | `SKILLS` and `ITEMS` in `scripts/game_data.gd` |
| Rarity chances and multipliers | `RARITIES` and `PCT_MULT` in `scripts/game_data.gd` |
| How rarities build a card | `scripts/upgrades.gd` |
| How spells behave | `scripts/skill_runner.gd` |
| What items actually do | `scripts/player.gd`, in `recalc()` |
| Monster stats | `scripts/enemy.gd`, in `TYPES` |
| Wolf speed, wolf spawn rate, health growth per minute, health orb chance, pickup range | `scripts/game_data.gd`, at the top |
| Spawn rate per time window, monster mix, and timed spawns (swarms, packs, bosses) | `SPAWN_WINDOWS` and `SPAWN_EVENTS` in `scripts/game_data.gd` |
| Drop chances and XP per monster | `TYPES` in `scripts/enemy.gd` |
| Map size, area size, clumps along area edges | `WORLD_WALK_MINUTES`, `WORLD_AREA_SIZE` and `WORLD_BORDER_CLUMPS` in `scripts/game_data.gd` |
| Each area type: how common, campfires, chests, chest luck, obstacles, lone trees or rocks, moon beams, colour | `AREAS` in `scripts/game_data.gd` (Areas tab in the sheet) |
| Old camps and ruined buildings: where, how many, chests, debris | `SITES` in `scripts/game_data.gd` (Sites table on the Areas tab) |
| How ragged clump edges are | `SHAPE_NOISE` in `scripts/map_layout.gd` |
| Debris per area and what lies beside it; component drops from monsters, chests and fires | `DEBRIS`, `MONSTER_COMPONENTS`, `CHEST_EMBER_CHANCE`, `FIRE_ASH` in `scripts/game_data.gd` (Debris tab) |
| How far apart chests and campfires are | `CHEST_MIN_SPACING` and `WORLD_FIRE_SPACING` in `scripts/game_data.gd` |
| Screen layout and cards | `scripts/hud.gd` |

## Project layout

```
project.godot          Godot project settings
scenes/menu.tscn       Class menu (the first scene)
scenes/main.tscn       The game. main.gd builds everything else in code.
scripts/
  main.gd              World generation, spawning, level-ups, light checks
  menu.gd              Class selection and Start run
  loading.gd           Loading screen: builds the world on a background thread with a progress bar and rotating messages
  game_data.gd         Tunable numbers, classes, spells, items, rarities
  upgrades.gd          Upgrade cards: rolling rarities and applying them
  player.gd            Movement, torch, darkness damage, XP
  skill_runner.gd      The auto-firing spells
  enemy.gd             Monster behaviour and drawings (each kind is drawn once per run into small pictures, so hundreds of monsters stay fast)
  campfire.gd          World campfires and placed fires
  pickup.gd            XP gems, fire kits, food, item chests, crafting components
  debris.gd            Debris on the ground (branches, stone piles, rubble...) that components lie beside
  moonbeam.gd          Moon beams and ground sparkles in the Moonlit rocks
  stash.gd             Crafting components you own and upgrades you've crafted, saved between runs; crafting and undo
  camp.gd              The Camp screen (from the main menu): craft and undo upgrades
  settings.gd          Saved player settings (master volume)
  ui_sound.gd          The click every button plays
  dagger.gd            Thrown daggers, knives and poison darts
  slash_fx.gd, blade_trail.gd, smoke_cloud.gd          Rogue spell effects
  ult_fx.gd            Dagger Rain, Toxic Cloud and Nightfall effects
  grenade.gd           Dagger Grenade: the lobbed grenade and its burst
  horror_mechanics.gd  Night Horror mechanics: Shadow Cloak, Eye Beams, Moonfall, Charge
  razor_wake.gd        Razor Wake: the spiked mat
  firebomb.gd, burn_patch.gd, nova_fx.gd               Fire Lighter spell effects
  glow_eyes.gd         Monster eyes that show up in the dark
  spell_icon.gd        Icons for spells, ultimates and items (drawn in code), and their tooltips
  sfx.gd               Plays sound effects listed in GameData.SOUNDS
  map_layout.gd        Makes the random world (areas, 64 px obstacle cells, sites, cliffs, water) and handles collision with it
  world_chunks.gd      Builds the world near you as you walk; remembers campfires, chests, debris and components
  nav_field.gd         Path map that leads monsters round obstacles to you
  fountain.gd          A stone fountain (from the old hand-drawn map; not used for now)
  dark_tree.gd, ground_chunk.gd                       Scenery
  scribble.gd          Hand-inked drawing helpers
  hud.gd               All on-screen interface
  minimap.gd           The corner map
art/                   Put your PNGs here (see above)
```

## Sound

Every button plays a short click: menus, the Camp, level-up and chest cards, pause and game over (`ui_sound.gd`). The keys that pick a card, reroll, take the torch or restart click too.

Thrown Daggers play a hard steel-on-stone hit once per cast, when the first dagger hits a monster (casting 2 or more daggers still plays it once). Its pitch varies a little each time.

Poison Darts play a short whoosh the same way: once per cast, when the first dart hits, a little quieter than the dagger.

Shadow Blades play a quiet wet splat every time a blade cuts a monster: one of 10, picked at random. Because that happens so often, it plays at most once every 0.08 seconds and never more than 2 at once, and it never cuts off other sounds.

Smoke Bomb plays a quick heavy swing into a thud as the smoke drops (2 seconds, once).

Near a lit campfire you hear a quiet crackle that loops. It is loudest within 90 px of the fire and fades out by 320 px (`near` and `far` in `SOUNDS`).

Your torch makes a very quiet flame sound all the time. It gets quieter as the fuel runs down and stops when the torch goes out.

Blade Storm uses the same blade sound, quieter, on every volley (every 0.15 seconds) plus an overlapping copy, so it sounds like each blade flying out. It keeps at most 4 going at once and restarts its own oldest one rather than cutting off other sounds.

Dagger Rain plays a quick scrape of a long blade every time one of its daggers lands, plus (4 times in 5) an overlapping copy a few hundredths of a second later, so the whole rain rattles until the last dagger is down. Like Blade Storm, it keeps at most 4 going at once and restarts its own oldest one rather than cutting off other sounds.

A chest plays a short mechanical clunk (`chest_open`) as its lid swings open.

The Night Horror's Moonfall plays a clock's tock as each moon lands. A moon lands every 0.5 seconds, so the attack ticks like a clock.

Fan of Knives plays a blade sound as it's thrown: 4 overlapping copies a few hundredths of a second apart, each at a slightly different pitch, so it sounds like a flurry of knives.

Night Cloak plays a quick flip of cloth when you vanish and a short rustle of cloth when you reappear.

A monster's hit landing on you plays a punch to the body: one of 4, picked at random so repeats don't sound the same (`"variants"` in `SOUNDS`). Backstab plays a wet splat once per cast.

The sounds come from Epidemic Sound and are licensed to the project owner, so the files are **not in this public repo** (see `.gitignore`). They are being replaced one by one with sounds from the free Sonniss #GameAudioGDC 2024 and 2026 bundles (marked in the table below): its licence allows them in the game, sold or free, with no credit, but not handing out the raw files, so those stay out of the repo too. Without them the game runs silently. To add them on another computer, download them from Epidemic Sound with the owner's account, save each as uncompressed 16-bit PCM WAV, and put them in `sounds/`:

| File | Clip (Epidemic Sound unless it says Sonniss) |
|---|---|
| `sounds/dagger_hit.wav` | **Bluezone** BC0297 Stone Impact: "stone_impact_steel_bar_01_010" (from the **Sonniss GDC 2024** bundle, at the old clip's loudness) |
| `sounds/ui_click.wav` | **Sonniss GDC 2024**: "UI_Select_Plastic_05", Doex Studio Qantum UI (the first of its 3 clicks) |
| `sounds/fan_knives.wav` | Weapons, Knife, Sharpen Blade, Single |
| `sounds/cloak_whoosh.wav` | **Sonniss GDC 2026**: "CLOTHFlp_Action Inventory Open Flip Cloth Canvas Bag Slide Light 02" (at the old clip's loudness) |
| `sounds/cloak_end.wav` | **Sonniss GDC 2026**: "FOLYClth_ClothMovement29" from Foley T-Shirt (its first 0.3 s, a short fade at the end, at the old clip's loudness) |
| `sounds/blade_hit_1.wav` to `_10.wav` | **Sonniss GDC 2024**: "GOREFlsh_Flesh Drops on Floor 03", Justsoundeffects Gore Mini Pack (10 of its splats, each cut out on its own, 0.28 s, at about the old clip's loudness) |
| `sounds/smoke_bomb.wav` | **Sonniss GDC 2026**: "SWSH_SWING IMPACTS Quick Heavy Weapon Swing To Thud Impact Var 01" (its first 2 s, a 0.15 s fade at the end, at about the old burst's loudness) |
| `sounds/fire_crackle.wav` | **Sonniss GDC 2026**: the same campfire recording as the torch, a later part (1:07 to 1:33), made into a 24 s loop at the old clip's loudness |
| `sounds/torch_loop.wav` | **Sonniss #GameAudioGDC 2026 bundle** (not Epidemic Sound): "24 Campfire, Dropping Fresh Pine Branches in Fire, Crackling, Sizzling Strong, Close 02". 13 s of its steady crackle (0:22 to 0:35), the last second faded into the start so it loops, brought down to 48 kHz 16-bit, at the old torch clip's loudness with only the sharpest pops softened. |
| `sounds/poison_hit.wav` | **Sonniss GDC 2026**: "Woosh Sweep Slide Infographics Basic" (its first 0.32 s, the rest is silence; at the old clip's loudness) |
| `sounds/player_hit_1.wav` to `_4.wav` | **Sonniss GDC 2026**: "FGHTImpt_4 x Punch, Body 02" (its 4 punches, each cut out on its own, at most 0.85 s, all at the old clips' loudness) |
| `sounds/eye_beam.wav` | **Sonniss GDC 2026**: "DSGNSynth_Scifi Loop Ship Reactor Synth Layer Layered Saw Buzz" (its first 12 s, at the old clip's loudness; plays from the start for as long as the beam fires) |
| `sounds/moonfall_1.wav` to `_9.wav` | **Sonniss GDC 2024**: "CLOCKTick_ClockMultiReverseReverb58", InMotionAudio Sinister Textures 3 (each tock cut out on its own, with 0.2 s of its swell before and 0.9 s of echo after) |
| `sounds/chest_open.wav` | **Sonniss GDC 2026**: "MACHMech_Mechanism Counting Machine Interact Loose Container Short 01" (at the old clip's loudness) |
| `sounds/dagger_rain.wav` | **Sonniss GDC 2026**: "METLFric_SWING SCRAPE Swift Melee Weapon Swing With A Long Blade 14" (its first 0.45 s, the scrape itself, at the old clip's loudness) |
| `sounds/backstab.wav` | **Sonniss GDC 2026**: "WOODImpt_Hit Blood Spill Splat Wood Impact Light Hit Squelch Small Thump 03" (at the old clips' loudness) |

## Making a build to share

The Windows export preset is set up (`export_presets.cfg`): one .exe with the whole game packed inside. Install the export templates once (Godot: Editor → Manage Export Templates → Download and Install), then Project → Export → Export Project, or from a terminal:

```
Godot_v4.8-stable_win64.exe --headless --path . --export-release "Windows Desktop" export/CloakAndDagger.exe
```

Zip the .exe and send it. The `export` folder is kept out of git. The build includes the Epidemic Sound clips on this computer.

### itch.io, with updates for testers

Testers who install the game with the **itch app** get each new version automatically: the app updates the game while it's closed. `tools/itch_push.ps1` builds Windows and Linux and pushes them with [butler](https://itch.io/docs/butler/) to the `windows` and `linux` channels, tagged with the game's version (`application/config/version` in `project.godot`, shown in the title menu's bottom left corner).

One-time setup: set `ITCH_TARGET` in `scripts/game_data.gd` to the page as `username/game-name`, put butler in `..\butler`, and run `..\butler\butler.exe login` once. Then, for each release:

```
.\tools\itch_push.ps1 1.4.5
```

That sets the version to 1.4.5, builds, and pushes (only the changed parts upload). Commit `project.godot` afterwards. When an exported build opens the title menu, it asks itch which version was pushed last; if it's newer, it shows **Update available** with **Quit to update** and **Later**. Offline, or with no `ITCH_TARGET`, it skips the check.
