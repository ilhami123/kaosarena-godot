class_name PlayerLocomotion
extends Node
## Procedural walk cycle and spring body sway (presentation only, every peer).
## Reads motion from the VisualRoot (parent), so it needs no replication.

@export var skeleton_path: NodePath
@export var model_path: NodePath
@export_group("Walk")
## Hip-to-ground leg length (m). Stride is derived from it so feet do not slide.
@export var leg_length: float = 0.45
## Leg swing at a slow walk and at sprint speed; stride grows with speed.
@export var min_swing_deg: float = 28.0
@export var leg_swing_deg: float = 50.0
## Horizontal speed (m/s) below which the walk cycle fades out.
@export var idle_speed: float = 0.3
@export var arm_swing_deg: float = 28.0
@export var bob_height: float = 0.06
@export var air_tuck_deg: float = 25.0
## Vertical speed (m/s) above which the player counts as airborne.
@export var air_vertical_speed: float = 1.5
@export var blend_rate: float = 10.0
@export_group("Sway")
## Forward lean (radians) at sprint speed.
@export var run_lean: float = 0.05
## Lean (radians) per m/s² of acceleration, opposite to it (inertia).
@export var inertia_lean: float = 0.012
@export var max_tilt: float = 0.45
@export var spring_stiffness: float = 120.0
@export var spring_damping: float = 9.0
@export var velocity_smoothing: float = 20.0
## Raw speeds above this (m/s) are teleports (spawn/snap) and are ignored.
@export var teleport_speed: float = 40.0

const SIDES: Array[String] = ["L", "R"]
const SCALE_RATE: float = 12.0  # 1/s: about 0.25 s to reach a new size

var _visual: Node3D
var _skeleton: Skeleton3D
var _model: Node3D
var _model_base: Basis = Basis.IDENTITY
var _sprint_speed: float = 9.5
var _legs: PackedInt32Array = PackedInt32Array()
var _arms: PackedInt32Array = PackedInt32Array()
var _hips: int = -1
var _hips_rest: Vector3 = Vector3.ZERO
var _rest_rot: Dictionary[int, Quaternion] = {}
## Skeleton X axis expressed in each bone's local rest frame (swing axis).
var _swing_axis: Dictionary[int, Vector3] = {}
var _last_pos: Vector3 = Vector3.INF
var _vel: Vector3 = Vector3.ZERO
var _phase: float = 0.0
var _swing_amp: float = 0.0
var _walk_w: float = 0.0
var _air_w: float = 0.0
var _tilt: Vector2 = Vector2.ZERO
var _tilt_vel: Vector2 = Vector2.ZERO
## Power-up size: body_scale is the target, _scale eases toward it (a visible "pop").
var body_scale: float = 1.0
var _scale: float = 1.0


## Tuning only (DevTuning): changes the speed scale without re-running setup (which would
## re-capture the current model tilt as the base and duplicate the leg list).
## True while someone carries this player: the body stays locked to the hands, no sway of its own.
var carried: bool = false


## Normal size at once (a knockdown: the ragdoll skeleton must not be scaled).
func snap_scale() -> void:
	body_scale = 1.0
	_scale = 1.0


func set_sprint_speed(sprint_speed: float) -> void:
	_sprint_speed = maxf(sprint_speed, 0.1)


func setup(sprint_speed: float) -> void:
	_sprint_speed = maxf(sprint_speed, 0.1)
	_visual = get_parent() as Node3D
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_model = get_node_or_null(model_path) as Node3D
	if _skeleton == null or _model == null or _visual == null:
		push_error("PlayerLocomotion: skeleton/model not found")
		return
	_model_base = _model.transform.basis
	_hips = _skeleton.find_bone("Hips")
	_hips_rest = _skeleton.get_bone_rest(_hips).origin
	for side: String in SIDES:
		_legs.append(_skeleton.find_bone("Leg." + side))
		_arms.append(_skeleton.find_bone("UpperArm." + side))
	for bone: int in _legs + _arms:
		_rest_rot[bone] = _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var g: Basis = _skeleton.get_bone_global_rest(bone).basis.orthonormalized()
		_swing_axis[bone] = (g.inverse() * Vector3.RIGHT).normalized()


func _process(delta: float) -> void:
	if _skeleton == null or delta <= 0.0:
		return
	var accel: Vector3 = _update_velocity(delta)
	var local_vel: Vector3 = _visual.global_basis.orthonormalized().inverse() * _vel
	var local_acc: Vector3 = _visual.global_basis.orthonormalized().inverse() * accel
	var speed_ratio: float = clampf(Vector2(_vel.x, _vel.z).length() / _sprint_speed, 0.0, 1.0)
	var airborne: bool = absf(_vel.y) > air_vertical_speed
	var k: float = 1.0 - exp(-blend_rate * delta)
	var h_speed: float = Vector2(_vel.x, _vel.z).length()
	var moving: bool = not airborne and h_speed > idle_speed
	_walk_w = lerpf(_walk_w, 1.0 if moving else 0.0, k)
	_air_w = lerpf(_air_w, 1.0 if airborne else 0.0, k)
	# One cycle = two steps; each step moves the body 2 * leg * sin(swing). Advancing the
	# phase by distance travelled keeps the planted foot still on the ground.
	_swing_amp = deg_to_rad(lerpf(min_swing_deg, leg_swing_deg, speed_ratio))
	var cycle_length: float = 4.0 * leg_length * _scale * sin(_swing_amp)
	if not airborne and cycle_length > 0.0:
		_phase = fmod(_phase + TAU * h_speed * delta / cycle_length, TAU)
	_apply_walk()
	_update_sway(-local_vel.z / _sprint_speed, local_acc, delta)


## Smoothed velocity of the VisualRoot; returns the acceleration of this frame.
func _update_velocity(delta: float) -> Vector3:
	var pos: Vector3 = _visual.global_position
	if _last_pos == Vector3.INF:
		_last_pos = pos
		return Vector3.ZERO
	var raw: Vector3 = (pos - _last_pos) / delta
	_last_pos = pos
	if raw.length() > teleport_speed:
		return Vector3.ZERO
	var prev: Vector3 = _vel
	_vel = _vel.lerp(raw, 1.0 - exp(-velocity_smoothing * delta))
	return (_vel - prev) / delta


func _apply_walk() -> void:
	# Triangle wave: the stance leg sweeps back at constant speed (= body speed), so the
	# planted foot does not slide; a sine would make it slip mid-stance.
	var swing: float = (2.0 / PI) * asin(sin(_phase)) * _swing_amp * _walk_w
	var tuck: float = -deg_to_rad(air_tuck_deg) * _air_w
	for i: int in SIDES.size():
		var sign_i: float = 1.0 if i == 0 else -1.0
		_set_swing(_legs[i], swing * sign_i + tuck)
		# Arms counter-swing: left arm moves with the right leg.
		_set_swing(_arms[i], -sin(_phase) * deg_to_rad(arm_swing_deg) * _walk_w * sign_i)
	var bob: float = -bob_height * _walk_w * absf(sin(_phase))
	_skeleton.set_bone_pose_position(_hips, _hips_rest + Vector3(0.0, bob, 0.0))


func _set_swing(bone: int, angle: float) -> void:
	_skeleton.set_bone_pose_rotation(bone, _rest_rot[bone] * Quaternion(_swing_axis[bone], angle))


## Spring tilt of the whole model around the feet. `forward_ratio` = forward speed / sprint
## speed; `local_acc` is in VisualRoot space (forward = -Z). tilt.x/.y = top displacement x/z.
func _update_sway(forward_ratio: float, local_acc: Vector3, delta: float) -> void:
	var target := Vector2(0.0, -run_lean * clampf(forward_ratio, -1.0, 1.0))
	target -= Vector2(local_acc.x, local_acc.z) * inertia_lean
	target = target.limit_length(max_tilt) if not carried else Vector2.ZERO
	_tilt_vel += ((target - _tilt) * spring_stiffness - _tilt_vel * spring_damping) * delta
	_tilt = (_tilt + _tilt_vel * delta).limit_length(max_tilt)
	# Rotation about X by tilt.y moves the top along Z; about Z by -tilt.x moves it along X.
	var tilt_basis := Basis(Vector3.RIGHT, _tilt.y) * Basis(Vector3.BACK, -_tilt.x)
	_scale = lerpf(_scale, body_scale, 1.0 - exp(-SCALE_RATE * delta))
	_model.transform.basis = tilt_basis * Basis.from_scale(Vector3.ONE * _scale) * _model_base
