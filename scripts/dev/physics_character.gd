class_name PhysicsCharacter
extends RigidBody3D
## TASK-040 spike (sandbox only, not used by the game yet): a physics character.
## One rigid body kept upright by a balance controller, moved by forces (it slides, carries
## momentum, gets shoved and knocked over), plus two physics fists on springy "arms".

signal fist_hit(fist: RigidBody3D, other: Node, rel_speed: float)

@export var walk_speed: float = 6.0
@export var run_speed: float = 9.5
## Max horizontal acceleration toward the target velocity (lower = slidier).
@export var ground_accel: float = 28.0
@export var air_accel: float = 6.0
@export var jump_speed: float = 6.0
## Balance: angular PD on the up axis (1/s) and on yaw toward the facing direction.
@export var balance_gain: float = 8.0
@export var balance_damping: float = 0.55
@export var yaw_gain: float = 12.0
@export var turn_rate_max: float = 21.0
## Fists: spring toward their target point (1/s); punch reach and duration.
@export var fist_gain: float = 22.0
@export var punch_reach: float = 0.95
@export var punch_time: float = 0.14
@export var punch_cooldown: float = 0.3

const HALF_HEIGHT: float = 0.9
const SHOULDER := Vector3(0.32, 0.35, 0.0)
const FIST_REST := Vector3(0.38, 0.1, -0.32)

## Input (set by the driver).
var move_input: Vector2 = Vector2.ZERO
var run: bool = false
var balance_enabled: bool = true
## 0..1, how strongly balance acts (ramps in after a knockout).
var balance_weight: float = 1.0

var fists: Array[RigidBody3D] = []
var _facing: float = 0.0
var _jump_pending: bool = false
var _punch_arm: int = 0
var _punch_left: Array[float] = [0.0, 0.0]
var _since_punch: float = 10.0
var _grounded: bool = false
## Velocities from the previous physics frame: contact signals arrive AFTER the solver has
## already slowed the fist, so the impact speed must come from before the contact.
var _fist_prev_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var prev_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	mass = 60.0
	can_sleep = false
	continuous_cd = true
	var mat := PhysicsMaterial.new()
	mat.friction = 0.15
	physics_material_override = mat
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = HALF_HEIGHT * 2.0
	shape.shape = cap
	add_child(shape)
	var mesh := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.4
	cm.height = HALF_HEIGHT * 2.0
	mesh.mesh = cm
	add_child(mesh)
	var nose := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.25, 0.15, 0.2)
	nose.mesh = nm
	nose.position = Vector3(0.0, 0.55, -0.42)
	add_child(nose)
	_facing = rotation.y
	contact_monitor = true
	max_contacts_reported = 4
	for i: int in 2:
		fists.append(_make_fist(i))


func _make_fist(i: int) -> RigidBody3D:
	var f := RigidBody3D.new()
	f.name = "Fist%d" % i
	f.mass = 3.0
	f.gravity_scale = 0.0
	f.can_sleep = false
	f.continuous_cd = true
	f.contact_monitor = true
	f.max_contacts_reported = 4
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.14
	cs.shape = sp
	f.add_child(cs)
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	m.mesh = sm
	f.add_child(m)
	f.top_level = true
	add_child(f)
	f.global_position = global_transform * _side(FIST_REST, i)
	f.add_collision_exception_with(self)
	add_collision_exception_with(f)
	f.body_entered.connect(_on_fist_body_entered.bind(f))
	return f


func _side(v: Vector3, i: int) -> Vector3:
	return Vector3(v.x * (-1.0 if i == 0 else 1.0), v.y, v.z)


func jump() -> void:
	_jump_pending = true


func punch() -> void:
	if _since_punch < punch_cooldown or not balance_enabled:
		return
	_since_punch = 0.0
	_punch_left[_punch_arm] = punch_time
	_punch_arm = 1 - _punch_arm


func set_facing(yaw: float) -> void:
	_facing = yaw


func is_grounded() -> bool:
	return _grounded


func tilt_deg() -> float:
	return rad_to_deg(global_basis.y.normalized().angle_to(Vector3.UP))


func _physics_process(delta: float) -> void:
	prev_velocity = linear_velocity
	for i: int in fists.size():
		_fist_prev_vel[i] = fists[i].linear_velocity
	_since_punch += delta
	_grounded = _ray_ground()
	# Movement: accelerate horizontal velocity toward the target (forces, so it slides).
	var target := Vector3(move_input.x, 0.0, move_input.y) * (run_speed if run else walk_speed)
	var v := linear_velocity
	var horiz := Vector3(v.x, 0.0, v.z)
	if balance_enabled:
		var accel: float = ground_accel if _grounded else air_accel
		var dv: Vector3 = (target - horiz).limit_length(accel * delta)
		linear_velocity += dv
		if move_input.length() > 0.1:
			_facing = atan2(-move_input.x, -move_input.y)
		if _jump_pending and _grounded:
			linear_velocity.y = jump_speed
	_jump_pending = false
	_balance(delta)
	_drive_fists(delta)


func _balance(delta: float) -> void:
	if not balance_enabled:
		return
	var w: float = balance_weight
	var up: Vector3 = global_basis.y.normalized()
	var axis: Vector3 = up.cross(Vector3.UP)
	var s: float = axis.length()
	var corr := Vector3.ZERO
	if s > 0.0001:
		var angle: float = atan2(s, up.dot(Vector3.UP))
		corr = axis / s * angle * balance_gain * balance_gain * w
	var av: Vector3 = angular_velocity
	var tilt_av := Vector3(av.x, 0.0, av.z)
	corr -= tilt_av * 2.0 * balance_gain * balance_damping * w
	# Yaw toward facing.
	var yaw: float = global_rotation.y
	var yaw_err: float = angle_difference(yaw, _facing)
	var yaw_rate: float = clampf(yaw_err * yaw_gain, -turn_rate_max, turn_rate_max)
	corr.y += (yaw_rate - av.y) * 10.0 * w
	angular_velocity += corr * delta


func _drive_fists(delta: float) -> void:
	for i: int in 2:
		var f: RigidBody3D = fists[i]
		var local: Vector3 = _side(FIST_REST, i)
		if _punch_left[i] > 0.0:
			_punch_left[i] -= delta
			local = _side(SHOULDER, i) + Vector3(-signf(_side(SHOULDER, i).x) * 0.2, 0.0, -punch_reach)
		var target: Vector3 = global_transform * local
		# Velocity of the body at the fist's anchor point (so fists ride along with spin/run).
		var anchor_vel: Vector3 = linear_velocity + angular_velocity.cross(target - global_position)
		var gain: float = fist_gain * (1.6 if _punch_left[i] > 0.0 else 1.0)
		var to: Vector3 = target - f.global_position
		f.linear_velocity += (to * gain * gain - (f.linear_velocity - anchor_vel) * gain * 1.2) * delta
		if to.length() > 1.6:
			f.global_position = target  # never lose a fist
			f.linear_velocity = anchor_vel


func _ray_ground() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * (HALF_HEIGHT + 0.15))
	q.exclude = [get_rid()] + fists.map(func(f: RigidBody3D) -> RID: return f.get_rid())
	return not space.intersect_ray(q).is_empty()


func _on_fist_body_entered(other: Node, f: RigidBody3D) -> void:
	var other_vel := Vector3.ZERO
	if other is PhysicsCharacter:
		other_vel = (other as PhysicsCharacter).prev_velocity
	elif other is RigidBody3D:
		other_vel = (other as RigidBody3D).linear_velocity
	var fist_vel: Vector3 = _fist_prev_vel[fists.find(f)]
	fist_hit.emit(f, other, (fist_vel - other_vel).length())
