class_name GrabLift
extends RefCounted
## The path of a grabbed player: from where it stood, up in front of the carrier's chest, and
## over onto the hands above the head. Pure math, shared by the server body and every peer's
## visuals. Everything is in the carrier's space (forward = -Z).

## Body center of a player above its origin (feet).
const CENTER := Vector3(0.0, 0.9, 0.0)
## The arc bulges forward and up through this point, so the body passes in front of the
## carrier's chest and face instead of through them.
const ARC_POINT := Vector3(0.0, 1.95, -0.85)
## The body has turned from upright to lying by this fraction of the lift.
const TURN_PART: float = 0.85


## Pose at `progress` (0 = grabbed right now at `start`, 1 = overhead at `end`).
static func pose(start: Transform3D, end: Transform3D, progress: float) -> Transform3D:
	if progress >= 1.0:
		return end
	var t: float = smoothstep(0.0, 1.0, progress)
	var from: Vector3 = start * CENTER
	var to: Vector3 = end * CENTER
	var center: Vector3 = from.lerp(ARC_POINT, t).lerp(ARC_POINT.lerp(to, t), t)
	var turn: float = smoothstep(0.0, TURN_PART, progress)
	var basis := Basis(start.basis.get_rotation_quaternion().slerp(end.basis.get_rotation_quaternion(), turn))
	return Transform3D(basis, center - basis * CENTER)


static func progress(time: float, lift_time: float) -> float:
	return clampf(time / maxf(lift_time, 0.01), 0.0, 1.0)


## The held player's pose in the carrier's body space: lying on its back (face up) across the
## shoulders, high above the head, head toward the carrier's right side.
static func hold_local(hold_offset: Vector3) -> Transform3D:
	var head := Vector3.RIGHT
	var back := Vector3.DOWN  # its back (+Z) points down: the face (-Z) looks up
	var lying := Basis(head.cross(back), head, back)
	# Origin is at the held player's feet; its body center is 0.9 m along its (sideways) up.
	return Transform3D(lying, hold_offset - lying.y * 0.9)
