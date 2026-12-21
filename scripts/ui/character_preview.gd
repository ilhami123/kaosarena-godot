class_name CharacterPreview
extends SubViewportContainer
## Menu/lobby 3D showcase: the chosen skin on a mushroom podium under the arena sky.
## Presentation only. Drag with the mouse to turn the character.

## Where the character sits horizontally in the frame (-1 left … 1 right).
@export_range(-1.0, 1.0) var frame_x: float = 0.0
@export var camera_distance: float = 7.0
@export var camera_height: float = 1.9
@export var idle_sway_deg: float = 22.0

var _viewport: SubViewport
var _holder: Node3D
var _model: Node3D
var _skeleton: Skeleton3D
var _rest: Dictionary[int, Quaternion] = {}
var _time: float = 0.0
var _drag_yaw: float = 0.0
var _dragging: bool = false
var _skin: int = -1
var _color: int = 0
var _catalog: CharacterCatalog = CharacterCatalog.load_default()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return  # nothing to see; the dummy renderer also errors on tinted override materials
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	_build_world()


func show_skin(skin_index: int, color_index: int = 0) -> void:
	if _holder == null or (skin_index == _skin and color_index == _color):
		return
	var changed_skin: bool = skin_index != _skin
	_skin = skin_index
	_color = color_index
	if changed_skin:
		if _model != null:
			_model.queue_free()
		var skin: CharacterSkin = _catalog.get_skin(skin_index)
		_model = skin.model.instantiate()
		_holder.add_child(_model)
		_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		skin.apply_rest_pose(_skeleton)
		_rest.clear()
		for bone: String in ["Spine", "Head", "UpperArm.L", "UpperArm.R"]:
			var i: int = _skeleton.find_bone(bone)
			_rest[i] = _skeleton.get_bone_pose_rotation(i)
		_pop()
	PlayerVisuals.tint_team(_model, PlayerVisuals.TEAM_COLORS[posmod(color_index, PlayerVisuals.TEAM_COLORS.size())])


func _process(delta: float) -> void:
	_time += delta
	if _holder == null:
		return
	var sway: float = deg_to_rad(idle_sway_deg) * sin(_time * 0.6)
	_holder.rotation.y = lerp_angle(_holder.rotation.y, sway + _drag_yaw - 0.3, 1.0 - exp(-6.0 * delta))
	if _skeleton == null:
		return
	var breathe: float = sin(_time * 2.2)
	_bone_tilt("Spine", Vector3.RIGHT, 0.04 * breathe)
	_bone_tilt("Head", Vector3.FORWARD, 0.06 * sin(_time * 1.1))
	_bone_tilt("UpperArm.L", Vector3.FORWARD, 0.10 * breathe)
	_bone_tilt("UpperArm.R", Vector3.FORWARD, -0.10 * breathe)
	_model.position.y = 0.025 * (breathe + 1.0)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		_drag_yaw += motion.relative.x * 0.012


func _bone_tilt(bone: String, axis: Vector3, angle: float) -> void:
	var i: int = _skeleton.find_bone(bone)
	if _rest.has(i):
		_skeleton.set_bone_pose_rotation(i, _rest[i] * Quaternion(axis, angle))


func _pop() -> void:
	_holder.scale = Vector3(0.7, 1.25, 0.7)
	var tween: Tween = create_tween()
	tween.tween_property(_holder, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.56, 0.85)
	sky_mat.sky_horizon_color = Color(0.75, 0.89, 1.0)
	sky_mat.ground_horizon_color = Color(0.75, 0.89, 1.0)
	sky_mat.ground_bottom_color = Color(0.36, 0.55, 0.78)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	_viewport.add_child(sun)

	_viewport.add_child(_mushroom(Vector3.ZERO, 1.35, Color(0.92, 0.2, 0.18)))
	_viewport.add_child(_mushroom(Vector3(3.4, -1.0, -3.2), 1.5, Color(0.98, 0.62, 0.15)))
	_viewport.add_child(_mushroom(Vector3(-1.2, -2.2, -7.5), 2.4, Color(0.55, 0.3, 0.85)))
	_viewport.add_child(_mushroom(Vector3(7.5, -2.6, -9.0), 2.2, Color(0.2, 0.7, 0.4)))

	_holder = Node3D.new()
	_holder.position = Vector3(0.0, 0.32, 0.0)
	_viewport.add_child(_holder)

	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(0.0, camera_height, camera_distance)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.85, 0.0))
	cam.h_offset = -frame_x * camera_distance * 0.36
	_viewport.add_child(cam)


## A cartoon mushroom: cream stem, flattened cap with white spots; top of the cap at pos.y + 0.32.
func _mushroom(pos: Vector3, radius: float, cap_color: Color) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	var stem := MeshInstance3D.new()
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = radius * 0.45
	stem_mesh.bottom_radius = radius * 0.55
	stem_mesh.height = 6.0
	stem.mesh = stem_mesh
	stem.position.y = -3.0
	stem_mesh.material = _mat(Color(0.93, 0.84, 0.68))
	root.add_child(stem)
	var cap := MeshInstance3D.new()
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = radius
	cap_mesh.height = radius * 2.0
	cap.mesh = cap_mesh
	cap.scale = Vector3(1.0, 0.32 / radius, 1.0)
	cap_mesh.material = _mat(cap_color)
	root.add_child(cap)
	for i: int in 7:
		var spot := MeshInstance3D.new()
		var spot_mesh := SphereMesh.new()
		spot_mesh.radius = radius * 0.13
		spot_mesh.height = radius * 0.05
		spot.mesh = spot_mesh
		var a: float = TAU * float(i) / 7.0 + 0.4
		var r: float = radius * (0.72 if i % 2 == 0 else 0.5)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		p.y = 0.32 * sqrt(maxf(0.0, 1.0 - (p.length() / radius) ** 2)) - 0.005
		spot.position = p
		spot_mesh.material = _mat(Color(1.0, 0.98, 0.94))
		root.add_child(spot)
	return root


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
	return m
