class_name PlayerMovement
extends Node
## Server-side PHYSICS movement of the RigidBody3D player (Sprint 04, TASK-041).
## A balance controller keeps the body upright (wobbly) and turns it toward the facing; movement
## is a limited acceleration toward the target velocity, so the body slides, carries momentum,
## gets shoved by collisions and keeps outside pushes (knockback) until friction/brake eats them.

signal movement_started
signal movement_stopped
signal jumped
signal landed
signal sprint_toggled(is_sprinting: bool)

const MOVING_THRESHOLD: float = 0.1
## Ground probe below the feet (origin is at the feet; the capsule sits 0.9 m above it).
const GROUND_PROBE_FROM: float = 0.5
const GROUND_PROBE_DEPTH: float = 0.65

var _was_on_floor: bool = true
var _was_moving: bool = false
var _was_sprinting: bool = false
var _on_floor: bool = true
var _facing: float = 0.0
var _facing_set: bool = false
## Smoothed horizontal lean target (the top of the body leans into acceleration).
var _lean: Vector3 = Vector3.ZERO


func is_on_floor() -> bool:
	return _on_floor


## Kept for API compatibility (grab attach/release, tests). Physics needs no reset.
func reset() -> void:
	pass


## `ground_damping_override` >= 0: no own control (knocked down): only the slide brake acts,
## scaled by this value. `mult`: x speed, y turn, z accel, w jump (carrying).
func step(body: Player, move: Vector2, sprint: bool, jump: bool, delta: float, ground_damping_override: float = -1.0, mult: Vector4 = Vector4.ONE) -> void:
	var stats: PlayerStats = body.stats
	if not _facing_set:
		_facing = body.global_rotation.y
		_facing_set = true
	_on_floor = _probe_ground(body)
	var controlled: bool = ground_damping_override < 0.0
	var dir := Vector3(move.x, 0.0, move.y)
	var has_input: bool = controlled and dir.length_squared() > 0.0001
	var target: Vector3 = dir * (stats.sprint_speed if sprint else stats.walk_speed) * mult.x
	if not controlled:
		target = Vector3.ZERO
	var v: Vector3 = body.linear_velocity
	var horiz := Vector3(v.x, 0.0, v.z)
	var accel: float = stats.acceleration * mult.z
	if not controlled:
		# Knocked down: only the slide brake acts.
		accel = stats.push_brake * maxf(ground_damping_override, 0.0)
	elif not has_input:
		accel = stats.deceleration  # letting go: slide to a stop (momentum)
	elif horiz.length() > target.length() + 0.5 and horiz.dot(target) >= 0.0:
		# Faster than wanted in the same direction (knockback, a shove): brake gently, pushes carry.
		accel = stats.push_brake
	if not _on_floor:
		accel *= stats.air_control
	var dv: Vector3 = (target - horiz).limit_length(accel * delta)
	body.linear_velocity += dv
	# Lean into the acceleration (forward when speeding up, back when braking, in when turning).
	var lean_target: Vector3 = (dv / maxf(delta, 0.0001)) * stats.lean_per_accel if _on_floor else Vector3.ZERO
	_lean = _lean.lerp(lean_target.limit_length(stats.lean_max), 1.0 - exp(-10.0 * delta))
	if _on_floor and jump and controlled:
		body.linear_velocity.y = stats.jump_force * mult.w
		jumped.emit()
	if body.linear_velocity.y < -stats.max_fall_speed:
		body.linear_velocity.y = -stats.max_fall_speed
	if has_input:
		_facing = atan2(-dir.x, -dir.z)
	if body.balance_enabled:
		body.balance_weight = move_toward(body.balance_weight, 1.0, delta / maxf(stats.getup_time, 0.01))
		_balance(body, stats, mult.y, delta)
	_emit_state(_on_floor, horiz.length() > MOVING_THRESHOLD, sprint and has_input)


## Wobbly upright: angular PD on the up axis, and yaw toward the facing direction.
func _balance(body: Player, stats: PlayerStats, turn_mult: float, delta: float) -> void:
	var w: float = body.balance_weight
	var up: Vector3 = body.global_basis.y.normalized()
	var desired_up: Vector3 = (Vector3.UP + _lean).normalized()
	var axis: Vector3 = up.cross(desired_up)
	var s: float = axis.length()
	var corr := Vector3.ZERO
	var gain: float = stats.balance_gain * (stats.carry_balance_mult if body.grab.is_holding() else 1.0)
	if s > 0.0001:
		# + gravity compensation: the center of mass sits above a round bottom, so gravity tips
		# the body further the more it leans; without this a 15-20 deg lean crept back for 4+ s.
		corr = axis / s * (atan2(s, up.dot(desired_up)) * gain * gain + s * stats.balance_gravity_comp) * w
	var av: Vector3 = body.angular_velocity
	# Damp only TIPPING (rotation perpendicular to the body's own axis). Spinning about a tilted
	# body axis is not tipping: damping it would force the body upright and kill the wobble.
	var spin_rate: float = av.dot(up)
	corr -= (av - up * spin_rate) * 2.0 * gain * stats.balance_damping * w
	var yaw_err: float = angle_difference(body.global_rotation.y, _facing)
	var max_rate: float = stats.turn_rate_max * turn_mult
	var yaw_rate: float = clampf(yaw_err * stats.turn_speed * turn_mult, -max_rate, max_rate)
	corr += up * (yaw_rate - spin_rate) * 10.0 * w
	body.angular_velocity += corr * delta


## Points the body's facing (yaw target) somewhere, e.g. at spawn or for tests.
func set_facing(yaw: float) -> void:
	_facing = yaw
	_facing_set = true


## Grounded = the body touches something below it (contact normal pointing up). A ray is only a
## fallback: Jolt ray queries miss the hand-built concave mushroom dome now and then (2026-12-01).
func _probe_ground(body: Player) -> bool:
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state != null:
		for i: int in state.get_contact_count():
			if state.get_contact_local_normal(i).y > 0.6:
				return true
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var from: Vector3 = body.global_position + Vector3.UP * GROUND_PROBE_FROM
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * GROUND_PROBE_DEPTH)
	q.collision_mask = 1  # world only
	q.exclude = [body.get_rid()]
	return not space.intersect_ray(q).is_empty()


func _emit_state(on_floor: bool, moving: bool, sprinting: bool) -> void:
	if on_floor and not _was_on_floor:
		landed.emit()
	if moving != _was_moving:
		if moving:
			movement_started.emit()
		else:
			movement_stopped.emit()
	if sprinting != _was_sprinting:
		sprint_toggled.emit(sprinting)
	_was_on_floor = on_floor
	_was_moving = moving
	_was_sprinting = sprinting
