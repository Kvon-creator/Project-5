# Project 5

A top-down roguelite bullet-hell in Godot 4. Fight through 8 locked rooms,
graze enemy bullets to charge a Shockwave, beat the boss in room 8.

**Team:** K'von Gates · Daryl Watkins-Mattocks · Jarman
**Design:** [`GDD.pdf`](GDD.pdf) — the source of truth for every number here.

---

## Status

**Playable, every GDD mechanic in** (branch `kvon-mechanics`, 13 Nov, cut
from `backup-game`). Open it and you can walk, aim, shoot, graze, fire the
Shockwave, clear waves, walk through a door and reach the boss.
K'von's two mechanics (Environmental Combat, Room-Based Combat) and Jarman's
two (Combat Rewards, Enemy Adaptation) are implemented to the GDD. Daryl's two
have a simple working version marked `# PREVIEW(Daryl)` in their scripts;
those are placeholders for the owner to replace, not the final design. The
GDD constants above them are untouched. All ten layouts are in (seven are graded, mirrored and
fixture-shaped variants of the two painted references), and the boss has
three phases.

The characters and props are the **reference paintings themselves**, cut
out and scaled by `pipeline/cutout_refs.py`; two of the rooms are the
painted references. The Blender pipeline and its 8-direction renders are
still in the repo, one switch away (`SPRITE_SET` in `pipeline/make_scenes.py`).

Start here: **[`docs/VISUAL_SCAFFOLD.md`](docs/VISUAL_SCAFFOLD.md)** — who owns
what, how to read a stub, and the decisions made along the way.

---

## Running it

Open `project.godot` in **Godot 4.4 or newer** (tested on 4.7.2).
`scenes/Main.tscn` is the main scene.

The game opens in the **Home Base** *(not in the GDD)*, a safe room
outside the run: walk through either back door to enter the dungeon, or a
side door for the **Training Hall**, an 8-step tutorial (move, fire, dodge,
graze, Shockwave, barrels, items) played with the real mechanics against
practice foes that never fight back. You cannot die in the hall and can
leave by its side doors at any time; leaving reloads the base, so nothing
from training comes with you. Losing or winning a run also returns you to
the base. (`scripts/Training.gd`; `GameManager.start_in` picks where Main
starts, and the test harnesses set it to `"run"`.)

WASD to move, mouse to aim, hold left-click to fire, Q for the Shockwave
once the graze meter is full. Clear the waves, walk up to a door, repeat;
room 7 is the Elite Court, room 8 is the Ink Scribe. SPACE dodges (see
below). Once you have found them: E throws a bomb, R stills time, F plants
a Sentinel Quill, and holding then releasing right-click looses the Quill
Lance.

**Dodge and hitboxes** *(not in the GDD; proposed numbers in
`scripts/Dodge.gd`)*. SPACE dodges 110 px along your movement (or your aim
when standing still), with 0.3 s of i-frames and a 0.8 s cooldown. While the
i-frames last, nothing hurts you and enemy shots pass straight through you,
so a shot you dodge through counts as a graze (+5) once it leaves your
graze band; a shot still inside you when the i-frames end hits you then.
Bullets hit an invisible rectangle around each character's visible sprite
(`scripts/SpriteHitbox.gd`); the knight's leaves out his staff. Walls, cover
and traps still meet the small circle at each character's feet.

**Items** *(not in the GDD; every number in `scripts/Items.gd` is proposed)*.
Each cleared room offers two items; walk over one and the other crumbles.
Elites drop one 30% of the time, and standard enemies drop a heart 5% of
the time while you are hurt. The GDD's damage shell every 5th kill is
unchanged and comes on top.

| Item | Kind | Effect |
|---|---|---|
| Phoenix Seal | life | +1 life (max 3): falling revives you at 50 HP, clears nearby shots |
| Heart of Ink | heal | +25 HP |
| Shadow Step | ability | upgrades the dodge: 160 px, 0.36 s i-frames, 0.5 s cooldown |
| Blot Bomb | ability | E: ink bomb at the cursor, 35 damage in 90 px, sets off barrels, 7 s cooldown |
| Warding Pages | ability | two orbiting pages eat enemy shots, then rest 1.2 s |
| Inkling | ability | an imp familiar that shoots the nearest foe (5 damage) |
| Split Nib | attack | three shots in a 24 degree fan, 5 damage each |
| Bodkin Nib | attack | shots pierce two foes |
| Seeking Ink | attack | shots home in |
| Mirror Ink | attack | shots bounce off walls twice |
| Ember Ink | attack | hits burn for 4 x 3 damage |
| Storm Quill | attack | hits arc to a foe within 140 px for half damage |
| Quickened Hand | attack | +35% fire rate |
| Leaden Nib | attack | +50% damage and knockback, -20% fire rate |
| Stilled Hourglass | ability | R: foes and their shots run at 30% for 3 s; grazes pay double; 15 s cooldown |
| Quill Lance | ability | hold right-click 0.9 s, release: a lance (20-60 damage) through every foe and enemy shot in line, stops at walls; 3 s cooldown. You walk at 60% while drawing it |
| Sentinel Quill | ability | F: a quill turret at the cursor, 6 damage every 0.3 s for 7 s; 14 s cooldown |
| Spilled Inkwell | ability | each dodge leaves a pool for 3 s: foes in it move at 45% and take 4 every 0.5 s |
| Echoing Margin | ability | every graze fires a seeking dart (8 damage) at a foe |
| Vengeful Vellum | ability | when hit: enemy shots within 90 px vanish and 12 shots (8 damage) burst out |
| Reflecting Psalm | ability | the Shockwave turns every shot it erases into a seeking shot of yours (10 damage) |
| Spatter Ink | attack | foes you kill burst into 6 droplets (6 damage) |
| Crescendo Nib | attack | holding fire ramps fire rate up to +70% over 2 s |

The second set (from Stilled Hourglass down) is built to feed the core
loop rather than sit beside it: three of them pay out on a graze, a dodge or
a Shockwave, and the Quill Lance makes you stand in the fire to charge it.
The game-wide slow is one static, `TimeInk.enemy_scale`, which `Enemy.gd`
and `EnemyBullet.gd` multiply their delta by. Tests:
`tests/AbilitiesTest.tscn`.

The mechanics come from the genre: Isaac's tear effects, Gungeon's dodge
roll and extra lives, Hades' chain lightning and dash. The icons are
game-icons.net glyphs (CC BY 3.0, see [`CREDITS.md`](CREDITS.md)), set
into painted medallions by `pipeline/item_icons.py`. The medallion's shape
tells you the kind of item: a round seal is a life or heal, a diamond is an
ability, a hexagon changes your shots.

**Rooms and obstacles** *(the GDD asks for 10 layouts; there are now 16,
and the obstacles below are not in the GDD)*. Six more layouts are graded,
mirrored versions of the two painted references, made the same way as rooms
4-10 (`pipeline/cutout_refs.py --rooms room_11 ...`). Each has its own
arrangement in `layouts.json`:

| Room | Look | Layout |
|---|---|---|
| Flooded Cellar | cold slate | five ink pools across the floor, two tome pillars |
| Candle Vault | hot amber, mirrored | two rows of great candles form a nave, a vent erupts down the middle |
| Binding Room | sepia | two chevrons of tomes, a pool at the back, vents in both front corners |
| Sunken Rotunda | the round arena, cool | its two upper ink stains are live vents, the lower two are pools; three pillars |
| Ash Archive | ember | burnt stacks scattered about, two vents and a pool |
| Drying Room | pale, mirrored | a cross of tomes around a pool, candles at the back |

A layout can list three new kinds of obstacle:

- `"fixtures": [[x, y, kind]]`: the kind is `tome` (as before), `stack` (a
  tall pillar of two stacks) or `candle` (a great guttering candle, cut out
  of the painted reference by `pipeline/obstacle_props.py`). All stop feet
  and bullets.
- `"ink_pools": [[x, y, radius]]`: anyone wading through, knight or enemy,
  moves at 55%. Bullets fly over (`scripts/InkPuddle.gd`).
- `"geysers": [[x, y]]`: a vent that erupts every 4.5 s after a 1 s Blood
  Rust warning: 15 damage to the knight (a dodge's i-frames cover it), 30 to
  enemies as a **trap** kill, so luring a crowd onto one pays double energy
  (`scripts/InkGeyser.gd`).

**The boss.** 1,200 HP, three phases by health:

| Phase | HP | Patterns |
|---|---|---|
| I | 100-66% | slow rings of 12, aimed three-shot between them |
| II | 66-33% | + a two-armed ink spiral; opens by scribbling two hares into being, and again every 8 s (max 4) |
| III | 33-0% | rings of 16, aimed five-shot, faster spiral, and a lunge every 5 s (15 damage) |

Each phase change fires a ring, flashes the scribe, shakes the room, and
gives it 0.8 s of invulnerability. Its minions die with it.

Before pushing, run the checks that were run on every commit of this preview:

```bash
python3 pipeline/check_gdscript.py                 # static GDScript check
godot --headless --path . --quit-after 150         # must print no errors
godot --headless --path . res://tests/MechanicsTest.tscn      # grazing + Shockwave (Daryl)
godot --headless --path . res://tests/KvonMechanicsTest.tscn  # rooms + environment (K'von)
godot --headless --path . res://tests/ItemsTest.tscn       # item checks
godot --headless --path . res://tests/DodgeTest.tscn       # dodge, i-frames, hitboxes
godot --headless --path . res://tests/AbilitiesTest.tscn   # new abilities, pools, vents, fixtures
godot --headless --path . res://tests/HomeBaseTest.tscn    # base, the whole tutorial, into room 1
godot --path . res://tests/Screenshot.tscn         # saves build/shots/*.png
```

`KvonMechanicsTest` plays a whole 8-room run and then sets up each barrel, cover
and trap case, printing PASS or FAIL per GDD rule for Environmental Combat
and Room-Based Combat; it exits non-zero if any rule fails.

`godot --path . res://tests/NewRoomsShots.tscn` does the same for the six
new rooms, saving `build/shots/new_room_NN.png`.

The last one opens a window for a few seconds, drives the knight with fake
input, and saves frames you can hold up against `docs/reference/`.

## Playing it in a browser (GitHub Pages)

`docs/index.html` is a web build of the game. With GitHub Pages set to serve
the `/docs` folder of a branch (repo Settings -> Pages -> Deploy from a
branch), the game is playable at `https://kvon-creator.github.io/Project-5/`.

The build is a snapshot: rebuild it after changing the game, then commit the
`docs/index.*` files.

```bash
godot --headless --path . --export-release "Web" docs/index.html
```

That needs Godot's export templates installed and an `export_presets.cfg`
with a preset named `Web` (not in the repo, per `.gitignore`): threads off,
because GitHub Pages cannot send the headers a threaded build needs;
`*.json` in the include filter, because the room manifest is read as a plain
file; and `docs/*, build/*, pipeline/*, tests/*` excluded.

## Re-rendering the art

All art is generated from Blender scripts, so it can be re-rendered from
scratch and tweaked in version control rather than in a binary file.

```bash
./pipeline/render_all.sh          # render every asset  (~10 min)
python3 pipeline/check_anchor.py  # measure against the anchor asset
python3 pipeline/make_scenes.py   # regenerate scenes/*.tscn
```

Requires Blender 4.2+ (tested on 5.0.1). `check_anchor.py` and
`make_scenes.py` need only Python 3 — no packages.

## Layout

```
pipeline/   Blender render scripts + the scene generator
assets/     Rendered sprites and the TileSet  (generated)
scenes/     Godot scenes                      (generated)
scripts/    One script per GDD architecture box
docs/       Handoff notes
```
