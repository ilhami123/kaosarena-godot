class_name GrabEscape
extends RefCounted
## Server: how a held player gets free. After escape_delay seconds in the hands, ONE punch
## (no mashing, early presses do nothing) lands on the carrier's head: the carrier is hurt and
## shoved, the held player hops off and cannot be grabbed again for a moment.

## Seconds from the punch press to the hit. PlayerAnimation raises and slams the arm in this time.
const STRIKE_TIME: float = 0.25

var _player: Player
var _held_time: float = 0.0
var _strike_left: float = -1.0
var _immune_left: float = 0.0


func setup(player: Player) -> void:
	_player = player


func is_immune() -> bool:
	return _immune_left > 0.0


## Every physics tick of the owner.
func tick(delta: float) -> void:
	_immune_left = maxf(_immune_left - delta, 0.0)
	if not _player.grab.is_held():
		_held_time = 0.0
		_strike_left = -1.0
		return
	_held_time += delta
	if _strike_left < 0.0:
		return
	_strike_left = maxf(_strike_left - delta, 0.0)
	if _strike_left <= 0.0:
		_strike_left = -1.0
		_break_free()


## A punch press. Returns true when the player is held (the press is handled here, or ignored).
func punch() -> bool:
	if not _player.grab.is_held():
		return false
	if _held_time >= _player.stats.escape_delay and _strike_left < 0.0 and _player.combat.request_punch(false):
		_strike_left = STRIKE_TIME
	return true


func _break_free() -> void:
	var carrier: Player = _player.grab.holder
	if not is_instance_valid(carrier):
		return
	var stats: PlayerStats = _player.stats
	var forward: Vector3 = -carrier.global_basis.z
	carrier.grab.release(Vector3.ZERO)
	_immune_left = stats.escape_immunity
	# Hops off behind the carrier, who stumbles forward.
	var back := -Vector3(forward.x, 0.0, forward.z).normalized()
	_player.velocity += back * stats.escape_hop + Vector3.UP * stats.escape_hop
	var hit := HitInfo.new(_player.owner_peer_id, stats.escape_damage, -back, HitInfo.Tier.MEDIUM, stats.escape_knockback)
	carrier.combat.receive_hit(hit)
	_player.combat.hit_landed.emit(carrier, hit)
