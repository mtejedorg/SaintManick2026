# Developer-sonnet facts: Saint Manick

- Godot project, GDScript only. The validation gate is in `.claude/CLAUDE.md`.
- State document: older briefs name `Documents/HANDOFF.md` section 4. That file was replaced by `BACKLOG.md` on 2026-10-29 (history: `git show cc44c6a:Documents/HANDOFF.md`), and that file by the remote backlog store (`/backlog` skill) on 2026-12-14.
- Guard a change that lives outside your files with `has_method` / `has_signal`.
- Do not run project-wide imports (`--import`) when the brief forbids it.
- CRLF files stay CRLF.
- A bad `render_mode` or shader fails silently in Godot: grep the logs and look at the output, not just the exit code. Read the capture PNGs the brief names.
- Keep the project's patterns: signals, state machines, Resources, pools.
- Do not use cravify / Antigravity.
