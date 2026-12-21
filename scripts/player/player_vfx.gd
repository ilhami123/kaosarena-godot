class_name PlayerVfx
extends Node
## Cosmetic combat VFX of one player, spawned locally from replicated events (every peer).

const HIT_SPARK: PackedScene = preload("res://scenes/vfx/hit_spark_vfx.tscn")
const DUST: PackedScene = preload("res://scenes/vfx/dust_landing_vfx.tscn")

## Spark size per hit tier (LIGHT, MEDIUM, HEAVY).
@export var spark_scales: Array[float] = [1.0, 1.35, 2.0]
@export var hit_height: float = 1.1
@export var hit_front_offset: float = 0.45

var spark_count: int = 0
var dust_count: int = 0
var _player: Player


func setup(player: Player, ragdoll: PlayerRagdoll) -> void:
	_player = player
	player.combat.hit_reacted.connect(_on_hit_reacted)
	ragdoll.hit_ground.connect(_on_hit_ground)


func _on_hit_reacted(tier: int, direction: Vector3) -> void:
	var pos: Vector3 = _player.global_position + Vector3.UP * hit_height - direction * hit_front_offset
	var s: float = spark_scales[clampi(tier, 0, spark_scales.size() - 1)]
	_spawn(HIT_SPARK, pos, s, -direction)
	spark_count += 1


func _on_hit_ground(position: Vector3, _speed: float) -> void:
	_spawn(DUST, Vector3(position.x, _player.global_position.y + 0.05, position.z), 1.0, Vector3.ZERO)
	dust_count += 1


func _spawn(scene: PackedScene, pos: Vector3, size: float, facing: Vector3) -> void:
	var host: Node = _player.get_parent()
	if host == null:
		return
	var vfx := scene.instantiate() as Node3D
	host.add_child(vfx)
	vfx.global_position = pos
	# Particle +Z points along `facing` (sparks fly back toward the attacker side).
	if facing.length_squared() > 0.001 and absf(facing.normalized().y) < 0.95:
		vfx.look_at(pos - facing, Vector3.UP)
	vfx.scale = Vector3.ONE * size
