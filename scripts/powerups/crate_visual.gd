class_name CrateVisual
extends Node3D
## Visual of one power-up crate (presentation only, every peer). The power-up's color glows on
## the frame and a big plain shape floats above it, so it reads from the match camera. A surprise
## crate is purple with a "?". The crate body is built from primitive meshes only.

const SIZE: float = 0.9
const BAR: float = 0.12
const BODY_Y: float = 0.6
## Symbol height above the ground, in body space (the body floats around BODY_Y).
const SYMBOL_Y: float = 0.95
const SYMBOL_SIZE: float = 1.6
const MYSTERY_COLOR: Color = Color(0.6, 0.25, 0.85, 1.0)

@export var spawn_time: float = 0.3
@export var spin_speed: float = 1.0
@export var bob_height: float = 0.08
@export var bob_speed: float = 2.0
## The crate blinks during its last seconds, so it does not vanish without a warning.
@export var blink_time: float = 3.0
## Set by the crate; counted locally from the spawn on every peer.
var lifetime: float = INF

var _body: Node3D
## Floats with the body but never turns: a flat symbol seen edge-on would vanish.
var _symbol: Node3D
var _time: float = 0.0


## Builds the crate for power-up `index` (-1 = surprise). Called once by the crate, after it has
## been added to the tree.
func show_index(index: int) -> void:
	var data: PowerUpData = PlayerPowerUps.CATALOG.get_entry(index)
	var color: Color = data.color if data != null else MYSTERY_COLOR
	_body = Node3D.new()
	_body.position = Vector3(0.0, BODY_Y, 0.0)
	_body.scale = Vector3.ZERO
	add_child(_body)
	_symbol = Node3D.new()
	_symbol.position = _body.position
	_symbol.scale = Vector3.ZERO
	add_child(_symbol)
	_build_box(color)
	if data == null:
		_build_question(color)
	else:
		match data.id:
			&"growth":
				_build_arrow(color)
			&"super_punch":
				_build_fist(color)
			&"shield":
				_build_shield(color)
			_:
				_build_question(color)
	_build_halo(color)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(_body, "scale", Vector3.ONE, spawn_time).set_trans(Tween.TRANS_BACK)
	tween.tween_property(_symbol, "scale", Vector3.ONE, spawn_time).set_trans(Tween.TRANS_BACK)


func _process(delta: float) -> void:
	if _body == null:
		return
	_time += delta
	_body.rotation.y += spin_speed * delta
	_body.position.y = BODY_Y + sin(_time * bob_speed) * bob_height
	_symbol.position.y = _body.position.y
	visible = _time < lifetime - blink_time or fmod(_time, 0.3) < 0.18


func _material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Dark core with glowing edge bars: the frame is what the eye reads from far away.
func _build_box(color: Color) -> void:
	var core := MeshInstance3D.new()
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3.ONE * (SIZE - BAR)
	core_mesh.material = _material(color.darkened(0.4), 0.5)
	core.mesh = core_mesh
	_body.add_child(core)
	var edge_mat: StandardMaterial3D = _material(color, 2.0)
	for axis: int in 3:
		for a: float in [-1.0, 1.0]:
			for b: float in [-1.0, 1.0]:
				var size := Vector3(BAR, BAR, BAR)
				size[axis] = SIZE
				var pos := Vector3.ZERO
				pos[(axis + 1) % 3] = a * (SIZE - BAR) * 0.5
				pos[(axis + 2) % 3] = b * (SIZE - BAR) * 0.5
				var bar := MeshInstance3D.new()
				var bar_mesh := BoxMesh.new()
				bar_mesh.size = size
				bar_mesh.material = edge_mat
				bar.mesh = bar_mesh
				bar.position = pos
				_body.add_child(bar)


## Growth: an up arrow (wedge head on a stem).
func _build_arrow(color: Color) -> void:
	var mat: StandardMaterial3D = _material(color, 1.6)
	var head := MeshInstance3D.new()
	var head_mesh := PrismMesh.new()
	head_mesh.size = Vector3(0.6, 0.4, 0.14) * SYMBOL_SIZE
	head_mesh.material = mat
	head.mesh = head_mesh
	head.position = Vector3(0.0, SYMBOL_Y + 0.22 * SYMBOL_SIZE, 0.0)
	_symbol.add_child(head)
	var stem := MeshInstance3D.new()
	var stem_mesh := BoxMesh.new()
	stem_mesh.size = Vector3(0.2, 0.32, 0.14) * SYMBOL_SIZE
	stem_mesh.material = mat
	stem.mesh = stem_mesh
	stem.position = Vector3(0.0, SYMBOL_Y - 0.1 * SYMBOL_SIZE, 0.0)
	_symbol.add_child(stem)


## Super punch: a big fist sphere with two knuckle spheres.
func _build_fist(color: Color) -> void:
	var mat: StandardMaterial3D = _material(color, 1.6)
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(-0.3, 0.0, 0.0), Vector3(0.3, 0.0, 0.0)]
	var radii: Array[float] = [0.24, 0.12, 0.12]
	for i: int in offsets.size():
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = radii[i] * SYMBOL_SIZE
		sphere.height = radii[i] * 2.0 * SYMBOL_SIZE
		sphere.material = mat
		ball.mesh = sphere
		ball.position = Vector3(offsets[i].x * SYMBOL_SIZE, SYMBOL_Y + offsets[i].y, 0.0)
		_symbol.add_child(ball)


## Shield: a heater shield (square top, pointed bottom).
func _build_shield(color: Color) -> void:
	var mat: StandardMaterial3D = _material(color, 1.6)
	var top := MeshInstance3D.new()
	var top_mesh := BoxMesh.new()
	top_mesh.size = Vector3(0.5, 0.28, 0.12) * SYMBOL_SIZE
	top_mesh.material = mat
	top.mesh = top_mesh
	top.position = Vector3(0.0, SYMBOL_Y + 0.2 * SYMBOL_SIZE, 0.0)
	_symbol.add_child(top)
	var tip := MeshInstance3D.new()
	var tip_mesh := PrismMesh.new()
	tip_mesh.size = Vector3(0.5, 0.32, 0.12) * SYMBOL_SIZE
	tip_mesh.material = mat
	tip.mesh = tip_mesh
	tip.rotation_degrees = Vector3(0.0, 0.0, 180.0)
	tip.position = Vector3(0.0, SYMBOL_Y - 0.1 * SYMBOL_SIZE, 0.0)
	_symbol.add_child(tip)


## Surprise (or unknown): a big "?" that always faces the camera.
func _build_question(color: Color) -> void:
	var label := Label3D.new()
	label.text = "?"
	label.font_size = 160
	label.pixel_size = 0.008
	label.outline_size = 16
	label.outline_modulate = Color.BLACK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, SYMBOL_Y, 0.0)
	_symbol.add_child(label)
	label.modulate = color.lightened(0.5)


## Flat ring on the ground in the power-up color (static, does not bob).
func _build_halo(color: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.56
	torus.outer_radius = 0.64
	var mat: StandardMaterial3D = _material(Color(color.r, color.g, color.b, 0.45), 1.2)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.material = mat
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.03, 0.0)
	add_child(ring)
