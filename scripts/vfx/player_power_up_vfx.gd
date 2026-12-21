class_name PlayerPowerUpVfx
extends Node
## Power-up visuals of one player (presentation only, every peer): shield bubble, glowing super
## punch fists, growth ring, pickup and shield-break bursts. It reads PlayerPowerUps state and
## signals and never changes them. Lives under VisualRoot, so it follows the body, the carry and
## the ragdoll with the rest of the model.

const BUBBLE: Shader = preload("res://scenes/vfx/shield_bubble.gdshader")
const BURST: PackedScene = preload("res://scenes/vfx/power_pickup_vfx.tscn")
const SHIELD_BLUE: Color = Color(0.3, 0.7, 1.0, 1.0)
const FIST_COLOR: Color = Color(1.0, 0.3, 0.1, 1.0)
const WHITE: Color = Color.WHITE
const SHIELD_ID: StringName = &"shield"
const FIST_ID: StringName = &"super_punch"
const GROWTH_ID: StringName = &"growth"
const HAND_BONES: Array[String] = ["Hand.L", "Hand.R"]
## The glove center sits this far along the hand bone.
const GLOVE_OFFSET := Vector3(0.0, 0.13, 0.0)
const FIST_ALPHA: float = 0.75
const SHIELD_FLASH_TIME: float = 0.15
const SHIELD_MIN_ALPHA: float = 0.12
const BLINK_TIME: float = 3.0
const CHEST_BONE: String = "Spine"
const CHEST_FOLLOW_RATE: float = 15.0
const RING_TIME: float = 0.5

@export var skeleton_path: NodePath
@export var shield_radius: float = 1.15
@export var shield_center_y: float = 0.9
@export var shield_max_alpha: float = 0.42
@export var fist_radius: float = 0.36

var _player: Player
## "SEN" marker: floats above the health bar, higher on a grown player.
var _marker: Node3D
var _marker_y: float = 0.0
## Child of VisualRoot, scaled with the body; holds the shield sphere.
var _holder: Node3D
var _shield: MeshInstance3D
## Follows the chest bone, ragdoll included: the bubble goes with the body when it lies down.
var _chest: BoneAttachment3D
var _shield_mat: ShaderMaterial
var _fists: Array[MeshInstance3D] = []
var _time: float = 0.0
## 0..1: how much the shield bubble is shown (fades in and out, so expiry and break both fade).
var _fade: float = 0.0
var _flash: float = 0.0
var _shield_value: int = 0
var _max_shield: int = 1
var _growing: bool = false


## Called once by the owner in _ready (every peer).
func setup(player: Player) -> void:
	_player = player
	var visual := get_parent() as Node3D
	_holder = Node3D.new()
	visual.add_child(_holder)
	_marker = visual.get_node(^"LocalMarker") as Node3D
	_marker_y = _marker.position.y
	_build_shield()
	_build_fists(get_node(skeleton_path) as Skeleton3D)
	var pu: PlayerPowerUps = player.power_ups
	pu.power_up_changed.connect(_on_power_up_changed)
	pu.shield_changed.connect(_on_shield_changed)
	pu.shield_broken.connect(_on_shield_broken)
	pu.picked_up.connect(_on_picked_up)


func _process(delta: float) -> void:
	if _player == null:
		return
	_time += delta
	var pu: PlayerPowerUps = _player.power_ups
	_holder.visible = _player.is_alive
	_holder.scale = Vector3.ONE * pu.body_scale()
	_marker.position.y = _marker_y * pu.body_scale()
	# The last seconds of a power-up blink; a dead player shows nothing.
	var blink_on: bool = _player.is_alive and (pu.active_index < 0 or pu.time_left > BLINK_TIME or fmod(_time, 0.2) < 0.1)
	_update_shield(delta, blink_on and pu.shield > 0)
	var fists_on: bool = blink_on and pu.data() != null and pu.data().id == FIST_ID
	for glow: MeshInstance3D in _fists:
		glow.visible = fists_on
		glow.scale = Vector3.ONE * (1.0 + 0.15 * sin(_time * 8.0))


func _update_shield(delta: float, want: bool) -> void:
	_fade = move_toward(_fade, 1.0 if want else 0.0, delta * 4.0)
	_flash = maxf(_flash - delta, 0.0)
	var t: float = _flash / SHIELD_FLASH_TIME
	var ratio: float = clampf(float(_player.power_ups.shield) / float(_max_shield), 0.0, 1.0)
	var c: Color = SHIELD_BLUE.lerp(WHITE, t)  # a hit flashes white
	c.a = lerpf(SHIELD_MIN_ALPHA, shield_max_alpha, ratio) * _fade  # emptier = more see-through
	_shield_mat.set_shader_parameter(&"tint", c)
	_shield.scale = Vector3.ONE * (1.0 + 0.08 * t)
	_shield.visible = _fade > 0.01
	if _player.is_knocked_down:
		_shield.global_position = _shield.global_position.lerp(_chest.global_position, 1.0 - exp(-CHEST_FOLLOW_RATE * delta))
	else:
		_shield.position = _shield.position.lerp(Vector3.UP * shield_center_y, 1.0 - exp(-CHEST_FOLLOW_RATE * delta))


func _build_shield() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = shield_radius
	sphere.height = shield_radius * 2.0
	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = BUBBLE
	sphere.material = _shield_mat
	_shield = MeshInstance3D.new()
	_shield.mesh = sphere
	_shield.position = Vector3(0.0, shield_center_y, 0.0)
	_shield.visible = false
	_holder.add_child(_shield)


## Each hand gets a glow sphere on its bone, so it moves with the punch.
func _build_fists(skeleton: Skeleton3D) -> void:
	_chest = BoneAttachment3D.new()
	_chest.bone_name = CHEST_BONE
	skeleton.add_child(_chest)
	var sphere := SphereMesh.new()
	sphere.radius = fist_radius
	sphere.height = fist_radius * 2.0
	sphere.material = _glow(Color(FIST_COLOR, FIST_ALPHA), 0.0)
	for bone: String in HAND_BONES:
		var attach := BoneAttachment3D.new()
		attach.bone_name = bone
		skeleton.add_child(attach)
		var glow := MeshInstance3D.new()
		glow.mesh = sphere
		glow.position = GLOVE_OFFSET
		glow.visible = false
		attach.add_child(glow)
		_fists.append(glow)


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mat.emission_enabled = energy > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


func _on_power_up_changed(data: PowerUpData) -> void:
	# Growth starts and ends with a green ring (a restart shows one too).
	var growth_now: bool = data != null and data.id == GROWTH_ID
	if growth_now or _growing:
		_spawn_ring(_player.global_position + Vector3.UP * 0.05, data.color if growth_now else Color(0.35, 0.85, 0.3))
	_growing = growth_now


func _on_shield_changed(shield: int, max_shield: int) -> void:
	if max_shield > 0:
		_max_shield = max_shield
	if shield > 0 and shield < _shield_value:
		_flash = SHIELD_FLASH_TIME  # a hit was absorbed
	_shield_value = shield


func _on_shield_broken() -> void:
	_spawn_burst(SHIELD_BLUE, _shield.global_position, 2.0)


func _on_picked_up(data: PowerUpData) -> void:
	_spawn_burst(data.color, _player.global_position + Vector3.UP * 0.9, 1.5)


## A short colored particle burst, tinted per call (the scene's own mesh is copied first).
func _spawn_burst(color: Color, pos: Vector3, size: float) -> void:
	var host: Node = _player.get_parent()
	if host == null:
		return
	var vfx := BURST.instantiate() as GPUParticles3D
	var mesh := (vfx.draw_pass_1 as QuadMesh).duplicate() as QuadMesh
	var mat := (mesh.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	mat.albedo_color = color
	mesh.material = mat
	vfx.draw_pass_1 = mesh
	host.add_child(vfx)
	vfx.global_position = pos
	vfx.scale = Vector3.ONE * size


## Flat ring on the ground that grows and fades out.
func _spawn_ring(pos: Vector3, color: Color) -> void:
	var host: Node = _player.get_parent()
	if host == null:
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.45
	torus.outer_radius = 0.55
	var mat: StandardMaterial3D = _glow(color, 2.0)
	torus.material = mat
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	host.add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3.ONE * 0.4
	var tween: Tween = ring.create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE * 2.0, RING_TIME)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, RING_TIME)
	tween.tween_callback(ring.queue_free)
