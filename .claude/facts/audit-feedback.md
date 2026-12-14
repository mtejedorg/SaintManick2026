# Feedback audit facts: Saint Manick

Read by the `audit` skill's feedback specialization (`<audit>/feedback/GUIDE.md`). Created and
checked by the `setup` skill. Every `## ` section below is required; write `none` where a section
does not apply yet.

## Stack
Godot 4.6.3, Forward+, GDScript, Control-node UI with `ui/theme/neon_theme.tres`. Single player, no networking. The world's rhythm comes from the `Conductor` (`SignalBus.beat` / `downbeat`); the player is never beat-validated.

## Capture
- Command: `"$GODOT" --path "$PROJ" res://tools/capture/capture_scene.tscn -- --out=res://Captures/<name>/` (renders every zone at the real drone camera plus HUD, menus and a character lineup; the window flashes about 40 s; `Captures/` is git-ignored). Read the PNGs.
- Each side: the player (Nick) and the enemies acting on him; the capture freezes the scene (CA 14), so check whether the state you need is among its shots before relying on it.
- Adding a shot: `tools/capture/capture.gd`. It never fires `zone_entered` (atmosphere comes from `apply_zone`), so anything driven only by `zone_entered` shows its Zone 1 state; `hud_full_state` waits 0.6 s for the boss card. It prints `CAPTURE OK|FAIL <path> <w>x<h>` per shot and `CAPTURE_RUN_DONE <status>`; there is no per-state gameplay log line yet.

## Gate
- Tests: the validation protocol in `.claude/CLAUDE.md` (import, two smoke runs, `--script tests/run_tests.gd`, the error grep); tests at least 200 and never fewer than before (808 on 2026-12-11). Known flakes: none listed.
- Editor open: two Godot instances are fine for tests and smoke runs; never two `--import`s.

## Where feedback lives
- Presentation: `ui/hud/` (`hud.gd`, `ability_bar`, `hud_hints`, `input_overlay`, `low_hp_vignette.gdshader`, `zone_title_card`), `_core/juice/hit_stop.gd`, `vfx/`, `characters/shared/character_visual.gd`.
- Tuning constants: `Resource` configs (`.tres`), no magic numbers (CA 6). Colours: no palette asset yet; colour language in `Documents/CodeArchitecture.md` section 14 (magenta and amber floor rings mean telegraph, spawn or shock ring) and the neon-rim art direction in `.claude/CLAUDE.md`. Words: in the scenes and scripts (no text table).
- The rule for feedback: signals over direct calls, `SignalBus` for global events only (CA 5); damage flows one way (CA 10). Brief rule: none.
- Design docs: `Documents/` (GDD.md, VerticalSlice.md, LevelOne.md). State: the backlog (`/backlog` skill). Player-facing reference to keep in sync: none.

## Files that are not yours
`old/`, `Build/`, `Renders_and_Videos/`; any file another session has dirty.

## Graphics
- Render tiers: Forward+ with the game's graphics presets high, medium and low (the capture tool's benchmark mode prints `BENCH preset=...` frame times per zone); check a new effect under each preset. Hable filmic tonemapping with `tonemap_white` 6: judge HDR tints by capture, drive them through script exports.
- Screen-effect pipeline already built: `ui/hud/low_hp_vignette.gdshader` (screen vignette); `assets/shaders/vcr_overlay.gdshader` (VCR overlay, `hint_screen_texture`). Unshaded materials ignore EMISSION in 4.6: over-bright albedo makes unshaded VFX bloom.
- Bits in use:

| Kind | Bit | Owner |
|---|---|---|
| none recorded | - | - |

## Project pitfalls
- Never pause the whole tree from a tool (CSG never rebuilds, cameras never move: black frames); freeze actors with `process_mode = DISABLED`.
- Legacy HUD PNGs in `2D_Assets/UI_and_Menus/` are full 1920x1080 canvases; the HUD uses the cropped copies in `ui/hud/art/`.
