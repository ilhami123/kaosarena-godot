class_name PlayerVisuals
extends Node3D
## Smooths the player's visible transform toward the replicated physics body (client-side
## interpolation). top_level, so it does not inherit the body's snapping transform.

## Ease rate on clients (1/s). Higher = tighter, lower = smoother.
@export var follow_rate: float = 18.0
## Rate used on the server, where the body is already simulated every physics tick.
@export var authority_follow_rate: float = 60.0
## Distance that counts as a teleport (spawn/respawn): snap instead of sliding.
@export var snap_distance: float = 3.0
## Team colors by Player.color_index (red, blue, green, yellow, purple, orange, cyan, pink).
const TEAM_COLORS: Array[Color] = [
	Color(0.9, 0.15, 0.15), Color(0.15, 0.4, 0.95), Color(0.2, 0.75, 0.25), Color(0.98, 0.85, 0.15),
	Color(0.6, 0.25, 0.85), Color(1.0, 0.5, 0.1), Color(0.1, 0.85, 0.9), Color(1.0, 0.45, 0.75),
]
@export var team_colors: Array[Color] = TEAM_COLORS.duplicate()
## Name of the model material that takes the team color.
@export var team_material_name: StringName = &"Team"

var _body: Node3D
## While held: drawn locked to the carrier's visuals (no lag between them) at the hold point that
## this callable returns every frame (it moves when the carrier's size changes).
var _attached_to: Node3D = null
var _hold_offset: Callable
## The lift (GrabLift): starts where this player was drawn when it got grabbed.
var _lift_start: Transform3D = Transform3D.IDENTITY
var _lift_time: float = 0.0
var _lift_duration: float = 0.0


func setup(body: Node3D) -> void:
	_body = body
	top_level = true
	global_transform = body.global_transform


## Gives this player its own copy of the model's team material, tinted by color index.
func apply_team_color(index: int) -> void:
	if team_colors.is_empty():
		return
	tint_team(self, team_colors[posmod(index, team_colors.size())], team_material_name)


## Gives every mesh under root its own copy of the team material, tinted (also used by menus).
static func tint_team(root: Node, color: Color, material_name: StringName = &"Team") -> void:
	var tinted: StandardMaterial3D = null
	for mesh_instance: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_instance as MeshInstance3D
		for surface: int in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(surface) as StandardMaterial3D
			if base == null or base.resource_name != material_name:
				continue
			if tinted == null:
				tinted = base.duplicate() as StandardMaterial3D
				tinted.albedo_color = color
			mi.set_surface_override_material(surface, tinted)


func attach(carrier_visuals: Node3D, hold_offset: Callable, lift_duration: float) -> void:
	_attached_to = carrier_visuals
	_hold_offset = hold_offset
	_lift_start = carrier_visuals.global_transform.affine_inverse() * global_transform
	_lift_time = 0.0
	_lift_duration = lift_duration
	process_priority = 5  # after the carrier's visuals moved this frame


func detach() -> void:
	_attached_to = null
	process_priority = 0


func _process(delta: float) -> void:
	if _body == null:
		return
	# A carrier that just left the game is out of the tree for a moment before it is freed.
	if is_instance_valid(_attached_to) and _attached_to.is_inside_tree():
		_lift_time += delta
		var lift: float = GrabLift.progress(_lift_time, _lift_duration)
		var offset: Vector3 = _hold_offset.call()
		global_transform = _attached_to.global_transform * GrabLift.pose(_lift_start, GrabLift.hold_local(offset), lift)
		return
	var target: Transform3D = _body.global_transform
	if global_position.distance_to(target.origin) > snap_distance:
		global_transform = target
		return
	var rate: float = authority_follow_rate if multiplayer.is_server() else follow_rate
	var t: float = 1.0 - exp(-rate * delta)
	global_position = global_position.lerp(target.origin, t)
	global_basis = global_basis.orthonormalized().slerp(target.basis.orthonormalized(), t)


## Swaps the Model child for the chosen skin and points every skeleton user (nodes with a
## skeleton_path export) at its rig. Call before any visual setup(). Returns the model.
func apply_skin(skin_index: int, skeleton_users: Array[Node]) -> Node3D:
	var model: Node3D = get_node(^"Model") as Node3D
	var skin: CharacterSkin = CharacterCatalog.load_default().get_skin(skin_index)
	if skin != null and skin.model != null and skin_index != 0:
		var new_model: Node3D = skin.model.instantiate()
		new_model.transform = model.transform
		var slot: int = model.get_index()
		remove_child(model)
		model.free()
		new_model.name = "Model"
		add_child(new_model)
		move_child(new_model, slot)
		model = new_model
	var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		push_error("PlayerVisuals: skin %d has no Skeleton3D" % skin_index)
		return model
	var skeleton: Node = skeletons[0]
	if skin != null:
		skin.apply_rest_pose(skeleton as Skeleton3D)
	for user: Node in skeleton_users:
		user.set(&"skeleton_path", user.get_path_to(skeleton))
	return model
