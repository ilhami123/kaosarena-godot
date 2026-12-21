class_name GrabArms
extends RefCounted
## Both arms of a grabbing player (presentation only, every peer): they reach forward, hold on to
## the grabbed body while it is lifted, stay up while carrying, and swing forward on the throw.
## Directions and the spine lean are always eased, so the arms never snap.

enum Phase { NONE, REACH, HOLD, THROW }

## Skeleton space (character faces +Z, left arm +X; the right arm mirrors X).
const REACH_DIR := Vector3(0.12, -0.05, 1.0)
const OVERHEAD_DIR := Vector3(0.25, 1.0, 0.05)
## The hands hold the body this far left/right of its center (m).
const GRIP_HALF_WIDTH: float = 0.25
const DIR_RATE: float = 20.0
const RAISE_TIME: float = 0.1
const LOWER_TIME: float = 0.22
const THROW_TIME: float = 0.18
const REACH_LEAN_DEG: float = 18.0
const LIFT_BACK_LEAN_DEG: float = 12.0

var _anim: PlayerAnimation
var _phase: Phase = Phase.NONE
var _time: float = 0.0
var _reach_time: float = 0.4
var _lift_time: float = 0.5
var _weight: float = 0.0
var _lean: float = 0.0
var _dirs: Array[Vector3] = [REACH_DIR, REACH_DIR]
var _held_visual: Node3D = null


func setup(anim: PlayerAnimation) -> void:
	_anim = anim


## Both hands go out; they come back by themselves after `duration` if nothing was grabbed.
func reach(duration: float) -> void:
	_reach_time = duration
	_enter(Phase.REACH)


func hold(held_visual: Node3D, lift_time: float) -> void:
	_held_visual = held_visual
	_lift_time = lift_time
	_enter(Phase.HOLD)


func let_go() -> void:
	_held_visual = null
	_enter(Phase.THROW)


func cancel() -> void:
	_phase = Phase.NONE
	_weight = 0.0
	_lean = 0.0


func _enter(phase: Phase) -> void:
	if _weight <= 0.0:
		for i: int in _dirs.size():
			_dirs[i] = _mirror(REACH_DIR, i)
	_phase = phase
	_time = 0.0


## Poses the arms for this frame. Returns false when the arms are free for other animations.
func update(delta: float) -> bool:
	if _phase == Phase.NONE and _weight <= 0.0:
		return false
	_time += delta
	if (_phase == Phase.REACH and _time > _reach_time) or (_phase == Phase.THROW and _time > THROW_TIME):
		_phase = Phase.NONE
	var up: bool = _phase != Phase.NONE
	_weight = move_toward(_weight, 1.0 if up else 0.0, delta / (RAISE_TIME if up else LOWER_TIME))
	var blend: float = 1.0 - exp(-DIR_RATE * delta)
	_lean = lerpf(_lean, _goal_lean(), blend)
	for i: int in _dirs.size():
		_dirs[i] = _dirs[i].normalized().slerp(_goal_dir(i).normalized(), blend)
		_anim.pose_arm(i, Basis(Vector3.RIGHT, -_lean) * _dirs[i], _weight)
	if _phase == Phase.NONE and _weight <= 0.0:
		_lean = 0.0
	_anim.lean_spine(_lean)
	return true


func _goal_lean() -> float:
	match _phase:
		Phase.REACH, Phase.THROW:
			return deg_to_rad(REACH_LEAN_DEG)
		Phase.HOLD:
			var p: float = GrabLift.progress(_time, _lift_time)
			return deg_to_rad(REACH_LEAN_DEG * (1.0 - p) - LIFT_BACK_LEAN_DEG * sin(PI * p))
	return 0.0


func _goal_dir(arm: int) -> Vector3:
	if _phase == Phase.REACH or _phase == Phase.THROW:
		return _mirror(REACH_DIR, arm)
	if _phase != Phase.HOLD:
		return _dirs[arm]
	var overhead: Vector3 = _mirror(OVERHEAD_DIR, arm).normalized()
	if not is_instance_valid(_held_visual) or not _held_visual.is_inside_tree():
		return overhead
	var skeleton: Skeleton3D = _anim.get_skeleton()
	var grip: Vector3 = skeleton.global_transform.affine_inverse() * (_held_visual.global_transform * GrabLift.CENTER)
	grip += _mirror(Vector3(GRIP_HALF_WIDTH, 0.0, 0.0), arm)
	var to_body: Vector3 = (grip - skeleton.get_bone_global_rest(_anim.upper_arm(arm)).origin).normalized()
	return to_body.slerp(overhead, smoothstep(0.6, 1.0, GrabLift.progress(_time, _lift_time)))


func _mirror(dir: Vector3, arm: int) -> Vector3:
	return Vector3(-dir.x, dir.y, dir.z) if arm == 1 else dir
