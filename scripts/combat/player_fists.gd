class_name PlayerFists
extends Node
## Server-only physics fists of one Player (Sprint 04, TASK-043). Two invisible RigidBody3D
## spheres, driven by springs toward rest / strike points in body space. A punch arms one arm
## for fist_armed_time; the first contact with another player at relative speed >= punch_min_speed
## emits fist_impact. The punch pose on screen stays in PlayerAnimation (presentation only).

signal fist_impact(target: Player, speed: float, direction: Vector3)

const FIST_RADIUS: float = 0.14
const FIST_MASS: float = 3.0
## Body space: origin at the feet, forward is -Z. Heights include the 0.9 m capsule centre.
const FIST_REST := Vector3(0.38, 1.0, 0.0)
const SHOULDER := Vector3(0.32, 1.25, 0.0)
## Fists collide with player bodies only (layer 2): no floor, no walls, no other fists.
const PLAYERS_LAYER: int = 2
## A fist farther than this from its target point is teleported (never lose a fist).
const SNAP_DISTANCE: float = 1.6
const STRIKE_GAIN_MULT: float = 1.0
## Spinning fast flings the arms outward (centrifugal): rest point while spinning, and the
## yaw rates (rad/s) where this starts / is full. Spinning punches then strike with the
## arm's full tangential speed (the strongest move, like physics party brawlers).
const SPIN_REST := Vector3(1.2, 1.15, -0.1)
const SPIN_ARMS_FROM: float = 6.0
const SPIN_ARMS_FULL: float = 15.0

var _player: Player
var _fists: Array[RigidBody3D] = []
## Velocities from the previous physics frame: contact signals arrive AFTER the solver has
## already slowed the fist, so the impact speed must come from before the contact.
var _prev_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Seconds left in which the arm deals damage (also the strike pose time).
var _armed_left: Array[float] = [0.0, 0.0]
var _hit_this_punch: Array[Node] = []


## Server only. Called once by the owner in _ready.
func setup(player: Player) -> void:
	_player = player
	if not multiplayer.is_server():
		return
	for i: int in 2:
		_fists.append(_make_fist(i))


## Server only: a punch with this arm (0 left, 1 right) starts.
func punch(arm: int) -> void:
	if _fists.is_empty():
		return
	_armed_left[arm] = _player.stats.fist_armed_time
	_hit_this_punch.clear()


func _make_fist(i: int) -> RigidBody3D:
	var f := RigidBody3D.new()
	f.name = "Fist%d" % i
	f.mass = FIST_MASS
	f.gravity_scale = 0.0
	f.can_sleep = false
	f.continuous_cd = true
	f.contact_monitor = true
	f.max_contacts_reported = 4
	f.collision_layer = 0
	f.collision_mask = PLAYERS_LAYER
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = FIST_RADIUS
	cs.shape = sp
	f.add_child(cs)
	add_child(f)
	f.global_position = _world_point(_body_point(FIST_REST, i))
	f.add_collision_exception_with(_player)
	_player.add_collision_exception_with(f)
	f.body_entered.connect(_on_fist_body_entered.bind(i))
	return f


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _fists.is_empty():
		return
	for i: int in 2:
		_prev_vel[i] = _fists[i].linear_velocity
		_armed_left[i] = maxf(_armed_left[i] - delta, 0.0)
		_drive(i, delta)


## Spring toward the rest or strike point. Rides the body's velocity at the anchor point, so a
## running or spinning attacker carries its fists (their speed relative to the target is the punch).
func _drive(i: int, delta: float) -> void:
	var f: RigidBody3D = _fists[i]
	var striking: bool = _armed_left[i] > 0.0
	var spin_w: float = clampf((absf(_player.angular_velocity.y) - SPIN_ARMS_FROM) / (SPIN_ARMS_FULL - SPIN_ARMS_FROM), 0.0, 1.0)
	var local: Vector3 = _body_point(FIST_REST.lerp(SPIN_REST, spin_w), i)
	if striking:
		var sh: Vector3 = _body_point(SHOULDER, i)
		var s: float = _player.power_ups.body_scale()
		local = sh + Vector3(-signf(sh.x) * 0.2 * s, 0.0, -_player.stats.punch_reach * s)
	var target: Vector3 = _world_point(local)
	var anchor_vel: Vector3 = _player.linear_velocity + _player.angular_velocity.cross(target - _player.global_position)
	# Out of play or held: the fist sits at rest (no strikes from a carried or dead player).
	if not _player.is_alive or _player.grab.is_held():
		f.global_position = _world_point(_body_point(FIST_REST, i))
		f.linear_velocity = anchor_vel
		return
	var gain: float = _player.stats.fist_gain * (STRIKE_GAIN_MULT if striking else 1.0)
	var to: Vector3 = target - f.global_position
	f.linear_velocity += (to * gain * gain - (f.linear_velocity - anchor_vel) * gain * 1.2) * delta
	if to.length() > SNAP_DISTANCE:
		f.global_position = target
		f.linear_velocity = anchor_vel


## Contact with a body on layer 2. Only a striking arm, only once per punch, only another living player.
func _on_fist_body_entered(other: Node, arm: int) -> void:
	var target := other as Player
	if target == null or target == _player or not target.combat.is_hittable:
		return
	if _armed_left[arm] <= 0.0 or target in _hit_this_punch:
		return
	# A grown body swings a longer, faster arm: count the swing at normal size, so the bonus comes
	# only from the power-up data (measured: 2.2x instead of 1.3x damage without this).
	var swing: Vector3 = (_prev_vel[arm] - _player.prev_velocity) / _player.power_ups.body_scale()
	var rel: Vector3 = _player.prev_velocity + swing - target.prev_velocity
	var speed: float = rel.length()
	if speed < _player.stats.punch_min_speed:
		return
	_hit_this_punch.append(target)
	fist_impact.emit(target, speed, rel.normalized())


## Body-space point of fist i, scaled by the owner's power-up size (Growth).
func _body_point(v: Vector3, i: int) -> Vector3:
	return _side(v, i) * _player.power_ups.body_scale()


func _side(v: Vector3, i: int) -> Vector3:
	return Vector3(v.x * (-1.0 if i == 0 else 1.0), v.y, v.z)


func _world_point(local: Vector3) -> Vector3:
	return _player.global_transform * local
