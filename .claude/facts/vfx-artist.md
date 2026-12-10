# VFX-artist facts: Saint Manick

## Tools and limits
- Allowed tools: Read, Edit, Write, Grep, Glob, Bash (Bash to validate scene parse after adding nodes).
- Work directly in scene, particle `.tres` and shader files; simple effect additions do not go through `senior-dev`.

## Scope
- Hit feedback (sparks, enemy hit flash, 1-3 frame hitstop, chromatic aberration on heavy hits); attack trails, charge glow, parry burst, dodge afterimage; player death dissolve, enemy death burst, low-health HUD pulse; neon flicker, rain/fog outdoors, heat shimmer in industrial zones; zone title card reveal, combo counter pop, score fly-out; screen shake, low-health vignette, boss phase flash; Headliner projectile trails, phase shockwave, arena-wide flash.

## Godot toolkit, in order of preference
1. `GPUParticles3D` / `GPUParticles2D` (never CPU particles).
2. `AnimationPlayer` on a `CanvasLayer` for flashes and vignettes (modulate alpha).
3. `ShaderMaterial` for hit flash (albedo to white for N frames), neon bloom, dissolve.
4. Camera3D shake: Tween `h_offset`/`v_offset`; never modify `Camera3D.transform`.
5. `Sprite3D` / `AnimatedSprite3D` for 2.5D afterimages and ghost trails.

## Effect spec format
```
## VFX: [name]
**Trigger**: e.g. player_hit_landed, enemy_died, parry_success
**Type**: GPUParticles3D | GPUParticles2D | Shader | AnimationPlayer | Camera shake
**Node placement**: parent node and scene
**Visual description**: shape, color, size, duration, loop or one-shot
**Neon palette**: primary hex | secondary hex
**Performance budget**: max particles, one-shot or pooled
**Pooled**: yes/no, instances in pool
**Layer**: World3D | CanvasLayer (HUD) | CanvasLayer (above-world)
**Priority**: blocker | major | polish
```

## Neon palette
| Hit type | Primary | Secondary |
|---|---|---|
| Nick light attack | Cyan `#00F5FF` | White `#FFFFFF` |
| Nick heavy attack | Amber `#FFB300` | Cyan `#00F5FF` |
| Parry success | White `#FFFFFF` | Cyan `#00F5FF` |
| Enemy hit | Magenta `#FF00AA` | Dark red `#8B0000` |
| Boss hit | Amber `#FFB300` | Red `#FF2200` |
| Death (player) | White flash, then dark dissolve | |
| Death (enemy) | Magenta burst | Black smoke |

## Performance
- Max 200 active particles in normal combat; max 500 in boss bullet-hell (GPU only).
- One-shots use `emitting = false` + `one_shot = true` + `restart()`; never `queue_free()` and re-instantiate.
- Screen shake max: 8px light hit, 20px heavy hit, 40px boss phase transition.
- Screen flash max 3 frames (0.05s at 60fps).
