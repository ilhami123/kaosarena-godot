class_name LobbyRoster
extends Node
## Server-authoritative lobby state (who is connected, who is ready). Child of NetworkManager.

signal roster_changed
signal match_starting

const MIN_PLAYERS: int = 2
const MAX_PLAYERS: int = NetworkManager.MAX_PLAYERS

## peer_id -> ready. Authoritative on the server, mirrored on clients.
var ready_by_peer: Dictionary[int, bool] = {}
## peer_id -> character skin index (CharacterCatalog). Same authority as ready_by_peer.
var skin_by_peer: Dictionary[int, int] = {}

var _catalog: CharacterCatalog = CharacterCatalog.load_default()


func reset_for_host() -> void:
	ready_by_peer = {1: false}
	skin_by_peer = {1: _catalog.clamp_index(PlayerPrefs.get_skin())}
	_broadcast()


func clear() -> void:
	ready_by_peer.clear()
	skin_by_peer.clear()
	roster_changed.emit()


func skin_of(peer_id: int) -> int:
	return _catalog.clamp_index(skin_by_peer.get(peer_id, 0))


func server_add_peer(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	ready_by_peer[peer_id] = false
	skin_by_peer[peer_id] = 0  # until the client sends its choice (request_set_skin)
	# The new peer's ENet channels may not be up yet inside peer_connected, so _broadcast()
	# skips it; it pulls the roster itself via request_roster() once connected.
	_broadcast()


func server_remove_peer(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	ready_by_peer.erase(peer_id)
	skin_by_peer.erase(peer_id)
	_broadcast()


func can_start() -> bool:
	var count: int = ready_by_peer.size()
	if count < MIN_PLAYERS or count > MAX_PLAYERS:
		return false
	for is_ready: bool in ready_by_peer.values():
		if not is_ready:
			return false
	return true


@rpc("any_peer", "call_local", "reliable")
func request_set_ready(is_ready: bool) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = _sender()
	if not ready_by_peer.has(sender):
		return
	ready_by_peer[sender] = is_ready
	_broadcast()


@rpc("any_peer", "call_local", "reliable")
func request_set_skin(index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = _sender()
	if not ready_by_peer.has(sender):
		return
	skin_by_peer[sender] = _catalog.clamp_index(index)
	_broadcast()


## Called by a client once its connection is fully up (connected_to_server).
@rpc("any_peer", "call_remote", "reliable")
func request_roster() -> void:
	if not multiplayer.is_server():
		return
	receive_roster.rpc_id(multiplayer.get_remote_sender_id(), ready_by_peer, skin_by_peer)


@rpc("any_peer", "call_local", "reliable")
func request_start_match() -> void:
	if not multiplayer.is_server() or _sender() != 1 or not can_start():
		return
	multiplayer.multiplayer_peer.refuse_new_connections = true
	NetworkManager.arena_loaded_peers.clear()  # fresh load reports for this match
	for peer_id: int in ready_by_peer.keys():
		ready_by_peer[peer_id] = false
	_broadcast()
	start_match.rpc()


@rpc("authority", "call_local", "reliable")
func receive_roster(roster: Dictionary, skins: Dictionary) -> void:
	# With call_local the server passes its own dictionaries; copy before clearing.
	var incoming: Dictionary = roster.duplicate()
	var incoming_skins: Dictionary = skins.duplicate()
	ready_by_peer.clear()
	skin_by_peer.clear()
	for key: Variant in incoming.keys():
		ready_by_peer[int(key)] = bool(incoming[key])
		skin_by_peer[int(key)] = _catalog.clamp_index(int(incoming_skins.get(key, 0)))
	roster_changed.emit()


@rpc("authority", "call_local", "reliable")
func start_match() -> void:
	match_starting.emit()
	SceneLoader.change_scene_to_file(SceneLoader.ARENA)


## Server only. Sends to each peer whose ENet connection is fully up; peers that are still
## connecting or already disconnecting are skipped (sending to them errors: "max channels: 0").
func _broadcast() -> void:
	if not multiplayer.is_server():
		return
	roster_changed.emit()
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	for peer_id: int in multiplayer.get_peers():
		if enet != null:
			var packet_peer: ENetPacketPeer = enet.get_peer(peer_id)
			if packet_peer == null or packet_peer.get_state() != ENetPacketPeer.STATE_CONNECTED:
				continue
		receive_roster.rpc_id(peer_id, ready_by_peer, skin_by_peer)


func _sender() -> int:
	var sender: int = multiplayer.get_remote_sender_id()
	return multiplayer.get_unique_id() if sender == 0 else sender
