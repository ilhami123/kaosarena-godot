class_name SpawnManager
extends Node
## Server-only: assigns distinct spawn markers and spawns/despawns players.

const PLAYER_SCENE: PackedScene = preload("res://scenes/characters/player.tscn")

@export var spawn_points: Node3D
@export var players_root: Node3D

var _free_markers: Array[Marker3D] = []
## peer_id -> marker it occupies, so a leaving player frees its marker.
var _marker_of: Dictionary[int, Marker3D] = {}
## peer_id -> team color index, so a leaving player frees its color.
var _color_of: Dictionary[int, int] = {}


func _ready() -> void:
	if not multiplayer.is_server():
		return
	_reset_markers()
	multiplayer.peer_disconnected.connect(despawn_player)


func spawn_players(peer_ids: Array[int]) -> void:
	for peer_id: int in peer_ids:
		spawn_player(peer_id)


func spawn_player(peer_id: int) -> void:
	if not multiplayer.is_server() or players_root.has_node(str(peer_id)):
		return
	if _free_markers.is_empty():
		push_warning("SpawnManager: no free spawn marker for peer %d" % peer_id)
		return
	var marker: Marker3D = _free_markers.pop_back()
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	player.color_index = _lowest_free_color()
	_color_of[peer_id] = player.color_index
	player.skin_index = NetworkManager.lobby.skin_of(peer_id)
	# Local to players_root so the spawn stays correct even if that node is moved.
	player.position = players_root.to_local(marker.global_position)
	player.rotation = Vector3(0.0, marker.global_rotation.y - players_root.global_rotation.y, 0.0)
	players_root.add_child(player, true)
	_marker_of[peer_id] = marker


## Server only: removes every player (replicated as despawns) before leaving the arena.
func despawn_all() -> void:
	if not multiplayer.is_server():
		return
	for child: Node in players_root.get_children():
		despawn_player(String(child.name).to_int())


func despawn_player(peer_id: int) -> void:
	var node: Node = players_root.get_node_or_null(str(peer_id))
	if node != null:
		node.queue_free()
	if _marker_of.has(peer_id):
		_free_markers.append(_marker_of[peer_id])
		_marker_of.erase(peer_id)
	_color_of.erase(peer_id)


func _reset_markers() -> void:
	_free_markers.clear()
	_marker_of.clear()
	_color_of.clear()
	for child: Node in spawn_points.get_children():
		if child is Marker3D:
			_free_markers.append(child as Marker3D)
	_free_markers.shuffle()


## First color index no current player uses (join order: host gets 0 = red).
func _lowest_free_color() -> int:
	var index: int = 0
	while index in _color_of.values():
		index += 1
	return index
