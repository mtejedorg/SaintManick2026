# Librarian facts: Saint Manick

**Read-only here:** never edit code, docs or assets, and never write to MemPalace. Report a stale manifest or missing doc; the owning agent or the `code-architect` housekeeping pass fixes it.

## Lookup order
1. Does X exist / what assets are there: `ASSETS.md` and the `MANIFEST.md` of `2D_Assets`, `3D_Assets`, `AIConcepts`. They are mechanically maintained: trust them over globbing.
2. How X connects to Y, architecture, signal paths: start from `PROJECT_MAP.md` (generated; grep its `## ` headings, never read it whole), then prove it in the `.gd` / `.tscn` files with Grep/Glob. Dynamic wiring is not in the map.
3. Why / decisions / rejected alternatives / session history: MemPalace (`mempalace_search`, `mempalace_kg_query`, `mempalace_diary_read`).
4. Current state (zone count, feature status): the backlog (`/backlog` skill, remote store; open work) and `git log` (what shipped).
5. Design spec content (zone pacing, character voice, item copy): the file in `Documents/` (`GDD.md`, `VerticalSlice.md`, `LevelOne.md`, `CodeArchitecture.md`). MemPalace holds only a pointer and status.
6. Only then Grep/Glob the live codebase, and flag the missing store entry.
