# Balance facts: Saint Manick

Read by the shared `balance` skill. Created and checked by the `setup` skill. Every `## ` section
below is required; write `none` where a section does not apply (a project with no live service
writes `none` under "Live service" and uses only `page`, `read` and `apply`).

## Data
- Shipped data files: `Resource` configs (`.tres`): enemy stats `characters/enemies/<type>/<type>_stats.tres`, combos `characters/player/combos/`, shop upgrades `_core/persistence/shop_upgrades/`. Some values live in code or in `GameManager` (the balance tool notes each one).
- Runtime that applies a delta: none. Changes ship as patches: edit the `.tres`, test, export (Maestro, 2026-12-13).
- Deny list: none written.

## Scripts
None yet. Until they exist, `apply` edits the `.tres` lines by hand: show the exact `-`/`+` lines first and wait for a yes.
| Step | Command |
|---|---|
| Export shipped data | none |
| Fill the page | none (the page is edited by hand) |
| Page dump to proposal | none |
| Proposal to delta (validation) | none |
| Apply delta to the data files | none (by hand, as above) |
| Published delta to page edits | none |

## Page
- Kind and location: the local HTML simulator `Documents/tools/balance_tool.html` (first-pass values; the `.tres` files are the truth). Its SLICE preset `ARCH_DEF` must mirror the enemy stats: `tests/cases/test_balance_tool_parity.gd` checks it.
- Capabilities to keep: none (not an artifact).
- Stored edits (collections): none.

## Live service
none

## Measure and test
- Measurement before shipping: the balance tool's simulator.
- Test gate after `apply`: the validation protocol in `.claude/CLAUDE.md` (includes the parity test).

## Status
No balance scripts (BL-073, deferred by Maestro 2026-12-13); changes go by patches.
