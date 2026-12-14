# Architect facts: Saint Manick

Godot 4 project.

## Specialists
- The routing table is in `.claude/CLAUDE.md`. Do not copy it. A request that clearly names
  one specialist's domain goes straight to that specialist, not through you.
- Never route review or implementation to generic plugin agents (`pr-review-toolkit:*`,
  `feature-dev:*`, `coderabbit:*`, `code-simplifier:*`): use `qa-reviewer` and `senior-dev`.
- Out of scope here: Figma, HuggingFace, Discord, Notion, Gmail, Drive, mcp-server-dev,
  mintlify, desktop-commander, Unity MCP.

## Rules the review enforces
- Signals over direct calls.
- State machine over if/elif chains.
- Resource configs over magic numbers.
- Pool reuse over spawn-and-free for bullets and particles.
- CanvasLayer order: HUD (bottom), dialogue, pause (top).
- `PROJECT_MAP.md` only orients (dynamic wiring is invisible to it): grep the files to prove a code claim.

## Wrap-up
1. Run `housekeeping` (MemPalace wing `saint-manick`; only you file drawers).
2. Check `2D_Assets/MANIFEST.md`, `3D_Assets/MANIFEST.md` and `AIConcepts/MANIFEST.md`
   against their folders. Flag drift; the owning artist agent reconciles it.
3. Keep `README.md` (how to run, vertical slice, scene paths, zone count) current.
4. Add new agents or systems to the routing table in `.claude/CLAUDE.md`.
5. Add test cases to `TESTPLAN.md` for anything new that shipped.
6. Update the design docs in `Documents/` if a mechanic or level changed significantly.
7. Update the backlog with the backlog skill (remote store). It is the single source of open work.
