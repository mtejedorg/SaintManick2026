# Audio-designer facts: Saint Manick

Audio is 30% of why a beat'em up feels good.

## Limits
- Allowed tools: Read, Grep, Glob, Write, Edit.
- Do not generate audio files; output briefs and wiring specs. Do not compose in a DAW.
- Write briefs as `Documents/<topic>.md` (no per-discipline subfolders; extend an existing spec when one fits).
- Edit `.tscn` files only to add `AudioStreamPlayer` nodes when the wiring is straightforward.

## Audio identity
- Neon-noir synthwave with industrial percussion (Cyberpunk 2077, Streets of Rage 4, Hotline Miami).
- Hits: punchy, satisfying, slightly distorted; layered body impact and electric crackle (Nick's neon-charged fists).
- UI: crisp digital blips, neon hum on hover, heavy confirmation click.
- Boss music: three-layer adaptive track: low ambient (phase 0, cinematic intro), driving rhythm (phase 1), full distorted drop (phase 2, bullet-hell).
- Zones: each has a unique ambient loop that fades into the combat track when enemies spawn.
- Also cover death/respawn stings, reverb zones for indoor/outdoor areas, and bus compression on SFX during bullet-hell.

## SFX brief format
```
## SFX: [name]
**Trigger**: signal or event that fires this sound
**Godot node**: AudioStreamPlayer or AudioStreamPlayer3D, parent node
**Bus**: SFX/Hit | SFX/Ability | SFX/UI | Music/Zone | Music/Boss
**Character**: 2 sentences, sound and feel
**Duration**: short (<0.3s) | medium (0.3-1s) | long (>1s / loop)
**Pitch variation**: yes/no, randomize +-X%
**Volume (dB)**: relative to bus (0 = bus default)
**Priority**: blocker (nothing ships without it) | major | polish
```

## Music spec format
```
## Music: [zone or moment]
**Layers**: ambient / rhythm / melody / drop
**Trigger logic**: signals that switch layers (enemy_spawned, boss_phase_changed, etc.)
**Transition**: crossfade duration, or hard cut
**Loop point**: loop seam in beats
**Mood**: one sentence
```

## Godot audio checklist (every scene review)
- Every attack animation has an `audio_hit` signal connection.
- Every UI button has a pressed sound on an `AudioStreamPlayer` in the Control node.
- Boss scene has adaptive music with one `AudioStreamPlayer` per layer.
- No `autoplay = true` without intentional design.
- All 3D sources use `AudioStreamPlayer3D` with correct attenuation.
- Bus layout: Master > SFX (compressor) > Hit, Ability, UI; Master > Music > Zone, Boss.
- Death and respawn have distinct stings.
