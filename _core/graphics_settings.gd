class_name GraphicsSettings
extends RefCounted

## AA-R1 (D39): the graphics presets. A plain script of static funcs (not an autoload).
##   "high"   : SDFGI on (4 cascades, 0.5 m cells, occlusion, 0.3 bounce, 0.8 energy, 75 % Y) + SSR + SSIL + volumetric fog
##   "medium" : SSR + SSIL (a cheap fake fill: intensity 2.0, radius 6) + fog, no SDFGI  (ship default)
##   "low"    : no SDFGI / SSR / SSIL, fog at half density, MSAA 2x
## `apply(preset)` reaches the LIVE Environment: ZoneAtmosphere duplicates the authored one at
## _ready and registers itself here (`register_atmosphere`), so the settings call lands on the
## duplicate the slice actually renders. The pure `apply_to_environment` is what the tests drive
## on a fresh Environment.

const PRESETS: Array[String] = ["high", "medium", "low"]
const DEFAULT_PRESET := "medium"

const HIGH_AMBIENT_ENERGY := 0.8
const DEFAULT_AMBIENT_ENERGY := 1.0
const MEDIUM_SSIL_INTENSITY := 2.0
const MEDIUM_SSIL_RADIUS := 6.0
const AUTHORED_SSIL_INTENSITY := 1.0
const AUTHORED_SSIL_RADIUS := 4.0
const FOG_GI_INJECT := 0.5
const LOW_FOG_DENSITY_SCALE := 0.5
## Viewport.MSAA_2X / MSAA_4X (the project default is 4x).
const MSAA_LOW := Viewport.MSAA_2X
const MSAA_DEFAULT := Viewport.MSAA_4X

static var current_preset: String = DEFAULT_PRESET
## Live ZoneAtmosphere nodes (weakly held; each unregisters on _exit_tree).
static var _atmospheres: Array[WeakRef] = []

static func is_valid_preset(preset: String) -> bool:
	return PRESETS.has(preset)

## The preset the game should start with: GameManager.graphics_preset() when it exists (the UI
## batch adds it), else "medium".
static func default_preset() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var gm := tree.root.get_node_or_null("GameManager")
		if gm != null and gm.has_method("graphics_preset"):
			var value := str(gm.call("graphics_preset"))
			if is_valid_preset(value):
				return value
	return DEFAULT_PRESET

## Fog-density multiplier a preset applies on top of the zone's own density.
static func fog_density_scale(preset: String) -> float:
	return LOW_FOG_DENSITY_SCALE if preset == "low" else 1.0

static func msaa_for(preset: String) -> int:
	return MSAA_LOW if preset == "low" else MSAA_DEFAULT

## Writes a preset's flags onto an Environment. `fog_density` >= 0 also sets the fog density
## (scaled by the preset); leave it at -1 to keep whatever density the Environment carries.
static func apply_to_environment(env: Environment, preset: String, fog_density: float = -1.0) -> void:
	if env == null:
		return
	if not is_valid_preset(preset):
		preset = DEFAULT_PRESET
	var high := preset == "high"
	var low := preset == "low"
	env.sdfgi_enabled = high
	if high:
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.5
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.3
		env.sdfgi_energy = 0.8
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	env.ambient_light_energy = HIGH_AMBIENT_ENERGY if high else DEFAULT_AMBIENT_ENERGY
	env.ssr_enabled = not low
	env.ssil_enabled = not low
	if preset == "medium":
		env.ssil_intensity = MEDIUM_SSIL_INTENSITY
		env.ssil_radius = MEDIUM_SSIL_RADIUS
	else:
		env.ssil_intensity = AUTHORED_SSIL_INTENSITY
		env.ssil_radius = AUTHORED_SSIL_RADIUS
	env.volumetric_fog_enabled = true
	env.volumetric_fog_gi_inject = 0.0 if low else FOG_GI_INJECT
	if fog_density >= 0.0:
		env.volumetric_fog_density = fog_density * fog_density_scale(preset)

## Applies a preset to the running game: every registered ZoneAtmosphere (its live Environment
## and fog scale) and the viewport's MSAA. Safe with nothing registered.
static func apply(preset: String) -> void:
	if not is_valid_preset(preset):
		preset = DEFAULT_PRESET
	current_preset = preset
	var live: Array[WeakRef] = []
	for ref: WeakRef in _atmospheres:
		var node := ref.get_ref() as Node
		if node != null and is_instance_valid(node):
			live.append(ref)
			if node.has_method("apply_graphics"):
				node.call("apply_graphics", preset)
	_atmospheres = live
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.msaa_3d = msaa_for(preset) as Viewport.MSAA

static func register_atmosphere(node: Node) -> void:
	for ref: WeakRef in _atmospheres:
		if ref.get_ref() == node:
			return
	_atmospheres.append(weakref(node))

static func unregister_atmosphere(node: Node) -> void:
	var keep: Array[WeakRef] = []
	for ref: WeakRef in _atmospheres:
		var other := ref.get_ref() as Node
		if other != null and other != node:
			keep.append(ref)
	_atmospheres = keep
