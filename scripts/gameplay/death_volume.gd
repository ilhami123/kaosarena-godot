class_name DeathVolume
extends Area3D
## Server-only elimination trigger below the arena.

signal player_eliminated(peer_id: int)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not multiplayer.is_server():
		return
	var player := body as Player
	if player == null or not player.is_alive:
		return
	player.eliminate()
	player_eliminated.emit(player.owner_peer_id)
