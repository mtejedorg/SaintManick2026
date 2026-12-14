# Architecture audit facts: Saint Manick

Read by the `audit` skill's architecture specialization (`<audit>/architecture/GUIDE.md`).
Created and checked by the `setup` skill. Every `## ` section below is required; write `none`
where a section does not apply yet. The checks are in `audit-architecture/checks.json` next to
this file; no baseline is saved yet (save the first one with `--save-baseline` once Maestro has
seen the counts).

## Stack and scope
Godot 4.6.3 (Forward+), GDScript only. A 3D project filmed by a constrained camera (2.5D). Single player; no networking. Autoloads in `_core/` (`SignalBus`, `Conductor`, `SaveManager`, `GameManager`, `HitStop`, `AudioManager`, debug-only `SiteCapture`).
- Source to judge: `_core/`, `characters/`, `levels/`, `ui/`, `vfx/` (`.gd`, `.tscn`, `.gdshader`). Ignore: `old/`, `Build/`, art and output folders. `tests/` and `tools/` only to see what is pinned.

## Rule documents
- Structure map: `STRUCTURE.md` (hand-kept) and the generated `PROJECT_MAP.md`; freshness check: `"$USERPROFILE/.venvs/godot-map/Scripts/godot-map.exe" . --no-trees --check` (exit 1 = stale; regenerate without `--check`). `PROJECT_MAP.md` is about 80k characters: grep its `## ` headings or use `--who`.
- Rules: `Documents/CodeArchitecture.md`, sections 1-14 (cite as `CA <n>`); the locked-contract summary, the Godot gotchas and the design rules in `.claude/CLAUDE.md`. The rules carry no IDs and no enforcement field yet: the first audit should propose IDs and say, per rule, which test or check enforces it (or NONE). Lens criteria: none written yet; use the lenses below. Stale lines: none listed.
- State: the backlog (`/backlog` skill; open work, owner decisions) and `git log`; MemPalace wing `saint-manick` for the why.

## Lenses
| Lens | Agent | Rule areas | Finding prefix |
|---|---|---|---|
| Conductor and beat-driven systems | code-architect | CA 7 | BEAT |
| Signals and events (SignalBus for global events only) | code-architect | CA 5 | EV |
| State machines (player, enemies, camera) | code-architect | CA 4, CA 9 | SM |
| Combat contract, physics layers, deferred work | qa-reviewer | CA 10, CA 13, CA 14 | COMBAT |
| Data-driven design, persistence, pooling | code-architect | CA 6, CA 11, CA 12 | DATA |

## Gates
- Tests: the validation protocol in `.claude/CLAUDE.md` (console binary `C:\Users\MARCO\Tools\Godot\Godot_v4.6.3-stable_win64_console.exe`; `test -x` it first; import, two smoke runs, `--script tests/run_tests.gd`, then the error grep). Proof: exit 0, zero grep hits, tests at least 200 and never fewer than before (808 on 2026-12-11; the `test_methods` check counts them).
- Engine processes: two Godot instances are fine for tests and smoke runs; never two `--import`s.
- Files that are not yours: `old/`, `Build/`, `Renders_and_Videos/` (never edit); any file another session has dirty.

## Fix limits
No change to the locked contracts of `Documents/CodeArchitecture.md` or to the design rules of `.claude/CLAUDE.md` without Maestro (that is a design change, not a fix). No balance value change (the `.tres` configs). `levels/slice/vertical_slice.tscn` is CRLF: preserve its line endings. `editor/export/convert_text_resources_to_binary=false` and `import/blender/enabled=false` stay as they are.

## Live check
- Build: the export gate in `.claude/CLAUDE.md` (`--export-release "Windows Desktop" "Build/SaintManick_Demo/SaintManick.exe"`, then smoke the exe for the title and with `-- --start-run`).
- Exercising paths: the slice smoke run fires the Zone 1 encounter; `tools/capture/capture_scene.tscn` renders every zone, HUD, menus and the character lineup (read the PNGs); `tools/capture/probe_triggers.tscn` proves the player body trips the triggers.
- Log lines to count: the validation grep (`SCRIPT ERROR`, `Parse Error`, `Compile Error`, `Failed to load`, `SHADER ERROR`, `Failed loading resource`, `No loader found`, `Blender path`, `clash`, `renamed`, `already in the scene`, `Load Error`) and any warning beyond the three known exit-time audio-leak lines.
- Machine state: none known.

## Project pitfalls
- A missing console binary once produced a fake-clean pipeline (the error went to the grep, exit 0): `test -x` first.
- A single failing importer aborts the whole import queue with exit 0.
- Every executor round so far needed corrections a green test gate did not catch: audit DONE claims by grep or log.
- The full trap list is `Documents/CodeArchitecture.md` section 14 and the gotchas in `.claude/CLAUDE.md`.

## Page
Title "Saint Manick Architecture Audit"; previous grades: none (no architecture audit yet; earlier rounds were game audits through round 4, Oct 2026).
