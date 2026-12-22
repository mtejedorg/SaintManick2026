# Saint Manick - Where to find things

A map of the repository for finding the right file fast. It lists what each folder holds and the file to open for common questions. For what the systems *do* read `Documents/CodeArchitecture.md`; for open work read `BACKLOG.md`. If a folder or file is not here, `Glob` for it, then add it.

## "Where is...?"

| Looking for | Open |
|---|---|
| Open work, decisions waiting on the owner | The remote backlog store, project `saintmanick2026` (`/backlog` skill); `BACKLOG.md` is a notice |
| Design rules, numbers, controls, enemies | `Documents/GDD.md` |
| The slice zone by zone | `Documents/VerticalSlice.md` |
| Level One design (not built) | `Documents/LevelOne.md` |
| Architecture contracts, traps | `Documents/CodeArchitecture.md` (traps in the last section) |
| Balance numbers to try before editing `.tres` | `Documents/tools/balance_tool.html` |
| Manual playtest checklist, automated coverage | `TESTPLAN.md` |
| Does this asset already exist? | `ASSETS.md`, then the folder's `MANIFEST.md` |
| Which scripts, scenes, signals and autoloads exist, and who uses what | `PROJECT_MAP.md` (generated; read its first sections, query the rest, see `tools/codemap/README.md`) |
| The beat / tempo engine | `_core/conductor.gd` |
| Global signals | `_core/signal_bus.gd` |
| The death rule, shield, lives | `_core/components/health_component.gd` |
| How a hit is described | `_core/components/damage_info.gd` |
| Run state, currencies, demo flag, checkpoints | `_core/game_manager.gd` |
| Saving and loading the profile | `_core/persistence/save_manager.gd`, `player_profile.gd` |
| Shop upgrades, run boosters (data) | `_core/persistence/shop_upgrades/`, `run_boosters/` |
| Nick's moves, tuning numbers | `characters/player/states/`, `player_tuning.tres` |
| Combo routes (data) | `characters/player/combos/` |
| An enemy's stats and AI | `characters/enemies/<type>/` |
| The camera and the side-scroll / top-down swap | `characters/player/drone_camera.gd`, `camera_states/` |
| The whole slice scene | `levels/slice/vertical_slice.tscn` |
| Encounters, hazards, gates, the elevator, the escape | `levels/components/` |
| Title, pause, options, results, game over | `ui/menus/` |
| HUD | `ui/hud/` |
| Karen's Shop | `ui/shop/` |
| Fonts and the UI theme | `assets/fonts/`, `ui/theme/neon_theme.tres` |
| Shaders, materials, textures | `assets/shaders/`, `assets/materials/`, `assets/textures/` |
| Hit sparks, shock rings, trails, ambient particles | `vfx/` |
| Music, SFX, ambience | `audio/music/`, `audio/sfx/`, `audio/ambience/` |
| Screenshot tools, mesh probes, trigger probe | `tools/capture/` |
| Tests | `tests/cases/` (runner: `tests/run_tests.gd`) |
| The public site | `docs/site/` |
| Project facts for the shared agent roles (the roles live outside the repo) | `.claude/facts/` |
| Project instructions for agents | `.claude/CLAUDE.md` |

## Folders

### Game code
- **`_core/`** - autoloads (`signal_bus`, `conductor`, `save_manager` under `persistence/`, `game_manager`, `hit_stop` under `juice/`, `audio_manager`) plus shared systems: `components/` (health, hitbox, hurtbox, `DamageInfo`, `ComboDef`, enemy combat), `persistence/` (`PlayerProfile`, `ShopUpgrade`, `RunBooster`), `pool/` (object pool), `state_machine/` (the HSM base), `dev/` (the F12 capture helper, debug builds only), `graphics_settings.gd`, `intensity_controller.gd`.
- **`characters/`** - `player/` (controller, `states/`, `camera_states/`, `combos/`, animation controller, `player_tuning.tres`, `nick_animations.tres`), `enemies/` (`bruiser`, `detonator`, `enforcer`, `headliner`, `runner`, `sniper`, plus `enemy_stats.gd`), `shared/` (`CharacterVisual`, `EnemyAnimator`, shared enemy body, repair cell).
- **`levels/`** - `slice/vertical_slice.tscn` (Zones 1-10, the main gameplay scene), `components/` (reusable encounter, hazard and stage pieces), `factory/` (a test scene).
- **`ui/`** - one folder per feature: `hud/`, `menus/`, `shop/`, `theme/`, `transition/`, `vcr/` (the drone-feed overlay).
- **`vfx/`** - effect scenes and scripts, driven by `vfx_manager.gd`.
- **`assets/`** - `shaders/`, `materials/`, `textures/`, `fonts/` that the game loads at runtime.
- **`audio/`** - OGG Vorbis only: `music/`, `sfx/`, `ambience/`. Placeholder tones today. Bus layout: `default_bus_layout.tres` at the root.

### Tests and tools
- **`tests/`** - `run_tests.gd`, `framework/` (runner, base case, autoplay bot, slice harness, typing probe), `cases/` (one file per area). On a push to `master`, a pull request merged into `develop` or a manual run, `.github/workflows/tests.yml` runs the suite on GitHub Actions (Godot 4.6.3 Linux headless) through the shared workflow in `mtejedorg/claude-skills`.
- **`tools/capture/`** - `capture_scene.tscn` renders every zone, HUD and menus at the real drone camera; `probe_meshes.gd`, `mesh_gallery.gd`, `probe_triggers.tscn`.
- **`tools/codemap/`** - pinned install and run notes for `godot-map`, which writes `PROJECT_MAP.md` at the repo root (and a git-ignored `.godot-map/graph.json`).

### Documents and site
- **`Documents/`** - `GDD.md`, `VerticalSlice.md`, `LevelOne.md`, `CodeArchitecture.md`, `tools/balance_tool.html`, and the owner's art and brand files (`.ai`, `.dxf`, `.jpg`).
- **`docs/site/`** - the project site (`index.html`, `mechanics.html`, `tech.html`, `style.css`, `portfolio.json`, `assets/`); it holds a `.gdignore` so Godot skips it. Deployed by `.github/workflows/pages.yml`.
- **Root files** - `README.md` (public front page), `BACKLOG.md`, `STRUCTURE.md`, `TESTPLAN.md`, `ASSETS.md`, `export_presets.cfg`, `project.godot`.

### Art source and archive (not loaded by the game)
- **`2D_Assets/`**, **`3D_Assets/`**, **`AIConcepts/`** - source and generated art; each has a `MANIFEST.md`. The HUD copies the game uses live in `ui/hud/art/` and `ui/menus/art/`, never in `2D_Assets/`.
- **`Animations/`** - Mixamo packs, including the rigged `nick_body_v2.fbx`.
- **`Captures/`** (git-ignored), **`Build/`**, **`Renders_and_Videos/`**, **`old/`** - output and archive. Never edit.
- **`graphify-out/`** (git-ignored) - leftover of the old structure graph, replaced by `PROJECT_MAP.md`; its deletion is BL-058.
