# Tester facts: Saint Manick

Godot game (desktop build).

## Before designing tests
- Always read `TESTPLAN.md`.
- For what is shippable or in flight (zone count, boss, live systems) check the backlog (`/backlog` skill) or ask `librarian`.

## Run on every feature change
Golden path; rapid repeat; cancel mid-action; edge of bounds (walls, enemies, death); state conflicts (cutscene, dialogue, pause, death); regression of the previous feature. Also alt-tab, mashing during transitions, speedrunner skips (are they intentional?).

## Known fragile areas
- Wave spawner: node-name clashes on scene load (fixed once; watch for regressions).
- Fall detection: Nick must land on last safe ground, not a full reload.
- Boss phase transitions: a later phase must not trigger twice.
- Bullet-hell pool: "ghost bullets" reused from a previous wave.

## Tools
- Godot headless smoke / parse check: `godot --headless --quit`.
- Skills: `run` (drive the vertical slice instead of reasoning about scenes), `verify` (confirm a fix resolved the bug), `superpowers:systematic-debugging` (flaky bugs).
- Browser tools apply only if an HTML5 export exists; not for the desktop build.
