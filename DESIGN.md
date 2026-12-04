# Design

Fill this in as you go. Your partner, future teammates, and the review bot read it
to learn where your project is headed. Replace each _italic prompt_.

## Target

We will create a dragon flying through the clouds collecting whiskey bottles with a cork cap. Ideally the player will feel like they are drunk flying through the sky. Our grid is 48x48.

## Menu choices

Two items from two different groups (see the D4 guide's "The menu" tab).

| Item | Group | Done when (in your words) |
| --- | --- | --- |
| Levels in text files | Language | creating a new level only requires writing in a text file and updating a couple things in main.gd to reflect that there is a new level, three levels have been successfully created this way and testing shows that levels can be loaded and that the game will announce an error if the dragon's starting body cannot be placed at the center of the level |
| Sound As Code | Content | 3 sound effects are created, one just remade from the existing crash sound effect but in build_sfx.py, one that denotes an increase in the score, and one that denotes that the player is picking a level; a separate folder called sfx that contains the .wav files is created and tools has another file called build_sfx.py that does build_art's job, just for sounds |

## Words we use

Each word your project uses, what it means, and where it lives in code. A few are
already here from the starter; keep them accurate as you change things.

| Word | Meaning | In code |
| --- | --- | --- |
| cell | one square of the grid | `Vector2i` |
| session | one run at the game, from the first arrow key until a crash; owns the board and the dragon | `Session` in `core/session.gd` |
| state | current phase of a run: `WAITING` (before first arrow key), `PLAYING`, or `OVER` | `Session.State` in `core/session.gd` |
| steer | handles directional input, starting a `WAITING` session on the first valid arrow key and queuing turns | `Session.steer()` in `core/session.gd` |
| tick | one step of the rules; the dragon moves one cell | `Session.tick()`, `Dragon.tick()` |
| tile kind | what a cell is made of, such as `floor` or `wall` | `Board.TILES`, `TILES` in `tools/build_art.py` |
| piece | one model in the kit: head, straight, turn, tail, bottle | `Kit.Piece`, `PIECES` in `tools/build_art.py` |
| bottle/collectible | corked whiskey bottle the dragon flies over to collect | `Session.collectible` in `core/session.gd`, `build_bottle` in `tools/build_art.py`, `bottle` in `app/main.gd` |
| spawner | picks a random, unblocked, unoccupied cell for the next bottle | `Session.spawner()` in `core/session.gd` |
| growth | grows the dragon by holding the tail for one tick per unit | `Dragon.growth` and `Dragon.grow()` in `core/dragon.gd` |
| score | increases when the dragon collects a bottle | `Session.score` in `core/session.gd`, `score_label` and `crash_label` in `app/main.gd` |
| crash reason | why the run ended (`"wall"` or `"body"`) | `Session.crash_reason` in `core/session.gd` |

## Where things live

- **Rules (`core/`):** `Board` (`core/board.gd`), `Dragon` (`core/dragon.gd`), `Kit` (`core/kit.gd`), and `Session` (`core/session.gd`) are pure `RefCounted` classes with no scene tree, input, or rendering dependencies (`deno task boundary` enforces this). `Session` owns the grid state, collision detection, scoring, and bottle spawning, and `tests/*_test.gd` exercises them headless via `tests/run_tests.gd`.
- **Engine adapter & rendering (`app/`, `main.tscn`):** `app/main.gd` reads directional input (`_unhandled_input`), passes it to `session.steer()`, ticks `session.tick()` on a clock driven by `session.tick_interval()`, positions shared dragon and bottle `MeshInstance3D` nodes, triggers crash particles/shake/SFX, and updates `score_label` and `crash_label`. `app/stage.gd` builds the starry night-sky shader, 3D parallax starfield (`_parallax_stars()`), moonlight, and instanced storm-cloud border tiles.
- **3D art pipeline (`tools/build_art.py`):** Builds `art/dragon_kit.glb` (loaded by `Stage.load_kit()`) and `art/dragon_kit.blend` procedurally in Blender (`bpy`).

## Adding a tile kind

1. Add a row to `Board.TILES` in `core/board.gd` defining its rule properties (e.g., `"solid": false`).
2. Add a builder function (`def build_<kind>(bm): ...`) and register `"<kind>": build_<kind>` in `TILES` in `tools/build_art.py`.
3. Run `deno task art` to regenerate `art/dragon_kit.glb`, then `deno task import` (or `deno task kit`) to verify the piece in Godot. `Stage._init()` in `app/stage.gd` automatically scatters any non-`"floor"` tile kind from `Board` using a `MultiMeshInstance3D`.

## Patterns, and what they bought us

- **Command queue (`Dragon._turns` in `core/dragon.gd`):** Buffers up to `MAX_QUEUED_TURNS` (2) valid turns so two quick arrow presses inside a single tick execute across consecutive ticks without dropping input or reversing into the neck.
- **Type Object (`Board.TILES` in `core/board.gd`, `TILES` in `tools/build_art.py`):** Rules query `board.is_solid(cell)` and `Stage` looks up meshes by kind name instead of branching on specific tile names (Open/Closed Principle: new tile kinds are added in data/builders without editing `Session` or `Stage`).
- **Flyweight (`Stage.load_kit()` in `app/stage.gd`, `meshes` in `app/main.gd`):** Loads each piece `Mesh` once from `art/dragon_kit.glb` and shares it across dragon segments and instanced border tiles (`MultiMeshInstance3D`).
- **Engine/Core Separation (`core/` vs. `app/`, gated by `scripts/check-boundary.ts`):** Keeps rules deterministic and fast to test headless in `deno task test` while `app/` stays a thin adapter.

## One idea we carried over

Keeping a **framework-free `core/` behind a static boundary gate** (`deno task boundary` via `scripts/check-boundary.ts`), carried over from Demo 3's TypeScript boundary check:

- **The problem:** When rules directly touch engine nodes, input singletons, or screen APIs, logic scatters into rendering callbacks and cannot be unit-tested without running the full game scene.
- **The practice:** All simulation rules live in `core/` (`Board`, `Dragon`, `Kit`, `Session`) and communicate state outward (`state`, `score`, `crash_reason`, `collectible`), while `app/` only forwards input and renders state.
- **The mechanism:** In TypeScript, module imports let us enforce boundaries on the import graph; in GDScript, `class_name` globals are project-wide, so `scripts/check-boundary.ts` scans `core/*.gd` text to enforce `extends RefCounted` (or `Object`/`Resource`/another `core/` class) and reject engine symbols (`Node`, `Node3D`, `Input`, `get_tree`, `$Path`, etc.). It became easier to run headless tests directly with `godot --headless --script res://tests/run_tests.gd`, while relying on code review to catch subtle rule drift into `app/`.

## Sources we relied on

Claims about how Godot or Blender behaves, checked against the documentation for the
versions we run (Godot 4.7, Blender 5.2). Add a row when a decision depends on one.

| Claim | Source (link) | How we checked it |
| --- | --- | --- |
| Principled BSDF `Emission Color` and `Emission Strength > 1` export via `KHR_materials_emissive_strength` in glTF 2.0 | Blender `io_scene_gltf2` (`materials.py` / `emission.py`), [Blender glTF 2.0 Manual](https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html) | Inspected Blender 5.2's `io_scene_gltf2` (`KHR_materials_emissive_strength` in `materials.py` & `emission.py`) and rebuilt `art/dragon_kit.glb` with `deno task art` |
| `AudioStreamWAV` (`FORMAT_16_BITS`, `encode_s16`) and `Shader` (`shader_type sky`) compile and run under `gl_compatibility` | Godot 4.7 API (`AudioStreamWAV`, `Sky` shader) | Verified with `deno task import`, `deno task build`, and headless `main.tscn --quit-after 3` runs with 0 script/shader errors |
