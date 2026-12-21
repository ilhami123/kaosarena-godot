class_name BombField
extends Node
## Arena bomb director: the server spawns bombs here (the spawner builds them on every peer), counts
## them per player and removes them all when the match ends.

const BOMB_SCENE: String = "res://scenes/bombs/bomb.tscn"
## MatchManager.MatchState.FINISHED (untyped link: MatchManager needs the autoloads, tests do not).
const STATE_FINISHED: int = 3

@export var match_manager: Node

@onready var _root: Node3D = $Bombs
@onready var _spawner: MultiplayerSpawner = $Spawner


func _enter_tree() -> void:
	add_to_group(&"bomb_field")


func _ready() -> void:
	_spawner.spawn_function = _make_bomb
	if match_manager != null:
		match_manager.connect(&"state_changed", _on_state_changed)


## Every peer: live bombs lit by this player (in a hand or on the arena).
func live_count(peer_id: int) -> int:
	var n: int = 0
	for node: Node in _root.get_children():
		var bomb := node as Bomb
		if bomb != null and bomb.owner_id == peer_id and not bomb.is_spent and not bomb.is_queued_for_deletion():
			n += 1
	return n


func available(peer_id: int) -> int:
	return maxi(Bomb.tuning.max_per_player - live_count(peer_id), 0)


## Server only. A new lit bomb in the player's hands, or null when all of theirs are out.
func light_for(player: Player) -> Bomb:
	if not multiplayer.is_server() or available(player.owner_peer_id) <= 0:
		return null
	var bomb := _spawner.spawn([player.owner_peer_id, player.color_index, player.bombs.hold_point()]) as Bomb
	if bomb != null:
		bomb.take(player)
	return bomb


func clear() -> void:
	if multiplayer.is_server():
		for node: Node in _root.get_children():
			node.queue_free()


## Every peer: the spawner's factory. Data = [owner peer id, color index, position].
func _make_bomb(data: Variant) -> Node:
	var args: Array = data
	var bomb := (load(BOMB_SCENE) as PackedScene).instantiate() as Bomb
	bomb.owner_id = args[0]
	bomb.color_index = args[1]
	bomb.position = args[2]
	bomb.holder_id = args[0]  # it starts in the hands of the player who lit it
	return bomb


func _on_state_changed(state: int) -> void:
	if state == STATE_FINISHED:
		clear()
