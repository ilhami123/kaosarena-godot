class_name PlayerGrab
extends Node
## Grab state of one player. Server: detection, attach, carry, release. Every peer: replicated
## ids drive presentation (holding_changed / held_changed).

signal holding_changed(holding: bool)   # every peer (carrier side)
signal held_changed(held: bool)         # every peer (target side)
signal reach_started                   # every peer: both arms go out
signal grabbed(target: Player)          # server
signal released(target: Player, throw_velocity: Vector3)  # server

## Extra hold height (m) per +1.0 of the carrier's body scale (Growth).
const CARRY_LIFT_PER_SCALE: float = 1.5

## Replicated: peer id of the player this one carries (0 = none) / is carried by (0 = none).
var held_peer_id: int = 0:
	set = _set_held_peer_id
var held_by_peer_id: int = 0:
	set = _set_held_by_peer_id

## Replicated event counter: one more reach (E pressed, hands go out), hit or miss.
var reach_seq: int = 0:
	set = _set_reach_seq
## Server: the player this one carries, and the player carrying this one.
var holding: Player = null
var holder: Player = null
var escape: GrabEscape = GrabEscape.new()  # server: breaking free while held
var _player: Player
var _attempt_left: float = 0.0
var _reach_left: float = 0.0
## Server: the lift of the current hold (see GrabLift), and a throw pressed before it was done.
var _lift_time: float = 0.0
var _lift_start: Transform3D = Transform3D.IDENTITY
var _throw_queued: bool = false
var _query_shape: SphereShape3D = SphereShape3D.new()
var _base_com: Vector3 = Vector3.ZERO


func setup(player: Player) -> void:
	_player = player
	escape.setup(player)
	held_changed.connect(_on_held_changed)


## Every peer: while held, this player's visuals are locked to the carrier's visuals (no network
## lag between the two), and its limbs dangle as a ragdoll.
func _on_held_changed(held: bool) -> void:
	_player.on_held_presentation(held, _player.get_parent().get_node_or_null(NodePath(str(held_by_peer_id))) as Player if held else null)


## Every peer: where a carried player is held, in the carrier's space; higher while the carrier is
## grown, and moving smoothly with its size (read every frame).
func carry_offset() -> Vector3:
	return _player.stats.hold_offset + Vector3.UP * (_player.power_ups.smooth_scale - 1.0) * CARRY_LIFT_PER_SCALE


func is_holding() -> bool:
	return held_peer_id != 0


## Arms out, or someone or a bomb in the hands: no punching.
func is_busy() -> bool:
	return is_holding() or _player.bombs.is_holding() or _reach_left > 0.0 or _attempt_left > 0.0


func lift_progress() -> float:
	return GrabLift.progress(_lift_time, _player.stats.grab_lift_time)


## Every peer: the visuals of the player this one carries (null = not here).
func held_visual() -> Node3D:
	return _player.get_parent().get_node_or_null("%d/VisualRoot" % held_peer_id) as Node3D


func is_held() -> bool:
	return held_by_peer_id != 0


## Server only. `pressed`: E was pressed this tick (press = grab, press again = throw).
## `can_act`: not knocked down, dying or held, controls on.
func server_step(pressed: bool, can_act: bool, delta: float) -> void:
	escape.tick(delta)
	if is_held() and not is_instance_valid(holder):
		held_by_peer_id = 0  # carrier gone without a release: free ourselves
		holder = null
	if not _has_target():
		_detach(Vector3.ZERO)  # target gone or eliminated: clear the state
	if _has_target():
		_throw_queued = _throw_queued or pressed
		if _throw_queued and lift_progress() >= 1.0:
			release(throw_velocity())
		return
	if not can_act or is_held():
		_reach_left = 0.0
		_attempt_left = 0.0
		return
	if pressed and _reach_left <= 0.0 and _attempt_left <= 0.0:
		_reach_left = _player.stats.grab_reach_time
		_attempt_left = _player.stats.grab_attempt_time
		reach_seq += 1
	if _reach_left > 0.0:
		_reach_left -= delta
	elif _attempt_left > 0.0:
		_attempt_left -= delta
		_try_grab()


## Server only. Let go of the held player with the given velocity (TASK-034/035 throw).
func release(throw_velocity: Vector3) -> void:
	_detach(throw_velocity)


## Server, every tick: carrier and held player are ONE rigid body (GrabBody.merge); the held body is
## frozen and follows the carrier exactly. Every peer draws it locked to the carrier's visuals.
func carry_tick() -> void:
	if not _has_target():
		return
	var shape := _player.get_node_or_null(^"HeldShape") as CollisionShape3D
	if lift_progress() < 1.0:
		_lift_time += get_physics_process_delta_time()
		if shape != null and lift_progress() >= 1.0:
			shape.disabled = false
	if shape != null:
		GrabBody.place(shape, carry_offset())
	holding.global_transform = carried_transform()


## Where the held body is right now: on its way up, then at hold_transform().
func carried_transform() -> Transform3D:
	return _player.global_transform * GrabLift.pose(_lift_start, GrabLift.hold_local(carry_offset()), lift_progress())


## Server: the carrier is falling (spin, broken balance, a hard hit): the held player falls too
## and slips out of the hands with the momentum it has right now.
func drop_falling() -> void:
	if not _has_target():
		return
	var target: Player = holding
	var spin: float = _player.yaw_rate
	_detach(Vector3.ZERO)
	target.throw_knock_down(Vector3(target.linear_velocity.x, 0.0, target.linear_velocity.z), spin * 0.5)
	target.last_hit_by = _player.owner_peer_id


## Server: a carrier or a held player leaving the tree frees the other side.
func _exit_tree() -> void:
	if not multiplayer.is_server():
		return
	if _has_target():
		_detach(Vector3.ZERO)
	if is_instance_valid(holder):
		holder.grab._detach(Vector3.ZERO)


## The held body's OWN momentum plus the toss. The body rides on the spin axis, so a spin gives it
## no speed by itself: the arms swing it out at the release (yaw rate x throw_spin_share).
func throw_velocity() -> Vector3:
	var stats: PlayerStats = _player.stats
	var toss: float = (stats.throw_base + absf(_player.yaw_rate) * stats.throw_spin_share * _player._spin.build(stats.throw_spin_full_angle)) * _player.power_ups.throw_mult()
	var v: Vector3 = _carried_velocity() * stats.throw_velocity_share + _forward() * toss
	v.y = maxf(v.y, 0.0) + stats.throw_lift + (0.0 if _player.is_on_floor() else stats.throw_jump_bonus)
	return v


func _carried_velocity() -> Vector3:
	var arm: Vector3 = carried_transform() * GrabLift.CENTER - _player.global_transform * _player.center_of_mass
	return _player.linear_velocity + _player.angular_velocity.cross(arm)


func _forward() -> Vector3:
	var f: Vector3 = -_player.global_basis.z
	return Vector3(f.x, 0.0, f.z).normalized()


func _has_target() -> bool:
	return is_instance_valid(holding) and holding.is_alive


## Server: nearest valid target in the grab sphere in front of the chest (not through the back).
func _try_grab() -> void:
	var stats: PlayerStats = _player.stats
	_query_shape.radius = stats.grab_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _query_shape
	params.transform = Transform3D(Basis(), _player.global_transform * Vector3(0.0, stats.grab_height, -stats.grab_reach))
	params.collision_mask = 2
	params.exclude = [_player.get_rid()]
	var hits: Array = _player.get_world_3d().direct_space_state.intersect_shape(params, 16)
	var forward: Vector3 = _forward()
	var origin: Vector3 = _player.global_position
	var best: Player = null
	var best_dist: float = INF
	for hit: Dictionary in hits:
		var other: Player = hit.get("collider") as Player
		if other == null or other == _player or not other.is_alive:
			continue
		if other.grab.is_held() or other.grab.is_holding() or other.grab.escape.is_immune():
			continue
		var to: Vector3 = other.global_position - origin
		to.y = 0.0
		var dist: float = to.length()
		if dist < 0.001 or forward.dot(to / dist) <= 0.2:
			continue
		if dist < best_dist:
			best_dist = dist
			best = other
	if best != null:
		_attach(best)
	elif _player.bombs.try_pick_up():  # nobody there: a bomb on the ground
		_attempt_left = 0.0


func _attach(target: Player) -> void:
	holding = target
	target.grab.holder = _player
	held_peer_id = target.owner_peer_id
	target.grab.held_by_peer_id = _player.owner_peer_id
	_player.add_collision_exception_with(target)
	target.add_collision_exception_with(_player)
	target.set_carried(true)
	_base_com = _player.center_of_mass
	GrabBody.merge(_player, target, carry_offset(), _base_com)
	_player.refresh_mass()
	_lift_start = _player.global_transform.affine_inverse() * target.global_transform
	_lift_time = 0.0
	_throw_queued = false
	_attempt_left = 0.0
	grabbed.emit(target)


func _detach(throw_velocity: Vector3) -> void:
	var target: Player = holding if _has_target() else null
	if target != null:
		target.grab.holder = null
		target.grab.held_by_peer_id = 0
		_player.remove_collision_exception_with(target)
		target.remove_collision_exception_with(_player)
		var carried_vel: Vector3 = _carried_velocity()
		GrabBody.split(_player, target, _base_com)
		target.global_transform = carried_transform()
		target.set_carried(false)
		# Leaves with the momentum it had as part of the carrier (plus the toss when thrown).
		target.velocity = throw_velocity if throw_velocity.length() > 0.0 else carried_vel
		target.angular_velocity = _player.angular_velocity
		if throw_velocity.length() > 0.0:
			_apply_throw(target, throw_velocity)
	holding = null
	held_peer_id = 0
	if target != null:
		_player.refresh_mass()
		released.emit(target, throw_velocity)


## Server: a throw counts as the thrower's hit; a fast horizontal throw knocks the target down.
func _apply_throw(target: Player, v: Vector3) -> void:
	var stats: PlayerStats = _player.stats
	target.last_hit_by = _player.owner_peer_id
	var h := Vector3(v.x, 0.0, v.z)
	if h.length() > stats.throw_knockdown_speed:
		target.throw_knock_down(h, _player.yaw_rate * 0.5)


func _set_reach_seq(value: int) -> void:
	if value == reach_seq:
		return
	reach_seq = value
	if value > 0:
		reach_started.emit()


func _set_held_peer_id(value: int) -> void:
	if value == held_peer_id:
		return
	held_peer_id = value
	holding_changed.emit(value != 0)


func _set_held_by_peer_id(value: int) -> void:
	if value == held_by_peer_id:
		return
	held_by_peer_id = value
	held_changed.emit(value != 0)
