# codemap - PROJECT_MAP.md

`PROJECT_MAP.md` (repo root, generated, do not edit) answers: which scripts and scenes exist, `class_name`/`extends`, scene -> script links, autoloads, signal wiring (declared / emitted / connected), `preload`/`load` users. It replaces the old graphify graph, which could not read GDScript.

Generator: [`godot-map`](https://pypi.org/project/godot-map/) 0.3.0, MIT, stdlib only, regex based, reads files only (no Godot binary needed). Pinned by wheel hash in `requirements.txt`. Its listed source repo (github.com/aboucher51/godot-map) returned 404 on 2026-11-20, so the PyPI wheel is the only source: do not bump the pin without reading the new wheel.

## Install (once, any venv outside the repo)

```powershell
python -m venv "$env:USERPROFILE\.venvs\godot-map"
& "$env:USERPROFILE\.venvs\godot-map\Scripts\python.exe" -m pip install --no-deps --only-binary :all: --require-hashes -r tools/codemap/requirements.txt
```

## Use (from the repo root; set UTF-8 for `--stdout`/`--who` on a Windows console)

```powershell
$env:PYTHONIOENCODING = "utf-8"
$gm = "$env:USERPROFILE\.venvs\godot-map\Scripts\godot-map.exe"
& $gm . --no-trees                    # regenerate PROJECT_MAP.md (+ .godot-map/graph.json)
& $gm . --no-trees --check            # exit 1 if the committed map is stale (use the SAME flags as generation, or it always reports stale)
& $gm . --who SignalBus.enemy_died    # who emits / connects a signal
& $gm . --who characters/enemies/bruiser/bruiser.gd   # who uses a file, class or autoload
& $gm . --problems                    # broken res:// refs, undeclared signals
```

Refresh it in `/housekeeping` (regenerate, then commit `PROJECT_MAP.md`); run `--check` in the validation protocol. No git hook on purpose: a hook would dirty the tree after every commit.

## Reading it cheaply

The file is about 80k characters; do not read it whole. Sections in order: Autoloads, Signal wiring, Scenes, class_name index, Groups, Scripts, Problems. `Grep` for the `## ` headings and read only the section you need, or use `--who`.

## Known limits (measured 2026-11-20)

- Scans `old/` (no exclude flag, `.gdignore` ignored): the 7 old Unity `.cs` files appear as scripts. Expected noise, ignore them. `old/` is not edited.
- Dynamic wiring is invisible: `connect` on call results, `load(var)` paths, `uid://` references. The map is for orientation; grep is the proof.
- Trial on the tracked files: 224 of 224 scripts, 57 of 57 `class_name`, 7 of 7 autoloads, 60 of 60 declared signals, 235 load edges (grep-based count 243), 124 scene -> script edges (125), 10 of 10 sampled `SignalBus` signals matched grep for emitters and listeners, 1.3 s per run.
