class_name HitInfo
extends RefCounted
## Data for one landed hit, built by the attacker's PlayerCombat on the server.

enum Tier { LIGHT, MEDIUM, HEAVY }

var attacker_peer_id: int = 0
var damage: int = 0
## Horizontal, normalized: attacker -> target.
var direction: Vector3 = Vector3.ZERO
var tier: Tier = Tier.LIGHT
## Base knockback speed (m/s) of the attacker's punch.
var knockback: float = 0.0
## Attacker's punch was a strong one (thrown while sprinting).
var strong: bool = false
## 0..1, attacker speed toward the target / sprint speed.
var momentum: float = 0.0


func _init(p_attacker_peer_id: int = 0, p_damage: int = 0, p_direction: Vector3 = Vector3.ZERO, p_tier: Tier = Tier.LIGHT, p_knockback: float = 0.0) -> void:
	attacker_peer_id = p_attacker_peer_id
	damage = p_damage
	var flat := Vector3(p_direction.x, 0.0, p_direction.z)
	direction = flat.normalized() if flat.length_squared() > 0.0 else Vector3.ZERO
	tier = p_tier
	knockback = p_knockback
