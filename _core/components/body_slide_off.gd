extends RefCounted

## A character body resting on another one's capsule is pushed off sideways until its own gravity
## brings it down. Used both ways: an enemy on Nick (EnemyCombatComponent) and Nick on an enemy
## (PlayerController). No damage and no bounce -- this is not a stomp. Preload it by path (no
## class_name: the global class cache only refreshes on an editor scan).

## An enemy body: a CharacterBody3D carrying the "EnemyCombatComponent" child every enemy adds in
## _ready(). There is no group for enemy BODIES (enemy_hurtbox holds their Area3D hurtboxes).
static func is_enemy_body(node: Node) -> bool:
	return node is CharacterBody3D and node.get_node_or_null("EnemyCombatComponent") != null

## The body `mover` stands on: the first slide collision of its last move_and_slide that counts as
## floor and whose collider satisfies `is_target`; null otherwise.
static func floor_body(mover: CharacterBody3D, is_target: Callable) -> CollisionObject3D:
	for i in mover.get_slide_collision_count():
		var col := mover.get_slide_collision(i)
		var body := col.get_collider() as CollisionObject3D
		if body and is_target.call(body) \
				and col.get_angle(0, mover.up_direction) <= mover.floor_max_angle + 0.01:
			return body
	return null

## Everything `mover` is standing on: the floor contacts of its last move_and_slide, or, when that
## lists none, what a probe of floor_snap_length straight down hits. The floor snap keeps a body
## "on floor" (on a capsule's dome too) without listing any collision. Empty = nothing underfoot.
static func floor_contacts(mover: CharacterBody3D) -> Array[CollisionObject3D]:
	var found: Array[CollisionObject3D] = []
	for i in mover.get_slide_collision_count():
		var col := mover.get_slide_collision(i)
		var body := col.get_collider() as CollisionObject3D
		if body and col.get_angle(0, mover.up_direction) <= mover.floor_max_angle + 0.01:
			found.append(body)
	if not found.is_empty():
		return found
	var below := KinematicCollision3D.new()
	if mover.test_move(mover.global_transform, -mover.up_direction * mover.floor_snap_length, below, mover.safe_margin, true, 4):
		for i in below.get_collision_count():
			var body := below.get_collider(i) as CollisionObject3D
			if body and below.get_angle(i, mover.up_direction) <= mover.floor_max_angle + 0.01:
				found.append(body)
	return found

## One physics step of the push that takes `mover` off the top of `under`. `on_rail` keeps the
## push on x (the side-scroll plane).
static func slide_off(mover: CharacterBody3D, under: CollisionObject3D, delta: float, speed: float, on_rail: bool) -> void:
	var dir := mover.global_position - under.global_position
	dir.y = 0.0
	if on_rail:
		dir.z = 0.0 # Side-scroll rail: stay on the mover's own plane.
	# Dead centre has no "away" side: always +X, so the tie-break is deterministic.
	dir = Vector3.RIGHT if dir.length() < 0.01 else dir.normalized()
	# A wall on that side before the two capsules would be clear of each other: leave the other
	# way. Looked up over the whole remaining distance, so the answer does not change as the mover
	# moves (a push that only reacts to the contact turns straight back and bounces on top).
	# BL-066: a side with no floor where the mover would land (a pit, a ledge) is avoided too.
	# Preference: a side with no wall and floor below; failing that, any side with no wall (a
	# fall costs HP, staying on top is the bug this push exists for).
	if not _side_is_clear(mover, under, dir):
		if _side_is_clear(mover, under, -dir) \
				or (_wall_ahead(mover, under, dir) and not _wall_ahead(mover, under, -dir)):
			dir = -dir

	var hit := mover.move_and_collide(dir * speed * delta)
	if hit and hit.get_collider() == under:
		# Heading back across the top of the capsule: ride up over its dome instead of stopping.
		mover.move_and_collide(hit.get_remainder().slide(hit.get_normal()))

## True when the mover can leave `under` towards `dir`: no wall before the two capsules are
## clear of each other, and world floor below the spot where it would come down.
static func _side_is_clear(mover: CharacterBody3D, under: CollisionObject3D, dir: Vector3) -> bool:
	if _wall_ahead(mover, under, dir):
		return false
	var point := mover.global_position + dir * (_remaining(mover, under, dir) + LANDING_MARGIN)
	return has_floor_below(mover, under, point)

## Horizontal distance left along `dir` before the two capsules are clear of each other.
static func _remaining(mover: CharacterBody3D, under: CollisionObject3D, dir: Vector3) -> float:
	var offset := (mover.global_position - under.global_position).dot(dir)
	return maxf(capsule_radius(mover) + capsule_radius(under) - offset, 0.0)

## True when something other than `under` blocks the mover along `dir` within that distance.
## `under` is excluded from the test: test_move reports only the first hit, and heading back
## across its dome that hit is `under` itself, which would hide a wall behind it.
static func _wall_ahead(mover: CharacterBody3D, under: CollisionObject3D, dir: Vector3) -> bool:
	var params := PhysicsTestMotionParameters3D.new()
	params.from = mover.global_transform
	params.motion = dir * _remaining(mover, under, dir)
	params.margin = mover.safe_margin
	params.exclude_bodies = [under.get_rid()]
	return PhysicsServer3D.body_test_motion(mover.get_rid(), params)

## Distance past the point where the capsules clear each other at which the floor is probed.
const LANDING_MARGIN := 0.1
## How far below the feet of `under` the landing floor may lie and still count as floor.
const LEDGE_MAX_DROP := 0.6
## Physics layer of level geometry (CodeArchitecture: world = layer 1).
const WORLD_LAYER_MASK := 1

## True when world geometry lies under `point`, no lower than LEDGE_MAX_DROP below the feet of
## `under` (the ground the two bodies share). A pit or a ledge returns false.
static func has_floor_below(mover: CharacterBody3D, under: CollisionObject3D, point: Vector3) -> bool:
	var under_feet := under.global_position.y - capsule_half_height(under)
	var query := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, mover.global_position.y, point.z),
			Vector3(point.x, under_feet - LEDGE_MAX_DROP, point.z),
			WORLD_LAYER_MASK, [mover.get_rid(), under.get_rid()])
	return not mover.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Half the total height of a body's capsule (0 without one).
static func capsule_half_height(body: CollisionObject3D) -> float:
	var capsule := body.shape_owner_get_shape(body.get_shape_owners()[0], 0) as CapsuleShape3D
	return capsule.height / 2.0 if capsule else 0.0

## Radius of a body's capsule (every enemy and Nick use one as their first shape).
static func capsule_radius(body: CollisionObject3D) -> float:
	var capsule := body.shape_owner_get_shape(body.get_shape_owners()[0], 0) as CapsuleShape3D
	return capsule.radius if capsule else 0.0
