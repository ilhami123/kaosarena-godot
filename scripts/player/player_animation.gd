class_name PlayerAnimation
extends Node
## Procedural bone animation (presentation only). Runs on every peer from replicated events.

## Path to the model's Skeleton3D (set in player.tscn).
@export var skeleton_path: NodePath
## Skeleton-space directions (character faces +Z). Left side; right side mirrors X.
@export var windup_upper_dir: Vector3 = Vector3(0.35, -0.45, -0.8)
@export var windup_lower_dir: Vector3 = Vector3(0.0, 0.6, 0.8)
@export var punch_upper_dir: Vector3 = Vector3(0.1, 0.05, 1.0)
@export var punch_lower_dir: Vector3 = Vector3(0.05, 0.05, 1.0)
## Extra reach at the hit frame: torso turns into the punch, leans, shoulder slides forward.
@export var punch_twist_deg: float = 40.0
@export var punch_lean_deg: float = 16.0
@export var punch_shoulder_slide: float = 0.18
## Hit flinch: Spine/Head tilt away from the hit (degrees per tier LIGHT/MEDIUM/HEAVY).
@export var flinch_deg: PackedFloat32Array = PackedFloat32Array([8.0, 16.0, 26.0])
@export var flinch_in: float = 0.06
@export var flinch_out: float = 0.3
## Head flinch as a fraction of the spine flinch.
@export var head_flinch_ratio: float = 0.6

const SIDES: Array[String] = ["L", "R"]

var _skeleton: Skeleton3D
var _windup: float = 0.08
var _active: float = 0.1
var _recovery: float = 0.2
## Per arm (0 L, 1 R): [upper_bone, lower_bone]
var _bones: Array[PackedInt32Array] = []
## Per arm: local rotations [rest_u, rest_l, windup_u, windup_l, punch_u, punch_l]
var _poses: Array[Array] = []
var _arm: int = -1
var _spine: int = -1
var _spine_rest: Quaternion = Quaternion.IDENTITY
var _head: int = -1
var _head_rest: Quaternion = Quaternion.IDENTITY
var _spine_base: Quaternion = Quaternion.IDENTITY
var _flinch_axis: Vector3 = Vector3.RIGHT
var _flinch_angle: float = 0.0
var _flinch_time: float = -1.0
## Per arm: spine rotation at the hit frame.
var _spine_punch: Array[Quaternion] = []
## Per arm: upper arm rest position (parent space).
var _shoulder_rest: Array[Vector3] = []
var _time: float = 0.0
## Grabbing (both arms, see GrabArms) / being carried (limbs dangle, eased in).
var _grab_arms: GrabArms = GrabArms.new()
var _held: bool = false
var _held_w: float = 0.0
@export var dangle_blend_time: float = 0.3
## Held overhead: arms and legs dangle toward gravity on a swinging spring (skeleton space).
@export var dangle_stiffness: float = 7.0
@export var dangle_damping: float = 0.35
var _dangle_dir: Vector3 = Vector3.DOWN
var _dangle_vel: Vector3 = Vector3.ZERO
var _limbs: Array[PackedInt32Array] = []  # [upper, lower] arms L/R then legs L/R


func setup(windup: float, active: float, recovery: float) -> void:
	_windup = windup
	_active = active
	_recovery = recovery
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if _skeleton == null:
		push_error("PlayerAnimation: skeleton not found")
		return
	_bones.clear()
	_poses.clear()
	_spine_punch.clear()
	_shoulder_rest.clear()
	_spine = _skeleton.find_bone("Spine")
	_spine_rest = _rest(_spine)
	_spine_base = _spine_rest
	_head = _skeleton.find_bone("Head")
	_head_rest = _rest(_head)
	_grab_arms.setup(self)
	_limbs.clear()
	for limb: String in ["UpperArm.L|LowerArm.L", "UpperArm.R|LowerArm.R", "Leg.L|Foot.L", "Leg.R|Foot.R"]:
		var parts: PackedStringArray = limb.split("|")
		_limbs.append(PackedInt32Array([_skeleton.find_bone(parts[0]), _skeleton.find_bone(parts[1])]))
	for i: int in SIDES.size():
		var mirror := Vector3(-1.0 if i == 1 else 1.0, 1.0, 1.0)
		var upper: int = _skeleton.find_bone("UpperArm." + SIDES[i])
		var lower: int = _skeleton.find_bone("LowerArm." + SIDES[i])
		_bones.append(PackedInt32Array([upper, lower]))
		var w: Array[Quaternion] = _aim(upper, lower, windup_upper_dir * mirror, windup_lower_dir * mirror)
		var p: Array[Quaternion] = _aim(upper, lower, punch_upper_dir * mirror, punch_lower_dir * mirror)
		_poses.append([_rest(upper), _rest(lower), w[0], w[1], p[0], p[1]])
		_shoulder_rest.append(_skeleton.get_bone_rest(upper).origin)
		# Turning the left shoulder (+X) forward (+Z) is a negative turn about +Y.
		var twist := Quaternion(Vector3.UP, deg_to_rad(punch_twist_deg) * (-1.0 if i == 0 else 1.0))
		var lean := Quaternion(Vector3.RIGHT, deg_to_rad(punch_lean_deg))
		_spine_punch.append(_spine_rest * twist * lean)


func play_punch(arm: int) -> void:
	if _skeleton == null or arm < 0 or arm >= _bones.size():
		return
	if _arm >= 0 and _arm != arm:
		_apply(_arm, 0, 0, 1.0)  # snap the other arm back to rest
	_grab_arms.cancel()
	_arm = arm
	_time = 0.0


## Every peer: E pressed, both arms reach out for `duration` (longer if someone is caught).
func play_reach(duration: float) -> void:
	_drop_punch()
	_grab_arms.reach(duration)


## Every peer: the player caught someone (hands stay on the body while it is lifted) or let go.
func set_holding(holding: bool, held_visual: Node3D, lift_time: float) -> void:
	_drop_punch()
	if holding:
		_grab_arms.hold(held_visual, lift_time)
	else:
		_grab_arms.let_go()


## GrabArms: one arm straight along `dir` (skeleton space), blended over this frame's walk pose.
func pose_arm(arm: int, dir: Vector3, weight: float) -> void:
	var q: Array[Quaternion] = _aim(_bones[arm][0], _bones[arm][1], dir, dir)
	_blend_bone(_bones[arm][0], _skeleton.get_bone_pose_rotation(_bones[arm][0]), q[0], weight)
	_blend_bone(_bones[arm][1], _rest(_bones[arm][1]), q[1], weight)


func lean_spine(angle: float) -> void:
	_spine_base = _spine_rest * Quaternion(Vector3.RIGHT, angle)


func get_skeleton() -> Skeleton3D:
	return _skeleton


func upper_arm(arm: int) -> int:
	return _bones[arm][0]


func _blend_bone(bone: int, from: Quaternion, to: Quaternion, weight: float) -> void:
	_skeleton.set_bone_pose_rotation(bone, from.slerp(to, weight))


## Every peer: the player is grabbed (true) or let go (false): arms up, body sways.
func set_held(held: bool) -> void:
	_held = held
	if _skeleton == null:
		return
	_drop_punch()
	_grab_arms.cancel()
	_held_w = 0.0
	_dangle_vel = Vector3.ZERO
	_dangle_dir = _skeleton_down()
	for limb: PackedInt32Array in _limbs:
		_skeleton.set_bone_pose_rotation(limb[1], _rest(limb[1]))
	_spine_base = _spine_rest


## Held overhead: limbs hang toward world-down through a damped spring, so the carrier's turns
## and runs swing them (no physics joints: the held body never stretches).
func _dangle(delta: float) -> void:
	var down: Vector3 = _skeleton_down()
	_held_w = move_toward(_held_w, 1.0, delta / maxf(dangle_blend_time, 0.01))
	var k: float = dangle_stiffness
	_dangle_vel += ((down - _dangle_dir) * k * k - _dangle_vel * 2.0 * k * dangle_damping) * delta
	_dangle_dir = (_dangle_dir + _dangle_vel * delta).normalized()
	for i: int in _limbs.size():
		var side: float = -1.0 if i % 2 == 1 else 1.0
		var spread: Vector3 = Vector3(0.25 * side, 0.0, 0.0)  # limbs fan out a little
		var q: Array[Quaternion] = _aim(_limbs[i][0], _limbs[i][1], _dangle_dir + spread, _dangle_dir + spread * 0.5)
		_blend_bone(_limbs[i][0], _skeleton.get_bone_pose_rotation(_limbs[i][0]), q[0], _held_w)
		_blend_bone(_limbs[i][1], _rest(_limbs[i][1]), q[1], _held_w)


## Held: the arm swings out and up (wind-up), then slams down on the carrier's head below.
func _escape_punch(delta: float) -> void:
	if _arm < 0:
		return
	_time += delta
	var t: float = _time / GrabEscape.STRIKE_TIME
	var angle: float = 2.4 * _ease(t / 0.7) if t < 0.7 else lerpf(2.4, -0.4, clampf((t - 0.7) / 0.3, 0.0, 1.0))
	if t > 1.0:
		angle = lerpf(-0.4, 0.0, clampf((t - 1.0) / 0.8, 0.0, 1.0))
	var out := Vector3(-1.0 if _arm == 1 else 1.0, 0.0, 0.0)
	pose_arm(_arm, _dangle_dir * cos(angle) + out * sin(angle), clampf(t * 6.0, 0.0, 1.0))
	if t > 1.8:
		_arm = -1


func _skeleton_down() -> Vector3:
	return (_skeleton.global_basis.orthonormalized().inverse() * Vector3.DOWN).normalized()


func _drop_punch() -> void:
	if _arm >= 0:
		_apply(_arm, 0, 0, 1.0)
		_arm = -1


func _process(delta: float) -> void:
	if _skeleton == null:
		return
	if _held:
		_dangle(delta)
		_escape_punch(delta)
		_apply_spine_and_head(delta)
		return
	if _grab_arms.update(delta):
		_apply_spine_and_head(delta)
		return
	if _arm >= 0:
		_time += delta
		var t: float = _time
		if t < _windup:
			_apply(_arm, 0, 2, _ease(t / _windup))
		elif t < _windup + _active:
			_apply(_arm, 2, 4, _ease((t - _windup) / _active))
		elif t < _windup + _active + _recovery:
			_apply(_arm, 4, 0, _ease((t - _windup - _active) / _recovery))
		else:
			_apply(_arm, 0, 0, 1.0)
			_arm = -1
	_apply_spine_and_head(delta)


## Every peer: tilt Spine/Head away from the hit. `direction` is world space, horizontal.
func play_hit(tier: int, direction: Vector3) -> void:
	if _skeleton == null or flinch_deg.is_empty():
		return
	var local: Vector3 = _skeleton.global_basis.orthonormalized().inverse() * direction
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3.BACK
	# Rotating UP toward `local` moves the top of the body along the hit direction.
	_flinch_axis = Vector3.UP.cross(local.normalized()).normalized()
	_flinch_angle = deg_to_rad(flinch_deg[clampi(tier, 0, flinch_deg.size() - 1)])
	_flinch_time = 0.0
	# The server cancelled the punch on MEDIUM/HEAVY: drop the arm here too.
	if tier != HitInfo.Tier.LIGHT and _arm >= 0:
		_apply(_arm, 0, 0, 1.0)
		_arm = -1


func _apply_spine_and_head(delta: float) -> void:
	var w: float = 0.0
	if _flinch_time >= 0.0:
		_flinch_time += delta
		if _flinch_time < flinch_in:
			w = _ease(_flinch_time / flinch_in)
		elif _flinch_time < flinch_in + flinch_out:
			w = 1.0 - _ease((_flinch_time - flinch_in) / flinch_out)
		else:
			_flinch_time = -1.0
	var q := Quaternion(_flinch_axis, _flinch_angle * w)
	_skeleton.set_bone_pose_rotation(_spine, q * _spine_base)
	_skeleton.set_bone_pose_rotation(_head, Quaternion(_flinch_axis, _flinch_angle * w * head_flinch_ratio) * _head_rest)


## Blends upper+lower bones of one arm from pose pair `from` to pose pair `to` (indices 0/2/4).
func _apply(arm: int, from: int, to: int, w: float) -> void:
	var p: Array = _poses[arm]
	for k: int in 2:
		var a: Quaternion = p[from + k]
		var b: Quaternion = p[to + k]
		_skeleton.set_bone_pose_rotation(_bones[arm][k], a.slerp(b, w))
	# How much of the hit-frame pose (index 4) is in this blend: drives the extra reach.
	var reach: float = lerpf(1.0 if from == 4 else 0.0, 1.0 if to == 4 else 0.0, w)
	_spine_base = _spine_rest.slerp(_spine_punch[arm], reach)
	_skeleton.set_bone_pose_position(_bones[arm][0], _shoulder_rest[arm] + Vector3(0.0, 0.0, punch_shoulder_slide * reach))


func _rest(bone: int) -> Quaternion:
	return _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()


## Local rotations that point the upper bone along upper_dir and the lower bone along
## lower_dir (skeleton space), assuming the upper bone's parent is at rest.
func _aim(upper: int, lower: int, upper_dir: Vector3, lower_dir: Vector3) -> Array[Quaternion]:
	var parent_g: Basis = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(upper)).basis.orthonormalized()
	var upper_rest_g: Basis = _skeleton.get_bone_global_rest(upper).basis.orthonormalized()
	var lower_rest_g: Basis = _skeleton.get_bone_global_rest(lower).basis.orthonormalized()
	var upper_g: Basis = Basis(Quaternion(upper_rest_g.y.normalized(), upper_dir.normalized())) * upper_rest_g
	var lower_g: Basis = Basis(Quaternion(lower_rest_g.y.normalized(), lower_dir.normalized())) * lower_rest_g
	var upper_local: Quaternion = (parent_g.inverse() * upper_g).get_rotation_quaternion()
	var lower_local: Quaternion = (upper_g.inverse() * lower_g).get_rotation_quaternion()
	return [upper_local, lower_local]


func _ease(x: float) -> float:
	return ease(clampf(x, 0.0, 1.0), -2.0)
