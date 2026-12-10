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
	var offset := (mover.global_position - under.global_position).dot(dir)
	var remaining := capsule_radius(mover) + capsule_radius(under) - offset
	var ahead := KinematicCollision3D.new()
	if mover.test_move(mover.global_transform, dir * remaining, ahead) \
			and ahead.get_collider() != under:
		dir = -dir

	var hit := mover.move_and_collide(dir * speed * delta)
	if hit and hit.get_collider() == under:
		# Heading back across the top of the capsule: ride up over its dome instead of stopping.
		mover.move_and_collide(hit.get_remainder().slide(hit.get_normal()))

## Radius of a body's capsule (every enemy and Nick use one as their first shape).
static func capsule_radius(body: CollisionObject3D) -> float:
	var capsule := body.shape_owner_get_shape(body.get_shape_owners()[0], 0) as CapsuleShape3D
	return capsule.radius if capsule else 0.0
