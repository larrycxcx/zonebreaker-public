# ZONE BREAKER

A 2D pixel-art run-and-gun in the spirit of classic arcade shooters, with RPG progression and
local two-player co-op. Built with **Godot 4.7** and statically typed **GDScript**.

Fight through a series of zones — a green park, an industrial plant, a neon bar street at night, a
vertical basement shaft and a research lab — each with its own enemies, traps and boss. Levels are layered: floors, ladders
and gaps connect multiple routes, and most segments force a detour (drop down, clear a lower floor,
climb back up) instead of a straight run to the right.

**Status:** 5 of 23 planned stages are playable. See the **[roadmap](ROADMAP.md)** for what is done
and what comes next.

> **About the graphics in this repository**
>
> The game's sprites, tiles, effects, UI font and some music come from third-party asset packs whose
> licenses do not allow redistributing them. **The public repository therefore ships without that art**:
> if you run it, you will see placeholder graphics — coloured blocks for characters and terrain, and
> Godot's default font in the menus. Gameplay, levels and rules are exactly the same.
>
> **The screenshots below show what the actual game looks like** with the art in place.

## Screenshots

**Title screen**

![Title screen](docs/screenshots/1_title.png)

**Shop**

![Shop](docs/screenshots/2_shop.png)

**Stage 2 — industrial zone**

![Stage 2](docs/screenshots/3_stage2.png)

**Stage 4 — basement shaft (vertical climb)**

![Stage 4](docs/screenshots/4_stage4.png)

**Stage 1 boss**

![Stage 1 boss](docs/screenshots/5_stage1_boss.png)

**Stage 3 boss**

![Stage 3 boss](docs/screenshots/6_stage3_boss.png)

## Features

- **Contra-style shooting**: 8-direction aiming, prone/crawl, drop-through platforms, sprint with
  stamina, grenades, and a screen-clearing ultimate.
- **Layered levels** generated from grid maps, with ladders, hydraulic presses, blast gates,
  conveyor belts, breakable crates and explosive barrels that chain-react.
- **Vertical stage**: an only-upward scrolling shaft climb where falling off the bottom of the screen
  costs health.
- **Enemy variety**: patrolling gunners with diagonal fire, chargers, lungers, leapers, armoured brutes
  that take reduced frontal damage, drones, grenadiers and self-destructing bots — plus four bosses
  with distinct patterns and an enraged second phase.
- **RPG progression**: XP and levels, four upgradeable stats (life / attack / defense / speed),
  money, a shop, eight gear slots and level-gated equipment. Progress is kept on death.
- **Local co-op**: two players on one screen, shared camera, revive a downed partner, separate
  progression per player, per-player gamepad assignment.
- **Swappable skin packs**: all visuals, effects, music and sound go through a skin-pack layer, so
  swapping art never changes game rules (enforced by tests).
- **Character roster saves**, three playable characters, stage select and unlocks
  (every stage is listed, the ones not reached yet greyed out).
- **Plays in the browser**: a web build served from a local Kubernetes cluster, with on-screen touch
  controls on phones and tablets.

## Running

Requires [Godot 4.7](https://godotengine.org/) (standard build, not .NET).

```sh
godot --path . --editor   # open in the editor
godot --path .            # play
```

The project starts on the main menu (`scenes/ui/main_menu.tscn`).

### Controls

| Action | Keyboard | Gamepad (Xbox layout) |
|---|---|---|
| Move | A / D or ← / → | Left stick / D-pad |
| Jump | Space / ↑ | A |
| Aim up / down | W / S | Stick or D-pad up / down |
| Drop through platform | Down + Jump | Down + A |
| Prone | Ctrl | LT |
| Sprint | Alt | LB |
| Shoot | J | RT |
| Switch weapon | Shift | RB |
| Ultimate | K | Y |
| Pause | Esc | Start |

### Touch controls

On a touch screen (phones and tablets, in the web build) on-screen controls appear: a floating stick on
the left for moving and aiming, and buttons on the right labelled with what they do — JUMP and FIRE,
plus icons for switching weapon, ultimate, sprint and prone, and a pause button. In menus they turn
into OK and BACK, with delete on the save list and sell / tab buttons in the shop. A full-screen button
sits next to pause (not on iPhone, whose Safari cannot put a page full screen). They hide as soon
as a keyboard or gamepad is used, and never show on a desktop without a touch screen.
The touch controls drive one player, so on a phone the title offers 1 PLAYER only.

### Web build

The game also runs in the browser. `make deploy` exports it, builds an nginx image and deploys it
to the shared local Kubernetes cluster of the [platform](https://github.com/larrycxcx/platform)
repository, at http://zonebreaker.localhost:8088 — see [deploy/README.md](deploy/README.md).
It needs the Godot export templates, Docker, `kubectl` and the platform's cluster (`make up` there).

- **On the LAN** (e.g. from a phone) it is served over HTTPS through the platform's LAN mode, at
  `https://zonebreaker.<lan-ip-with-dashes>.sslip.io:8443`: the Godot web build only starts in a
  secure context, and plain HTTP to a LAN address is not one.
- **Full screen**: browsers allow it only right after a click, tap or key press, so the player asks for it —
  FULL SCREEN on the title screen and in the pause menu, or the touch button. The export is also a PWA:
  added to the home screen it opens full screen in landscape (the way to go full screen on iPhone).
- **Two players** work in a desktop browser with two gamepads, or one gamepad and the keyboard
  (whoever picks 2 PLAYERS on a gamepad is player 1; the keyboard player uses the player 2 keys).
  Browsers only report a gamepad after one of its buttons has been pressed.

## Tests

The project has a plugin-free behaviour test suite (`tests/`, 57 suites, ~52,000 checks). Tests
instantiate real scenes, simulate input and step physics frames, so they catch problems static checks
miss — wrong collision layers, broken jump arcs, stuck AI states, levels that can no longer be
completed.

```sh
# all suites
godot --headless --path . --script res://tests/run_tests.gd

# a single suite, e.g. ladders
godot --headless --path . --script res://tests/run_tests.gd -- ladders
```

The runner exits with code 0 when everything passes. Any `SCRIPT ERROR` during a test counts as a
failure, and each test has a 60-second watchdog.

## Project layout

| Path | Contents |
|---|---|
| `scenes/` | Godot scenes (levels, actors, UI, traps) |
| `scripts/` | Gameplay, AI, UI, RPG and skin-layer scripts |
| `tests/` | Behaviour tests and the test runner |
| `levels/`, `characters/`, `weapons/`, `armor/` | Content resources, discovered by scanning folders (DLC-friendly) |
| `progression/` | Balance data (`balance.tres`) |
| `skins/<pack>/` | Skin packs: sprites, tiles, effects, HUD, music, sound |
| `tools/` | Python asset and level generators (level maps, path checker, sprite/tile/sound builders) |
| `deploy/` | Web build: nginx image (`web/`), Kubernetes manifests (`k8s/`), quota check; driven by the `Makefile` |
| `art_src/` | Original source art and map paintings |
| `docs/screenshots/` | Screenshots of the game with the full art (for this README) |

Levels are not hand-placed: `tools/level_build.py` turns grid maps (`tools/level*_map.py`) into scenes,
and a path checker verifies every level is completable — the exit is reachable, forced detours really
are forced, and chargers never run off into pits.

```sh
python tools/level_build.py          # regenerate all levels
python tools/level_build.py --check  # check only, write nothing
```

## How it was made

This project was developed with AI pair-programming (Claude Code). I directed the game design, level
design and balance, play-tested each step, reviewed screenshots and decided what to change; the AI
assistant wrote most of the code and tests under that direction. Commits are co-authored accordingly.

## License

The source code, tests, tools, level data and our own assets (the placeholder skin in
`skins/default/`, generated by `tools/sfx_gen.py` and `tools/portrait_gen.py`, and the art in
`art_src/`) are released under the **[MIT License](LICENSE)**.

**Not covered by the MIT License:** most sprites, tiles, effects, the UI font and some music are
derived from third-party asset packs (CraftPix). The original packs are not included in this
repository, and those assets remain subject to their original licenses; they may not be reused
outside this project. The screenshots in `docs/screenshots/` show that art and are excluded from the
MIT License for the same reason.

### Public build without the third-party art

The public repository leaves the third-party packs out (`skins/cyberpunk`, `skins/industrial`,
`skins/bar_street`, `skins/basement` and their scenes in `scenes/skins/`). The game is built to cope:

- characters, enemies and effects fall back to the built-in placeholder skin (`skins/default/`),
- level terrain is drawn as plain coloured blocks instead of tiles,
- menus use Godot's built-in font instead of the pixel font,
- gear icons and decorations are simply left out.

Game rules are identical either way — art never changes collision, damage or timing. Tests that check
the art itself skip themselves when it is missing (`GameTest.needs_art()`), and the runner reports how
many were skipped. `tools/export_public.py` produces the public tree from the full one.
