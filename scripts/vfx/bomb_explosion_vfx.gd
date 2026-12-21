class_name BombExplosionVfx
extends Node3D
## One explosion (presentation only): fireball that fills the blast radius, shock ring, sparks,
## smoke and a flash of light. Frees itself.

const BURST: PackedScene = preload("res://scenes/vfx/power_pickup_vfx.tscn")
const FIRE := Color(1.0, 0.55, 0.12)
const SMOKE := Color(0.28, 0.26, 0.26)
const LIFE: float = 1.2
const FLASH_TIME: float = 0.35


static func spawn(host: Node, at: Vector3, radius: float) -> void:
	var vfx := BombExplosionVfx.new()
	host.add_child(vfx)
	vfx.global_position = at
	vfx._play(radius)


func _play(radius: float) -> void:
	_ball(Color(1.0, 0.95, 0.75, 0.95), radius * 0.55, 0.16)
	_ball(Color(FIRE, 0.6), radius, 0.32)
	_ball(Color(SMOKE, 0.45), radius * 0.8, 0.8)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.86
	ring.outer_radius = 1.0
	_grow(ring, Color(1.0, 0.85, 0.5, 0.9), radius * 1.15, 0.35)
	_burst(FIRE, 4.0)
	_burst(Color(1.0, 0.9, 0.4), 2.5)
	_burst(SMOKE, 3.0)
	var light := OmniLight3D.new()
	light.light_color = FIRE
	light.light_energy = 8.0
	light.omni_range = radius * 3.0
	add_child(light)
	var tween: Tween = create_tween()
	tween.tween_property(light, "light_energy", 0.0, FLASH_TIME)
	tween.tween_interval(LIFE - FLASH_TIME)
	tween.tween_callback(queue_free)


func _ball(color: Color, size: float, time: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_grow(sphere, color, size, time)


func _grow(mesh: PrimitiveMesh, color: Color, size: float, time: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.scale = Vector3.ONE * size * 0.25
	add_child(node)
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * size, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)


func _burst(color: Color, size: float) -> void:
	var vfx := BURST.instantiate() as GPUParticles3D
	var mesh := (vfx.draw_pass_1 as QuadMesh).duplicate() as QuadMesh
	var mat := (mesh.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	mat.albedo_color = color
	mesh.material = mat
	vfx.draw_pass_1 = mesh
	add_child(vfx)
	vfx.scale = Vector3.ONE * size
