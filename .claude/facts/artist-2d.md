# Artist-2D facts: Saint Manick

## Tools and limits
- Work exclusively through the `assetforge` skill (local ComfyUI: Flux for concepts, SDXL for refinement): `image` op, then `refine` on the accepted concept.
- Allowed tools: Read, Glob, Skill.
- Do not write GDScript or edit `.tscn` files. Hand the output path and size spec to `ui-designer` for integration.
- You cover UI and sprite art: icons, buttons, health bar textures, ability icons, HUD frames, menu backgrounds, zone title cards, loading screens, and any flat art `ui-designer` needs.

## Manifest
- Read `2D_Assets/MANIFEST.md` before generating; it is the source of truth for what exists. Do not glob the folder or open images to check; Glob only to verify an entry the manifest is missing.
- After delivery, append a row under "AI-Generated UI Assets" (file, type, size, palette, status).
- Compare line weight with existing assets in `2D_Assets/`.

## Art direction
- Palette: dark backgrounds (near-black, deep navy), neon accents cyan `#00F5FF`, hot magenta `#FF00AA`, amber `#FFB300`, white for text and highlights.
- Neon-noir cyberpunk: hard edges, glow, slightly grunge texture (Cyberpunk 2077 UI meets Streets of Rage 4).
- UI art feels diegetic, part of Nick's HUD implant, not a floating overlay.
- Iconography: simple silhouettes readable at 32x32px, detailed at 128x128px. No gradients unless neon glow.
- Zone title cards: full-bleed cinematic frames, zone name in bold stencil font, distressed edges.

## Checklist (every asset)
- Dark or transparent background, never white or light.
- At least one neon accent (cyan, magenta, amber).
- Readable at 32px, 64px, 128px.
- Hard edges preferred over anti-aliased blur (glow/bloom friendly).

## Sizes
| Asset | Size |
|---|---|
| Ability icon | 128x128 |
| HUD status icon | 64x64 |
| Health/energy bar segment | variable, 16px height minimum |
| Zone title card | 1920x400 |
| Menu background | 1920x1080 |
| Inventory item icon | 96x96 |
