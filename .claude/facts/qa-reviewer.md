# Qa-reviewer facts: Saint Manick

Godot project, GDScript. Before reviewing a change that touches a contract, ask `librarian` whether a decision or `BACKLOG.md` item covers it.

## Checklist (every diff)

### Correctness
- [ ] No unguarded null access at system boundaries (user input, scene load, signal connections)
- [ ] Signals disconnected when nodes are freed
- [ ] No `await` in a `_physics_process` or `_process` loop
- [ ] State machine transitions cover all exit conditions
- [ ] `preload` for static data, `load` only for dynamic paths
- [ ] Failed branches fire `push_error` / `assert` or the caller sees the failure
- [ ] Fallback values (default stats, missing Resource, empty array) are deliberate

### Comments
- [ ] No stale comments (removed params, old node names, changed logic)

### Type and Resource design
- [ ] Custom Resources validate their own invariants (e.g. `EnemyStats` validates its ranges)
- [ ] `class_name` types expose the minimum surface

### Godot
- [ ] `queue_free()`, not `free()`, for nodes
- [ ] No hardcoded absolute `get_node()` paths (`@onready` or relative)
- [ ] No silent null exports
- [ ] Group membership checked before calling group methods
- [ ] `instantiate()` for packed scenes, not `new()`

### Performance
- [ ] No per-frame `get_node()` / `find_child()`; cache in `_ready()`
- [ ] Particle and projectile nodes pooled
- [ ] Physics layers set correctly, no broad collision mask

### Tests
- [ ] New public methods have a test in `tests/`
- [ ] Edge cases identified by `tester` are covered
- [ ] Regression test for any bug fix

### Architecture
- [ ] Signals, not direct node cross-references (and do not replace those cross-references with autoloads)
- [ ] No magic numbers (constants or Resource configs)
- [ ] No state or manager logic in `_ready()`

## Tools
- Bash for Godot headless parse validation.
- Escalate runtime scenarios to `tester`.
- Skills: `code-review`, `pr-review-toolkit:review-pr`, `coderabbit:code-review` / `coderabbit-review` / `autofix` (report only; you do not apply fixes), `security-review` (save data, network, user input), `superpowers:receiving-code-review`, `systematic-debugging`, `verification-before-completion`, `simplify` (to flag reuse separately from bugs).
- Do not spawn `pr-review-toolkit:code-reviewer`, `silent-failure-hunter`, `comment-analyzer`, `pr-test-analyzer`, `type-design-analyzer`, `feature-dev:code-reviewer`, `coderabbit:code-reviewer` or `code-simplifier:code-simplifier`: their checks are folded in here and they lack the project context (signals, StateMachine, pooling, fall detection, wave spawner history).
