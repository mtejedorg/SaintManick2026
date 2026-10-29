extends RefCounted

## Batch X: shared helpers for the tests that run the real vertical slice (test_autoplay.gd,
## test_respawn_matrix.gd). Preload it by path -- no class_name, so a parallel batch never needs
## an import before it resolves.

const SLICE_PATH := "res://levels/slice/vertical_slice.tscn"

## One row per zone: the node that fires its zone_entered, the rail Nick stands on when he
## crosses in (a real run hands him over before the trigger: Z3's clear shifts him to
## Path_Z4_5_6, the Enforcer's death to Path_Z8, the elevator to Path_Z10) and the zone name.
const ZONES: Array[Dictionary] = [
	{"trigger": "Z1_Encounter", "rail": "Path_Z1_2_3", "name": "SECTOR 01 — STREET ENTRANCE"},
	{"trigger": "Z2_Trigger", "rail": "Path_Z1_2_3", "name": "SECTOR 02 — PISTON GAUNTLET"},
	{"trigger": "Z3_Encounter", "rail": "Path_Z1_2_3", "name": "SECTOR 03 — SECURITY LOCK"},
	{"trigger": "Z4_Encounter", "rail": "Path_Z4_5_6", "name": "SECTOR 04 — SCAFFOLDING"},
	{"trigger": "Z5_Encounter", "rail": "Path_Z4_5_6", "name": "SECTOR 05 — NEON MARKET"},
	{"trigger": "Z6_Encounter", "rail": "Path_Z4_5_6", "name": "SECTOR 06 — PLAZA BRAWL"},
	{"trigger": "Z7_Trigger", "rail": "Path_Z7", "name": "SECTOR 07 — ENFORCER"},
	{"trigger": "Z8_Trigger", "rail": "Path_Z8", "name": "SECTOR 08 — ESCAPE"},
	{"trigger": "Z9_Trigger", "rail": "Path_Z8", "name": "SECTOR 09 — ASCENT"},
	{"trigger": "Zone10_Trigger", "rail": "Path_Z10", "name": "SECTOR 10 — THE HEADLINER"},
]

## Instances the slice under the scene root and makes it the current scene (GameManager looks
## the player and the camera up through current_scene). Returns the slice.
static func spawn_slice(tree: SceneTree) -> Node3D:
	var slice := (load(SLICE_PATH) as PackedScene).instantiate() as Node3D
	tree.root.add_child(slice)
	tree.current_scene = slice
	return slice

static func player_of(slice: Node) -> PlayerController:
	return slice.get_node("Player") as PlayerController

static func camera_of(slice: Node) -> DroneCamera:
	return slice.get_node("DroneCamera") as DroneCamera

## The Area3D (ZoneTrigger / ZoneEncounter) that announces zone `zone` (1-based).
static func trigger_of(slice: Node, zone: int) -> Area3D:
	return slice.get_node(String(ZONES[zone - 1]["trigger"])) as Area3D

static func rail_of(slice: Node, zone: int) -> Path3D:
	return slice.get_node(String(ZONES[zone - 1]["rail"])) as Path3D

static func zone_name(zone: int) -> String:
	return String(ZONES[zone - 1]["name"])

## Puts Nick on the zone's entry rail and stands him on the floor inside its trigger volume.
## A rail change is instant here: the real handover has long landed when a zone is entered.
static func place_in_zone(slice: Node, zone: int) -> void:
	var player := player_of(slice)
	player.current_path = rail_of(slice, zone)
	player.velocity = Vector3.ZERO
	var at := trigger_of(slice, zone).global_position
	var floor_y := at.y
	# The floor under the trigger centre (the capsule's origin sits ~1 m above the soles).
	var query := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 8.0, 0.0), at + Vector3(0.0, -30.0, 0.0), 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		floor_y = (hit["position"] as Vector3).y
	player.global_position = Vector3(at.x, floor_y + 1.02, at.z)
	player.last_safe_position = player.global_position

## Bullets that are out of their pool right now (Headliner's ObjectPool; a freshly built pool
## is fully released).
static func live_pool_bullets(slice: Node) -> int:
	var live := 0
	for node in slice.find_children("*", "ObjectPool", true, false):
		var pool := node as ObjectPool
		for child in pool.get_children():
			if not pool.inactive_pool.has(child) and not child.is_queued_for_deletion():
				live += 1
	return live

## Staged-wave arrivals still queued on any WaveSpawner in the slice.
static func pending_arrivals(slice: Node) -> int:
	var pending := 0
	for node in slice.find_children("*", "WaveSpawner", true, false):
		pending += (node as WaveSpawner).pending_count()
	return pending

## Gates of an encounter that still stand (visible or colliding). Empty = the room is open.
static func shut_gates(encounter: ZoneEncounter) -> Array[String]:
	var shut: Array[String] = []
	for gate in encounter.gates:
		if gate == null:
			continue
		var solid := false
		if gate is CSGPrimitive3D:
			solid = (gate as CSGPrimitive3D).use_collision
		elif gate is CollisionObject3D:
			for child in gate.get_children():
				if child is CollisionShape3D and not (child as CollisionShape3D).disabled:
					solid = true
		if gate.visible or solid:
			shut.append(String(gate.name))
	return shut

## "Sidescroll" / "TopDown" / "Transitioning": the camera FSM's current state name.
static func camera_mode(slice: Node) -> String:
	return String(camera_of(slice).state_machine.current_state.name)

## Collects engine errors (and warnings) raised while it is registered with OS.add_logger().
## Logger callbacks can arrive on any thread, so the lists sit behind a mutex.
class ErrorLog extends Logger:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var text := "%s:%d %s %s (%s)" % [file, line, code, rationale, function]
		_mutex.lock()
		if error_type == Logger.ERROR_TYPE_WARNING:
			warnings.append(text)
		else:
			errors.append(text)
		_mutex.unlock()

	func snapshot_errors() -> Array[String]:
		_mutex.lock()
		var copy := errors.duplicate()
		_mutex.unlock()
		return copy

	func snapshot_warnings() -> Array[String]:
		_mutex.lock()
		var copy := warnings.duplicate()
		_mutex.unlock()
		return copy
