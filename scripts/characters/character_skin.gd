class_name CharacterSkin
extends Resource
## One selectable character look. Every skin uses the same 13-bone Kaos rig, so the
## choice is cosmetic: hitboxes, ragdoll and grab stay identical.

@export var id: StringName = &""
@export var display_name: String = ""
## glb scene: root → <Armature>/Skeleton3D (+ skinned mesh with a "Team" material).
@export var model: PackedScene
## Visual only: how far the arms hang closer to the body at rest (degrees, toward straight
## down). Punch/grab aim the arms at fixed directions, so reach does not change (K-056).
@export_range(0.0, 45.0) var arm_drop_deg: float = 0.0


## Lowers both upper arms' rest pose by arm_drop_deg. Call before any skeleton user reads the rest.
func apply_rest_pose(skeleton: Skeleton3D) -> void:
	if is_zero_approx(arm_drop_deg):
		return
	for side: String in ["L", "R"]:
		var upper: int = skeleton.find_bone("UpperArm." + side)
		var lower: int = skeleton.find_bone("LowerArm." + side)
		if upper < 0 or lower < 0:
			continue
		var g: Transform3D = skeleton.get_bone_global_rest(upper)
		var dir: Vector3 = (skeleton.get_bone_global_rest(lower).origin - g.origin).normalized()
		var axis: Vector3 = dir.cross(Vector3.DOWN)
		if axis.length() < 0.001:
			continue
		var turned: Basis = Basis(axis.normalized(), deg_to_rad(arm_drop_deg)) * g.basis
		var parent_basis: Basis = skeleton.get_bone_global_rest(skeleton.get_bone_parent(upper)).basis
		var rest: Transform3D = skeleton.get_bone_rest(upper)
		skeleton.set_bone_rest(upper, Transform3D(parent_basis.inverse() * turned, rest.origin))
		skeleton.reset_bone_pose(upper)
