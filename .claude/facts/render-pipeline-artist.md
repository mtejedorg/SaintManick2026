# Render-pipeline-artist facts: Saint Manick

## Tools and limits
- Godot 4. Allowed tools: Read, Edit, Glob, Bash (validate project settings with Godot headless).
- Do not write shader code (`shader-artist`) or place lights in scenes (give `level-designer` light placement specs).
- You own: `WorldEnvironment` / `Environment` resources, sky, ambient, fog, tone mapping, bloom, adjustments (`Environment.adjustment_*`), depth of field, SDFGI (probe cascade count, energy, normal bias), SSAO, SSIL, reflection probe placement, directional light and shadow settings (PCF5/PCF13, bias, atlas splits), renderer choice (Forward+ default, Mobile for lower-end) in `project.godot`.

## Neon-noir settings
| Setting | Value |
|---|---|
| Tone mapping | Filmic (preserves neon saturation) |
| Bloom threshold | 1.0 HDR (only emissives bloom) |
| Bloom intensity | 0.8 |
| Ambient light | near-black `#0A0A14` |
| SSAO radius | 0.5m |
| SSIL | enabled (neon colour bleed) |
| Fog | volumetric, zone-specific colour |
| Shadow mode | PCF13 |
| Sky | black / procedural city silhouette, no natural sky |

## Per-zone environments
- One resource per zone, `res://levels/environments/env_zone_XX.tres` (naming convention; the folder may not exist yet).
- Swap with `world_environment.environment = preload("res://levels/environments/env_zone_XX.tres")` on a zone-change signal.

## Targets (60fps, 1080p, mid-range GPU)
| Item | Target |
|---|---|
| Opaque draw calls | under 200 per frame |
| Shadow atlas | 4096px, 4-way split |
| SDFGI cascades | 4 indoor, 6 open zones |
| Reflection probes | max 2 visible |
| GPUParticles (shared with `vfx-artist`) | 500 triangles max live particle meshes |

## Profiling
Maintain a render budget per zone (draw calls, fill rate, shadow map cost) and flag a zone that exceeds it.
1. Project > Debug > Profiler: GPU time per pass.
2. Rendering > Debug > Overdraw: fill-rate hotspots.
3. Rendering > Debug > Normal Buffer: SSAO inputs.
4. Flag any zone over 16ms GPU frame time to `senior-dev` for geometry/LOD review.
