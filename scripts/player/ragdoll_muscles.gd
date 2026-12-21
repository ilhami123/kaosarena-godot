class_name RagdollMuscles
extends RefCounted
## Active-ragdoll helpers (presentation only): joint "muscles" and torso balance, applied as
## PD corrections on PhysicalBone3D angular velocities. Used by PlayerRagdoll.


## Pulls each limb toward its rest pose relative to its parent body.
## gain: 1/s (0 = limp). parent_of: bone -> parent bone. rest_rel: bone -> rest basis in parent.
static func apply_muscles(bodies: Dictionary[String, PhysicalBone3D], parent_of: Dictionary[String, String],
		rest_rel: Dictionary[String, Basis], gain: float, damping_ratio: float, delta: float) -> void:
	if gain <= 0.0:
		return
	var kp: float = gain * gain
	var kd: float = 2.0 * gain * damping_ratio
	for bone_name: String in parent_of.keys():
		var body: PhysicalBone3D = bodies[bone_name]
		var parent: PhysicalBone3D = bodies[parent_of[bone_name]]
		var target: Basis = parent.global_basis.orthonormalized() * rest_rel[bone_name]
		var err: Quaternion = (target * body.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
		if err.w < 0.0:
			err = -err
		var angle: float = err.get_angle()
		var axis: Vector3 = err.get_axis() if angle > 0.0001 else Vector3.ZERO
		var rel_w: Vector3 = body.angular_velocity - parent.angular_velocity
		body.angular_velocity += (axis * angle * kp - rel_w * kd) * delta


## Turns the up axis of the given bones toward world up. gain: 1/s, weight: 0..1 ramp.
static func apply_balance(bodies: Dictionary[String, PhysicalBone3D], bone_names: Array[String],
		gain: float, weight: float, delta: float) -> void:
	if weight <= 0.0 or gain <= 0.0:
		return
	var kp: float = gain * gain * weight
	var kd: float = 2.0 * gain * weight
	for bone_name: String in bone_names:
		if not bodies.has(bone_name):
			continue
		var body: PhysicalBone3D = bodies[bone_name]
		var up: Vector3 = body.global_basis.y.normalized()
		var axis: Vector3 = up.cross(Vector3.UP)
		var s: float = axis.length()
		if s < 0.0001:
			continue
		var angle: float = atan2(s, up.dot(Vector3.UP))
		var spin := Vector3(body.angular_velocity.x, 0.0, body.angular_velocity.z)
		body.angular_velocity += (axis / s * angle * kp - spin * kd) * delta


## Pins one bone body to the bone's animated global pose (position + rotation), gain k (1/s).
## Used while a player is held overhead: the torso follows the attached visuals exactly.
static func pin_to_pose(body: PhysicalBone3D, skeleton: Skeleton3D, bone_name: String, offset: float, k: float, delta: float) -> void:
	var bone_global: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone_name))
	var target: Vector3 = bone_global * Vector3(0.0, offset, 0.0)
	body.linear_velocity += ((target - body.global_position) * k * k - body.linear_velocity * 2.0 * k * 0.2) * delta
	var err: Quaternion = (bone_global.basis.orthonormalized() * body.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	if err.w < 0.0:
		err = -err
	var angle: float = err.get_angle()
	var axis: Vector3 = err.get_axis() if angle > 0.0001 else Vector3.ZERO
	body.angular_velocity += (axis * angle * k * k - body.angular_velocity * 2.0 * k) * delta
