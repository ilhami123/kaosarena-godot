class_name PlayerInput
extends Node
## Reads local input for ONE player. Active only on the client that owns that player.
## Produces intent only: no movement, no combat state changes.

signal jump_requested
signal punch_requested
signal grab_requested

## Peer that controls this player. Set by the player/spawner (TASK-006). 0 = nobody.
var owner_peer_id: int = 0
## Normalized (length <= 1) movement intent. x = right, y = back (Godot 2D convention).
var move_vector: Vector2 = Vector2.ZERO
var is_sprinting: bool = false
## Server-side jump flag, consumed by Player each physics tick.
var jump_pending: bool = false
## Server: E was pressed (grab if free, throw if carrying). Consumed by Player each tick.
var grab_press_pending: bool = false
## Server: the bomb key was pressed (light one, or throw the one in the hands).
var bomb_pending: bool = false
## Server-side punch flag, consumed by Player each physics tick.
var punch_pending: bool = false


func is_local_owner() -> bool:
	return owner_peer_id != 0 and multiplayer.get_unique_id() == owner_peer_id


func _physics_process(_delta: float) -> void:
	if not is_local_owner():
		return
	# get_vector applies the per-action deadzones and clamps length to 1.
	move_vector = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	is_sprinting = Input.is_action_pressed(&"sprint")


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_owner():
		return
	if event.is_action_pressed(&"jump"):
		request_jump.rpc_id(1)
		jump_requested.emit()
	elif event.is_action_pressed(&"punch"):
		request_punch.rpc_id(1)
		punch_requested.emit()
	elif event.is_action_pressed(&"grab"):
		request_grab_start.rpc_id(1)
		grab_requested.emit()
	elif event.is_action_pressed(&"bomb"):
		request_bomb.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_jump() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if sender != owner_peer_id:
		return
	jump_pending = true


@rpc("any_peer", "call_local", "reliable")
func request_punch() -> void:
	if not multiplayer.is_server() or not _sender_ok():
		return
	punch_pending = true


@rpc("any_peer", "call_local", "reliable")
func request_grab_start() -> void:
	if not multiplayer.is_server() or not _sender_ok():
		return
	grab_press_pending = true


@rpc("any_peer", "call_local", "reliable")
func request_bomb() -> void:
	if not multiplayer.is_server() or not _sender_ok():
		return
	bomb_pending = true


func consume_bomb() -> bool:
	var pending: bool = bomb_pending
	bomb_pending = false
	return pending


func consume_grab_press() -> bool:
	var pending: bool = grab_press_pending
	grab_press_pending = false
	return pending


## True when the RPC sender is the peer that owns this input (call_local: sender 0 = self).
func _sender_ok() -> bool:
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	return sender == owner_peer_id


func consume_jump() -> bool:
	var pending: bool = jump_pending
	jump_pending = false
	return pending


func consume_punch() -> bool:
	var pending: bool = punch_pending
	punch_pending = false
	return pending
