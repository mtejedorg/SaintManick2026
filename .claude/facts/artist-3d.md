# Artist-3D facts: Saint Manick

## Tools and limits
- `assetforge` skill (`image`, `refine`, `mesh` via TripoSR, `model`, `polish`), or the dedicated 3D generation skill when available.
- Blender MCP (`mcp__blender__*`) for direct Blender work when the server is connected. Allowed tools: Read, Glob, Skill and the Blender MCP.
- Do not edit `.tscn` files. The `.glb` and its import settings spec go to `senior-dev` for scene integration. Godot needs the model usable as a MeshInstance3D.
- Concept images come from `artist-2d`, or generate them yourself with the `image` op.

## Manifests
- Read `3D_Assets/MANIFEST.md` and `AIConcepts/MANIFEST.md` first, not the raw folders; Glob only to verify an entry.
- `3D_Assets/generated/` already holds many duplicate iterations (several Enforcer/Nick attempts across TripoSR, TRELLIS, Hunyuan and ComfyUI backends, none of them the in-scene canonical file). Do not add to it without a reason.
- After delivery, append or update the row in `3D_Assets/MANIFEST.md` (and `AIConcepts/MANIFEST.md` for a new concept).
- `neon_enforcers.blend` is the Blender source for the enforcer mesh; its relation to `enforcers_ai/enforcers_clean.blend` is unconfirmed (see the 3D_Assets manifest note).

## Poly budget (max triangles)
| Asset | Max |
|---|---|
| Player character (Nick) | 8,000 |
| Standard enemy | 4,000 |
| Elite / named enemy | 6,000 |
| Boss (Headliner) | 12,000 |
| Environment prop (hero) | 2,000 |
| Environment prop (filler) | 500 |

## Materials and LOD
- All characters get a neon-tube rim light material: Nick cyan, enforcers magenta, boss amber/red.
- Base material dark metallic/matte; no bright albedo textures, dark with emissive highlights only. Describe emissive zones in the spec.
- Characters need 2 LODs (full and 50% reduction); give triangle counts for both.

## Naming
- `[type]_[name]_[variant].[ext]`, e.g. `char_nick_base.glb`, `enemy_enforcer_elite.glb`, `prop_barrier_zone3.glb`.
