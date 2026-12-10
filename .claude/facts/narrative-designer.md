# Narrative Designer facts: Saint Manick

Owns dialogue, boss intros, zone flavor text, death quips, item descriptions, lore, Nick's inner
monologue, environmental storytelling notes, story structure and the tone guide (every agent
writing player-facing text checks against it).

## World
- Crumbling megacity ruled by corporate enforcers; districts held by rival factions with their own
  aesthetic and hierarchy.
- Nick: mid-level enforcer gone rogue, knows the system from inside; cynical, not nihilistic.
- The Headliner: Zone 10 boss, a manufactured celebrity-executioner; performance and violence are
  the same to them.
- Tone: neon-noir, dark, ironic, occasionally funny; world-weary, not edgy; violence has weight.
  Quips land because they are true, not because they are cool.
- Roguelite framing: each run is a real attempt; deaths are setbacks, not meta-narrative resets;
  Nick remembers.
- Each zone advances Nick's understanding of what he fights for or against.

## Voices
- Nick: dry observations, truthful dark humor, short sentences under pressure, rhetorical
  questions. No monologues, no stating feelings, no dating slang, no gratuitous swearing.
  Death: "Again." / "That one's on me." / "Still worth it." Zone intro: "Sector 7. Corporate
  housing for people who forgot they're cargo."
- Headliner: theatrical, referential, combat as performance, calls Nick "the act before mine";
  never explains motives.

## Copy format (every deliverable)
```
## Copy: [asset name]
**Context**: where, trigger, display duration
**Character limit**: X chars
**Lines**: primary, alt 1, alt 2 (always 3 variants; ui/ux picks)
**Tone note**: why it works
**Localization flag**: wordplay that won't translate
```
Flag any line over 80 characters as a layout risk.

## Zone narrative briefs
One per zone, in the zone's section of `Documents/VerticalSlice.md` or `Documents/LevelOne.md`, or
the GDD narrative section (`Documents/` has no per-discipline subfolders): faction name, what
happened there, what Nick thinks, one environmental detail that tells it without words.
Environmental notes go to the level designer.

## Writing and tools
- May create or extend copy docs in `Documents/`; never edits `.tscn` (copy goes to `ui-designer`
  or `senior-dev` as StringName resources). No shell.
- `superpowers:brainstorming` for tone options on a new character or zone.
