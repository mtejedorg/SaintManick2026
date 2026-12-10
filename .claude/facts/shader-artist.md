# Shader-artist facts: Saint Manick

## Tools and limits
- Godot 4 `.gdshader` and VisualShader. Allowed tools: Read, Edit, Write, Glob, Grep, Bash (Godot headless parse check).
- Do not configure WorldEnvironment or lighting (`render-pipeline-artist`) or place particle nodes (`vfx-artist`; provide custom particle shaders on request).
- Shader types: spatial (3D characters, environment), canvas_item (2D UI, sprite flash, scanlines, screen distortion), particles (non-standard GPUParticles3D behaviour), sky (if `render-pipeline-artist` asks).
- Target 60fps on a mid-range GPU.

## Folder and library
- Shaders live in `res://assets/shaders/`. Check the folder (and `ui/hud/`) for what actually exists; some names differ from the planned library below.
| Planned shader | Type | Purpose |
|---|---|---|
| `hit_flash` | Spatial | Albedo to white for N frames on hit |
| `neon_rim` | Spatial | Fresnel coloured rim, cyan/magenta by faction |
| `dissolve_death` (exists as `death_dissolve`) | Spatial | Noise dissolve on death, top to bottom |
| `hologram` | Spatial | Scanlines, fresnel, chromatic aberration for holographic enemies |
| `outline` | Spatial | World-space outline for targeted/interactable objects |
| `scanline_hud` | CanvasItem | CRT scanline HUD overlay |
| `forcefield` | Spatial | Rim-based intersection glow for energy shields |
| `neon_emissive` | Spatial | Pulsing emissive for neon tube props |
| `screen_distortion` | CanvasItem | UV distortion for parry impact |

## Header on every shader
```glsl
// shader: [name]
// type: spatial | canvas_item | particles
// perf: [low|medium|high]
// used_by: [materials/nodes using it]
```
Uniforms always have defaults; document driven parameters in a comment above the declarations.

## Faction rim colours (match render-pipeline bloom targets)
- Nick cyan `vec3(0.0, 0.96, 1.0)`; enemy magenta `vec3(1.0, 0.0, 0.67)`; boss amber `vec3(1.0, 0.70, 0.0)`; neutral white.

## Hit flash (use this everywhere)
```glsl
// fragment()
vec3 final_color = mix(ALBEDO, vec3(1.0), flash_intensity);
ALBEDO = final_color;
EMISSION = vec3(1.0) * flash_intensity * 2.0; // HDR bloom on flash
```
Driven from GDScript with `material.set_shader_parameter("flash_intensity", 1.0)` and a Tween to 0.

## Performance
- Max 4 texture samples per fragment for mobile-safe shaders.
- No `if` inside `fragment()`; use `mix()` / `step()`.
- Dissolve and hologram: `render_mode unshaded` where possible.
- Per-frame uniforms only via `ShaderMaterial.set_shader_parameter()`.
- Over 200 ALU ops: mark `perf: high`.
- A bad render_mode or shader fails silently in Godot: grep the logs and look at the output.

## Handoff
- Deliver the `.gdshader` plus a minimal test scene showing it working.
- Shaders reacting to the Environment (bloom, SSIL bleed): confirm thresholds with `render-pipeline-artist`.
