class_name PlayerBombs
extends Node
## Bomb handling of one player. Server: light, throw, drop, pick up. Every peer: `held` follows the
## bomb's replicated holder and drives the arms, sound and camera through holding_changed.

signal holding_changed(holding: bool)  # every peer
signal thrown(bomb: Bomb, velocity: Vector3)  # server

var held: Bomb = null
var _player: Player
var _wait: float = 0.0


func setup(player: Player) -> void:
	_player = player


func is_holding() -> bool:
	return is_instance_valid(held)


## Server: where the held bomb is (over the head, higher while grown).
func hold_point() -> Vector3:
	return _player.global_transform * hold_local()


func hold_local() -> Vector3:
	return Vector3.UP * Bomb.tuning.hold_height * _player.power_ups.smooth_scale


## Server, every tick. Returns whether the E press is still free for PlayerGrab.
func server_step(bomb_pressed: bool, grab_pressed: bool, can_act: bool, delta: float) -> bool:
	_wait = maxf(_wait - delta, 0.0)
	if is_holding():
		if not can_act:
			drop()
		elif bomb_pressed or grab_pressed:
			throw_held()
		return false
	if bomb_pressed and can_act and _wait <= 0.0 and not _player.grab.is_busy():
		var field := get_tree().get_first_node_in_group(&"bomb_field") as BombField
		if field != null and field.light_for(_player) != null:
			_player.combat.cancel_punch()
			return false
	return grab_pressed


func throw_held() -> void:
	var bomb: Bomb = held
	var v: Vector3 = throw_velocity()
	_wait = Bomb.tuning.relight_delay
	bomb.release(v)
	thrown.emit(bomb, v)


## Server: lets go without a throw (knocked down, grabbed, eliminated). The fuse keeps burning.
func drop() -> void:
	if multiplayer.is_server() and is_holding():
		held.release(_player.linear_velocity * 0.5)


## Server: the nearest loose bomb in front of the player goes into the hands.
func try_pick_up() -> bool:
	if is_holding():
		return false
	var forward: Vector3 = _forward()
	var best: Bomb = null
	var best_dist: float = Bomb.tuning.pick_range
	for node: Node in get_tree().get_nodes_in_group(&"bombs"):
		var bomb := node as Bomb
		if bomb == null or not bomb.is_loose():
			continue
		var to: Vector3 = bomb.global_position - _player.global_position
		if to.y < -1.0 or to.y > Bomb.tuning.hold_height:
			continue
		to.y = 0.0
		var dist: float = to.length()
		if dist < best_dist and (dist < 0.6 or forward.dot(to / dist) > 0.2):
			best = bomb
			best_dist = dist
	if best != null:
		best.take(_player)
	return best != null


## Own movement and spin go into the throw, as when throwing a player.
func throw_velocity() -> Vector3:
	var d: BombData = Bomb.tuning
	var spin: float = absf(_player.yaw_rate) * d.throw_spin_share * _player._spin.build(_player.stats.throw_spin_full_angle)
	var v: Vector3 = _player.linear_velocity * d.throw_velocity_share + _forward() * (d.throw_base + spin) * _player.power_ups.throw_mult()
	v.y = maxf(v.y, 0.0) + d.throw_lift
	return v


func on_bomb_taken(bomb: Bomb) -> void:
	if held == bomb:
		return
	held = bomb
	holding_changed.emit(true)


func on_bomb_left(bomb: Bomb) -> void:
	if held != bomb:
		return
	held = null
	holding_changed.emit(false)


func _forward() -> Vector3:
	var f: Vector3 = -_player.global_basis.z
	return Vector3(f.x, 0.0, f.z).normalized()


## Server: a player leaving the game lets go of the bomb.
func _exit_tree() -> void:
	if is_holding() and held.is_inside_tree() and multiplayer.is_server():
		held.release(Vector3.ZERO)
