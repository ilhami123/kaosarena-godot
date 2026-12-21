extends Node
## Autoload: ENet connection, client/server lifecycle, peer tracking.

signal host_started
signal join_succeeded
signal join_failed(reason: String)
signal disconnected_from_server
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
## Server: a peer finished loading the arena (see report_arena_loaded).
signal peer_arena_loaded(peer_id: int)

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 8

var peer_ids: Array[int] = []
var last_error: String = ""
var lobby: LobbyRoster
## Server: peers that reported a loaded arena for the current match. Lives on this autoload
## (always present) so a client that loads faster than the host is never lost: an RPC to the
## arena's MatchManager would be dropped while the host is still loading it.
var arena_loaded_peers: Array[int] = []


func _ready() -> void:
	lobby = LobbyRoster.new()
	lobby.name = "LobbyRoster"
	add_child(lobby)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		last_error = "Sunucu açılamadı (port %d): %s" % [port, error_string(err)]
		join_failed.emit(last_error)
		return err
	multiplayer.multiplayer_peer = peer
	peer_ids = [1]
	arena_loaded_peers.clear()
	lobby.reset_for_host()
	last_error = ""
	host_started.emit()
	SceneLoader.change_scene_to_file(SceneLoader.LOBBY)
	return OK


func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, port)
	if err != OK:
		last_error = "Bağlanılamadı (%s:%d): %s" % [address, port, error_string(err)]
		join_failed.emit(last_error)
		return err
	multiplayer.multiplayer_peer = peer
	return OK


## Every peer, once its arena scene is ready: tell the server.
@rpc("any_peer", "call_local", "reliable")
func report_arena_loaded() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	if not arena_loaded_peers.has(sender):
		arena_loaded_peers.append(sender)
		peer_arena_loaded.emit(sender)


func close_connection() -> void:
	arena_loaded_peers.clear()
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	# Offline peer (not null): get_unique_id() keeps returning 1 without errors.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer_ids.clear()
	lobby.clear()


func return_to_lobby_open() -> void:
	if multiplayer.is_server():
		multiplayer.multiplayer_peer.refuse_new_connections = false


func is_online() -> bool:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _on_peer_connected(peer_id: int) -> void:
	if not peer_ids.has(peer_id):
		peer_ids.append(peer_id)
	lobby.server_add_peer(peer_id)
	peer_joined.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	peer_ids.erase(peer_id)
	lobby.server_remove_peer(peer_id)
	peer_left.emit(peer_id)


func _on_connected_to_server() -> void:
	last_error = ""
	lobby.request_roster.rpc_id(1)
	lobby.request_set_skin.rpc_id(1, PlayerPrefs.get_skin())
	join_succeeded.emit()
	SceneLoader.change_scene_to_file(SceneLoader.LOBBY)


func _on_connection_failed() -> void:
	close_connection()
	last_error = "Sunucuya bağlanılamadı."
	join_failed.emit(last_error)


func _on_server_disconnected() -> void:
	close_connection()
	last_error = "Sunucu bağlantısı koptu."
	disconnected_from_server.emit()
	SceneLoader.change_scene_to_file(SceneLoader.MAIN_MENU)
