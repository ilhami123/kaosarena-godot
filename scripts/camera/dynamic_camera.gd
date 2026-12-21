class_name DynamicCamera
extends Camera3D
## Shared camera: frames every alive player. Client-local, never replicated.

const PLAYERS_GROUP: StringName = &"players"

@export var settings: CameraSettings
@export var bounds: CameraBounds

var _focus: Vector3 = Vector3.ZERO
var _distance: float = 20.0
var _trauma: float = 0.0
var _shake_time: float = 0.0
var _watched: Array[PlayerCombat] = []


func _ready() -> void:
	fov = settings.fov_degrees
	_distance = settings.min_distance
	if bounds != null:
		_focus = bounds.center
	make_current()
	_apply_transform()


func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func shake_amount() -> float:
	return _trauma


func _on_hit_reacted(tier: int, _direction: Vector3) -> void:
	add_shake(settings.shake_per_tier[clampi(tier, 0, settings.shake_per_tier.size() - 1)])


## Connects to every player's hit signal once (players may spawn after the camera).
func _watch_players() -> void:
	for node: Node in get_tree().get_nodes_in_group(PLAYERS_GROUP):
		var player := node as Player
		if player == null or player.combat == null or _watched.has(player.combat):
			continue
		player.combat.hit_reacted.connect(_on_hit_reacted)
		player.knocked_down.connect(func() -> void: add_shake(settings.shake_knockdown))
		player.grab.holding_changed.connect(func(holding: bool) -> void: add_shake(settings.shake_grab if holding else settings.shake_throw))
		_watched.append(player.combat)
	for i: int in range(_watched.size() - 1, -1, -1):
		if not is_instance_valid(_watched[i]):
			_watched.remove_at(i)


func _process(delta: float) -> void:
	_watch_players()
	_trauma = maxf(_trauma - settings.shake_decay * delta, 0.0)
	_shake_time += delta
	var points: PackedVector3Array = _alive_positions()
	if not points.is_empty():
		var box := AABB(points[0], Vector3.ZERO)
		for p: Vector3 in points:
			box = box.expand(p)
		var target_focus: Vector3 = box.get_center()
		if bounds != null:
			target_focus = bounds.clamp_point(target_focus)
		var target_distance: float = _distance_for(points, target_focus)
		_focus = _focus.lerp(target_focus, 1.0 - exp(-settings.follow_speed * delta))
		_distance = lerpf(_distance, target_distance, 1.0 - exp(-settings.zoom_speed * delta))
	_apply_transform()


func _alive_positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for node: Node in get_tree().get_nodes_in_group(PLAYERS_GROUP):
		var player := node as Player
		if player != null and player.is_alive:
			out.append(player.global_position)
			out.append(player.global_position + Vector3(0.0, settings.subject_height, 0.0))
	return out


## Smallest distance at which every point fits the view (plus padding), solved per point
## in camera space so points nearer the camera (which look larger) are handled exactly.
func _distance_for(points: PackedVector3Array, focus: Vector3) -> float:
	var pitch: float = deg_to_rad(settings.pitch_degrees)
	var back := Vector3(0.0, sin(pitch), cos(pitch))
	var up := Vector3(0.0, cos(pitch), -sin(pitch))
	var tan_v: float = tan(deg_to_rad(settings.fov_degrees) * 0.5)
	var tan_h: float = tan_v * get_viewport().get_visible_rect().size.aspect()
	var needed: float = settings.min_distance
	for p: Vector3 in points:
		var r: Vector3 = p - focus
		var depth_offset: float = r.dot(back)
		needed = maxf(needed, depth_offset + (absf(r.x) + settings.padding) / tan_h)
		needed = maxf(needed, depth_offset + (absf(r.dot(up)) + settings.padding) / tan_v)
	return minf(needed, settings.max_distance)


func _apply_transform() -> void:
	var pitch: float = deg_to_rad(settings.pitch_degrees)
	global_position = _focus + Vector3(0.0, sin(pitch), cos(pitch)) * _distance
	look_at(_focus, Vector3.UP)
	if _trauma > 0.0:
		var k: float = _trauma * _trauma
		var t: float = _shake_time
		var offset := Vector3(sin(t * 47.0) + sin(t * 29.0 + 1.7), sin(t * 41.0 + 0.6) + sin(t * 23.0 + 2.9), 0.0) * 0.5
		global_position += global_basis * offset * settings.shake_max_offset * k
		rotate_object_local(Vector3.FORWARD, deg_to_rad(settings.shake_max_roll_degrees) * k * sin(t * 37.0 + 0.3))
