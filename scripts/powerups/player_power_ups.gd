class_name PlayerPowerUps
extends Node
## Power-up state of one Player. The server decides (grant, absorb, clear, expiry); every peer
## follows the replicated values through the setters and shows the effect. Multipliers are read
## by the player's own systems and never touch the shared PlayerStats.

signal power_up_changed(data: PowerUpData)  # every peer; null = ended
signal picked_up(data: PowerUpData)  # every peer
signal shield_changed(shield: int, max_shield: int)  # every peer
signal shield_broken  # every peer, once per break

const CATALOG: PowerUpCatalog = preload("res://resources/powerups/power_up_catalog.tres")
const SMOOTH_SCALE_RATE: float = 1.0  # scale per second
const CAPSULE_NAME: String = "CollisionShape3D"
const LOCOMOTION_PATH: String = "VisualRoot/PlayerLocomotion"

## Replicated, listed in this order in player.tscn: the setters read the earlier values.
var active_index: int = -1:
	set = _set_active_index
var shield: int = 0:
	set = _set_shield
## Counts shield breaks, so every peer can tell a break from an expiry.
var break_seq: int = 0:
	set = _set_break_seq
var pickup_seq: int = 0:
	set = _set_pickup_seq
## Seconds left (HUD). Every peer counts it down; only the server ends the power-up.
var time_left: float = 0.0
## Every peer: body_scale() eased over time. The hold height of a carried player follows it, so a
## size change while carrying raises or lowers the held player instead of jolting it.
var smooth_scale: float = 1.0

var _player: Player
## is_lying() at the last physics tick: the size is re-applied when it changes.
var _was_lying: bool = false
## Capsule copy (never the shared resource) and its base values, so scaling never compounds.
var _capsule: CapsuleShape3D
var _base_radius: float = 0.4
var _base_height: float = 1.8
var _base_y: float = 0.9


## Called once by the owner in _ready (every peer).
func setup(player: Player) -> void:
	_player = player
	var col := player.get_node(CAPSULE_NAME) as CollisionShape3D
	_capsule = (col.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	col.shape = _capsule
	_base_radius = _capsule.radius
	_base_height = _capsule.height
	_base_y = col.position.y
	apply_body()


func data() -> PowerUpData:
	return CATALOG.get_entry(active_index)


## Server only. Picks up power-up `index`: replaces the current one, refills the shield and
## restarts the timer (also when the same power-up is picked again).
func grant(index: int) -> void:
	if not multiplayer.is_server():
		return
	var d: PowerUpData = CATALOG.get_entry(index)
	if d == null or not _player.is_alive or _player._dying:
		return
	active_index = index  # setter: size and mass
	shield = d.shield_hp
	pickup_seq += 1  # setter: time and pickup event


## Server only. Ends the power-up now (expiry, break, knockdown, elimination).
func clear() -> void:
	if not multiplayer.is_server():
		return
	active_index = -1
	shield = 0


## Server only. Takes damage from the shield first. True = the hit was absorbed (no HP loss, no
## knockback); the hit that empties the shield breaks it and is absorbed as well.
func absorb(damage: int) -> bool:
	if not multiplayer.is_server() or shield <= 0:
		return false
	shield = maxi(shield - damage, 0)
	if shield == 0:
		break_seq += 1
		clear()
	return true


## Server only. Growth (lost_on_knockdown) ends when the player goes down.
func on_knocked_down() -> void:
	var d: PowerUpData = data()
	if d != null and d.lost_on_knockdown:
		clear()


func _physics_process(delta: float) -> void:
	if is_lying() != _was_lying:
		_was_lying = not _was_lying
		apply_body()
	smooth_scale = move_toward(smooth_scale, body_scale(), SMOOTH_SCALE_RATE * delta)
	if active_index < 0:
		return
	time_left = maxf(time_left - delta, 0.0)
	if multiplayer.is_server() and time_left <= 0.0:
		clear()


## Capsule and visual size follow body_scale(); the feet stay on the ground (origin).
func apply_body() -> void:
	if _capsule == null:
		return
	var s: float = body_scale()
	_capsule.radius = _base_radius * s
	_capsule.height = _base_height * s
	(_player.get_node(CAPSULE_NAME) as CollisionShape3D).position.y = _base_y * s
	(_player.get_node(LOCOMOTION_PATH) as PlayerLocomotion).body_scale = s


## Growth picked up while lying shows only after standing up: a ragdoll skeleton must not be scaled.
func body_scale() -> float:
	var d: PowerUpData = data()
	return d.body_scale if d != null and not is_lying() else 1.0


## Every peer: knocked down, or the ragdoll is still blending back to the standing pose.
func is_lying() -> bool:
	return _player != null and (_player.is_knocked_down or _player.is_ragdoll_active())


func speed_mult() -> float:
	var d: PowerUpData = data()
	return d.speed_mult if d != null else 1.0


func damage_mult() -> float:
	var d: PowerUpData = data()
	return d.damage_mult if d != null else 1.0


func knockback_mult() -> float:
	var d: PowerUpData = data()
	return d.knockback_mult if d != null else 1.0


func heavy_speed_mult() -> float:
	var d: PowerUpData = data()
	return d.heavy_speed_mult if d != null else 1.0


func throw_mult() -> float:
	var d: PowerUpData = data()
	return d.throw_mult if d != null else 1.0


func knockback_taken_mult() -> float:
	var d: PowerUpData = data()
	return d.knockback_taken_mult if d != null else 1.0


func mass_mult() -> float:
	var d: PowerUpData = data()
	return d.mass_mult if d != null else 1.0


func _max_shield() -> int:
	var d: PowerUpData = data()
	return d.shield_hp if d != null else 0


func _set_active_index(value: int) -> void:
	if value == active_index:
		return
	active_index = value
	if _player != null:
		apply_body()
		if multiplayer.is_server():
			_player.refresh_mass()
	power_up_changed.emit(data())


func _set_shield(value: int) -> void:
	if value == shield:
		return
	shield = value
	shield_changed.emit(shield, _max_shield())


func _set_break_seq(value: int) -> void:
	if value == break_seq:
		return
	break_seq = value
	shield_broken.emit()


func _set_pickup_seq(value: int) -> void:
	if value == pickup_seq:
		return
	pickup_seq = value
	var d: PowerUpData = data()
	if d != null:
		time_left = d.duration
		picked_up.emit(d)
