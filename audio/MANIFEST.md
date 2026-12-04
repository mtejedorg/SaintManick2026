# Saint Manick audio: MANIFEST

Engine: godot. Counts at creation: 19 files, 8 placeholders, 2 unwired.
Generators: `tools/audio/generators/`. Config: `tools/audio/audio.json`.
Regenerate and check: see the "Audio" section of the project CLAUDE.md.
Conventions (formats, mastering targets, loop rules): `~/.claude/skills/audiogen/references/conventions.md`.

Columns: **Source** says whether a generator in `tools/audio/generators/` defines this file name.
**State** is `placeholder` when a `PLACEHOLDER.md` lists the file, otherwise `final?` (nobody has confirmed it).
**Wired** is `yes` when the hookup search found something that plays it, `no` when nothing does.
Purpose and Trigger start as TBD: fill them in by hand; wire mode never overwrites this file.

| File | Source | State | Wired | Duration | Purpose | Trigger |
|---|---|---|---|---|---|---|
| `audio/ambience/corporate_interior.ogg` | not from a generator | final? | yes | 30.00 s | TBD | TBD |
| `audio/ambience/industrial_hum.ogg` | not from a generator | placeholder | yes | 30.00 s | TBD | TBD |
| `audio/ambience/neon_market_crowd.ogg` | not from a generator | final? | yes | 30.00 s | TBD | TBD |
| `audio/music/boss_headliner.ogg` | not from a generator | final? | yes | 12.00 s | TBD | TBD |
| `audio/music/zone_corporate.ogg` | not from a generator | final? | yes | 15.00 s | TBD | TBD |
| `audio/music/zone_industrial.ogg` | not from a generator | placeholder | yes | 15.00 s | TBD | TBD |
| `audio/music/zone_neon_market.ogg` | not from a generator | final? | yes | 14.22 s | TBD | TBD |
| `audio/sfx/boss_bar_appear.ogg` | not from a generator | placeholder | yes | 0.60 s | TBD | TBD |
| `audio/sfx/combo_tick.ogg` | not from a generator | placeholder | yes | 0.06 s | TBD | TBD |
| `audio/sfx/dash.ogg` | not from a generator | placeholder | yes | 0.18 s | TBD | TBD |
| `audio/sfx/death_nick.ogg` | not from a generator | placeholder | yes | 1.20 s | TBD | TBD |
| `audio/sfx/enemy_death.ogg` | not from a generator | final? | no | 0.28 s | TBD | TBD |
| `audio/sfx/hit_heavy.ogg` | not from a generator | placeholder | yes | 0.22 s | TBD | TBD |
| `audio/sfx/hit_light.ogg` | not from a generator | placeholder | yes | 0.12 s | TBD | TBD |
| `audio/sfx/jump.ogg` | not from a generator | final? | yes | 0.14 s | TBD | TBD |
| `audio/sfx/land.ogg` | not from a generator | final? | yes | 0.20 s | TBD | TBD |
| `audio/sfx/shield_break.ogg` | not from a generator | final? | yes | 0.50 s | TBD | TBD |
| `audio/sfx/ui_cancel.ogg` | not from a generator | final? | yes | 0.18 s | TBD | TBD |
| `audio/sfx/ui_confirm.ogg` | not from a generator | final? | no | 0.18 s | TBD | TBD |

## Drift

Listed as placeholders in `audio/ambience/PLACEHOLDER.md`, `audio/music/PLACEHOLDER.md`, `audio/sfx/PLACEHOLDER.md` but no such file exists:

- `death_enemy.ogg`
- `enforcer_phase1.ogg`
- `enforcer_phase2.ogg`
- `footstep_concrete.ogg`
- `footstep_metal.ogg`
- `headliner_ambient.ogg`
- `headliner_phase1.ogg`
- `headliner_phase2.ogg`
- `hit_react.ogg`
- `pause_close.ogg`
- `pause_open.ogg`
- `rooftop_wind.ogg`
- `zone_rooftop.ogg`

