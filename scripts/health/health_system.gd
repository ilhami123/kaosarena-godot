class_name HealthSystem
extends Node
## Authoritative health of one player. Server-only writes. Knows nothing about players,
## combat or UI: it receives numbers and emits signals (call down, signal up).

signal health_changed(health: int, max_health: int)
signal damaged(amount: int, source_peer_id: int)
## Fires once when health reaches 0. The owner decides what death means (TASK-021).
signal died(source_peer_id: int)

var max_health: int = 1
## Replicated (on change). The setter emits health_changed on every peer.
var health: int = 1:
	set = _set_health


## Sets max health and fills health. Called once by the owner in _ready.
func setup(max_value: int) -> void:
	max_health = maxi(max_value, 1)
	health = max_health
	health_changed.emit(health, max_health)


func is_dead() -> bool:
	return health <= 0


## Server only. Ignores non-positive amounts and damage after death.
func apply_damage(amount: int, source_peer_id: int) -> void:
	if not multiplayer.is_server() or amount <= 0 or is_dead():
		return
	health = maxi(health - amount, 0)
	damaged.emit(amount, source_peer_id)
	if health == 0:
		died.emit(source_peer_id)


func _set_health(value: int) -> void:
	var clamped: int = clampi(value, 0, max_health)
	if clamped == health:
		return
	health = clamped
	health_changed.emit(health, max_health)
