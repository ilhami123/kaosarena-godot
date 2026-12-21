class_name BombVisual
extends Node3D
## Looks and sounds of one bomb (every peer): round body with a band in the owner's color, a fuse that
## burns down, faster and faster blinking, seconds left, the blast circle on the ground.

const BALL_RADIUS: float = 0.44  # = BombData.ball_radius
const FUSE_LENGTH: float = 0.34
const FOLLOW_RATE: float = 22.0
const TAKE_TIME: float = 0.12
const SNAP_DISTANCE: float = 4.0
## The blast circle appears this many seconds before the explosion.
const RING_TIME: float = 2.0
const BOUNCE_MIN_SPEED: float = 2.0
const RED := Color(1.0, 0.16, 0.08)
const SPARK := Color(1.0, 0.75, 0.25)

var _bomb: Bomb
var _ball: Node3D
var _body_mat: StandardMaterial3D
var _cord: MeshInstance3D
var _spark: MeshInstance3D
var _label: Label3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _blink: float = 0.0
var _last_second: int = -1
var _last_vy: float = 0.0
var _take_left: float = 0.0
var _ground: Vector3 = Vector3.INF
var _ground_normal: Vector3 = Vector3.UP


func _ready() -> void:
	_bomb = get_parent() as Bomb
	top_level = true
	process_priority = 6  # after the holder's visuals moved this frame
	global_position = _bomb.global_position
	_build()
	_bomb.holder_changed.connect(func() -> void: _take_left = TAKE_TIME)
	_bomb.exploded.connect(_on_exploded)
	_play(&"bomb_light")


func _physics_process(_delta: float) -> void:
	if _bomb.is_spent or _bomb.fuse_left > RING_TIME:
		return
	var from: Vector3 = global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_ground = hit["position"] if not hit.is_empty() else Vector3.INF
	_ground_normal = hit["normal"] if not hit.is_empty() else Vector3.UP


func _process(delta: float) -> void:
	if _bomb.is_spent:
		visible = false
		return
	_follow(delta)
	_update_fuse(delta)
	_update_ring()
	var vy: float = _bomb.net_velocity.y
	if _bomb.is_loose() and _last_vy < -BOUNCE_MIN_SPEED and vy > _last_vy + BOUNCE_MIN_SPEED:
		_play(&"bomb_bounce")
	_last_vy = vy


## In the hands: locked to the holder's drawn body (no network lag). Loose: eased to the body.
func _follow(delta: float) -> void:
	var holder: Player = _bomb.holder()
	var target: Vector3 = _bomb.global_position
	if holder != null:
		target = (holder.get_node(^"VisualRoot") as Node3D).global_transform * holder.bombs.hold_local()
		_take_left = maxf(_take_left - delta, 0.0)
		global_position = global_position.lerp(target, 1.0 if _take_left <= 0.0 else clampf(delta / _take_left, 0.0, 1.0))
		_ball.basis = _ball.basis.orthonormalized().slerp(Basis.IDENTITY, 1.0 - exp(-12.0 * delta))
		return
	if multiplayer.is_server() or global_position.distance_to(target) > SNAP_DISTANCE:
		global_position = target
	else:
		global_position += _bomb.net_velocity * delta
		global_position = global_position.lerp(target, 1.0 - exp(-FOLLOW_RATE * delta))
	var flat := Vector3(_bomb.net_velocity.x, 0.0, _bomb.net_velocity.z)
	if flat.length() > 0.1:
		_ball.global_rotate(Vector3.UP.cross(flat).normalized(), flat.length() / BALL_RADIUS * delta)


func _update_fuse(delta: float) -> void:
	var left: float = _bomb.fuse_left
	var burn: float = clampf(left / Bomb.tuning.fuse_time, 0.0, 1.0)
	_cord.scale.y = maxf(burn, 0.05)
	_cord.position.y = BALL_RADIUS + 0.08 + FUSE_LENGTH * 0.5 * burn
	_spark.position.y = BALL_RADIUS + 0.08 + FUSE_LENGTH * burn
	_spark.scale = Vector3.ONE * randf_range(0.7, 1.3)
	# Blinks from 2 to 12 times a second as the fuse runs out, and swells a little at the end.
	_blink += delta * lerpf(12.0, 2.0, burn)
	var on: bool = fmod(_blink, 1.0) < 0.5
	_body_mat.emission_energy_multiplier = (1.6 if left < RING_TIME else 0.5) if on else 0.0
	_ball.scale = Vector3.ONE * (1.0 + (0.18 if on else 0.08) * clampf(1.0 - left, 0.0, 1.0))
	var second: int = ceili(left)
	if second != _last_second:
		_last_second = second
		_label.text = str(second)
		_label.modulate = RED.lightened(0.25) if second <= 1 else Color.WHITE
		if second <= 3:
			_play(&"bomb_tick")


func _update_ring() -> void:
	_ring.visible = _bomb.fuse_left <= RING_TIME and _ground != Vector3.INF
	if not _ring.visible:
		return
	var x: Vector3 = _ground_normal.cross(Vector3.BACK).normalized()
	_ring.global_transform = Transform3D(Basis(x, _ground_normal, x.cross(_ground_normal)), _ground + _ground_normal * 0.06)
	_ring_mat.albedo_color.a = 0.25 + 0.45 * (1.0 - _bomb.fuse_left / RING_TIME)


func _on_exploded() -> void:
	visible = false
	BombExplosionVfx.spawn(_bomb.get_parent(), _bomb.global_position, Bomb.tuning.radius)
	_play(&"bomb_explode", _bomb.global_position)
	var camera := get_viewport().get_camera_3d() as DynamicCamera
	if camera != null:
		camera.add_shake(camera.settings.shake_bomb)


func _play(id: StringName, at: Vector3 = Vector3.INF) -> void:
	var manager: Node = get_node_or_null(^"/root/AudioManager")  # by path: see PlayerAudio._play
	if manager != null:
		manager.call(&"play_3d", id, global_position if at == Vector3.INF else at)


func _build() -> void:
	_ball = Node3D.new()
	add_child(_ball)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.12, 0.12, 0.16)
	_body_mat.roughness = 0.35
	_body_mat.emission_enabled = true
	_body_mat.emission = RED
	var sphere := SphereMesh.new()
	sphere.radius = BALL_RADIUS
	sphere.height = BALL_RADIUS * 2.0
	_mesh(sphere, _body_mat, _ball)
	var band := TorusMesh.new()
	band.inner_radius = BALL_RADIUS * 0.9
	band.outer_radius = BALL_RADIUS * 1.1
	_mesh(band, _flat(_owner_color()), _ball)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.11
	cap.bottom_radius = 0.14
	cap.height = 0.14
	_mesh(cap, _flat(Color(0.55, 0.55, 0.6)), _ball).position.y = BALL_RADIUS + 0.01
	var cord := CylinderMesh.new()
	cord.top_radius = 0.025
	cord.bottom_radius = 0.025
	cord.height = FUSE_LENGTH
	_cord = _mesh(cord, _flat(Color(0.85, 0.75, 0.55)), _ball)
	var dot := SphereMesh.new()
	dot.radius = 0.1
	dot.height = 0.2
	_spark = _mesh(dot, _flat(SPARK), _ball)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 110
	_label.outline_size = 28
	_label.position = Vector3(0.0, 1.15, 0.0)
	add_child(_label)
	var circle := TorusMesh.new()
	circle.inner_radius = Bomb.tuning.radius - 0.12
	circle.outer_radius = Bomb.tuning.radius
	circle.rings = 48
	_ring_mat = _flat(Color(1.0, 0.95, 0.55))  # light: red is lost on the red mushroom
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true  # the cap is a dome: a flat circle would sink into it
	_ring = _mesh(circle, _ring_mat, self)
	_ring.visible = false


func _mesh(mesh: PrimitiveMesh, material: Material, parent: Node3D) -> MeshInstance3D:
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	parent.add_child(node)
	return node


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


func _owner_color() -> Color:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var p := node as Player
		if p != null and p.owner_peer_id == _bomb.owner_id:
			return p._visuals.team_colors[posmod(_bomb.color_index, p._visuals.team_colors.size())]
	return Color.WHITE
