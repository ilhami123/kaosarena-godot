class_name MatchManager
extends Node
## Server-authoritative match state machine. Lives in the arena scene.

signal state_changed(new_state: MatchState)
signal countdown_ticked(value: int)
signal winner_announced(winner_peer_id: int)

enum MatchState { LOBBY, COUNTDOWN, PLAYING, FINISHED }

@export var spawn_manager: SpawnManager
## Kept for scene wiring; eliminations now arrive through Player.eliminated.
@export var death_volume: DeathVolume
@export var countdown_from: int = 5
@export var countdown_step_seconds: float = 1.0
@export var load_timeout_seconds: float = 10.0
@export var victory_seconds: float = 5.0
## Short pause between despawning players and switching every peer to the lobby.
@export var lobby_return_delay: float = 0.3

var state: MatchState = MatchState.LOBBY

var _expected: Array[int] = []
var _loaded: Array[int] = []
var _started: bool = false
var _started_with: int = 0


func _ready() -> void:
	if multiplayer.is_server():
		_expected = _expected_peers()
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		spawn_manager.players_root.child_entered_tree.connect(_on_player_node_added)
		get_tree().create_timer(load_timeout_seconds).timeout.connect(_start_match)
		# Reports that arrived before this scene existed (fast clients) are already stored.
		NetworkManager.peer_arena_loaded.connect(_on_peer_arena_loaded)
		for peer_id: int in NetworkManager.arena_loaded_peers.duplicate():
			_on_peer_arena_loaded(peer_id)
	NetworkManager.report_arena_loaded.rpc_id(1)


## Server: a peer finished loading the arena (reported through the NetworkManager autoload).
func _on_peer_arena_loaded(sender: int) -> void:
	if not multiplayer.is_server() or _started:
		return
	if _expected.has(sender) and not _loaded.has(sender):
		_loaded.append(sender)
	if _loaded.size() >= _expected.size():
		_start_match()


@rpc("authority", "call_local", "reliable")
func sync_state(new_state: MatchState) -> void:
	state = new_state
	if new_state == MatchState.FINISHED:
		# Stop input traffic now so nothing is in flight when players despawn later.
		for node: Node in get_tree().get_nodes_in_group(&"players"):
			var player := node as Player
			if player != null:
				player.stop_input_sync()
	state_changed.emit(new_state)


## Server only.
func finish_match() -> void:
	if multiplayer.is_server() and state == MatchState.PLAYING:
		sync_state.rpc(MatchState.FINISHED)


func _start_match() -> void:
	if not multiplayer.is_server() or _started or _loaded.is_empty():
		return
	_started = true
	spawn_manager.spawn_players(_loaded.duplicate())
	_started_with = _loaded.size()
	_run_countdown()


func _run_countdown() -> void:
	_set_controls(false)
	sync_state.rpc(MatchState.COUNTDOWN)
	for value: int in range(countdown_from, 0, -1):
		sync_countdown.rpc(value)
		await get_tree().create_timer(countdown_step_seconds).timeout
		if state != MatchState.COUNTDOWN:
			_set_controls(true)
			return
	sync_countdown.rpc(0)
	_set_controls(true)
	sync_state.rpc(MatchState.PLAYING)
	# Someone may have left during the countdown: the last player standing wins right away.
	_check_winner(0)


@rpc("authority", "call_local", "reliable")
func sync_countdown(value: int) -> void:
	countdown_ticked.emit(value)


## Server only: lock/unlock every spawned player.
func _set_controls(enabled: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null:
			player.controls_enabled = enabled


func _expected_peers() -> Array[int]:
	var peers: Array[int] = []
	if NetworkManager.is_online():
		for peer_id: int in NetworkManager.lobby.ready_by_peer.keys():
			peers.append(peer_id)
	else:
		peers.append(multiplayer.get_unique_id())
	return peers


func _on_peer_disconnected(peer_id: int) -> void:
	_expected.erase(peer_id)
	_loaded.erase(peer_id)
	if not _started and not _expected.is_empty() and _loaded.size() >= _expected.size():
		_start_match()
	_check_winner(peer_id)


## Server: every spawned player reports its elimination (Death Volume fall or HP 0).
func _on_player_node_added(node: Node) -> void:
	var player := node as Player
	if player != null and not player.eliminated.is_connected(_on_player_eliminated):
		player.eliminated.connect(_on_player_eliminated)


func _on_player_eliminated(_peer_id: int) -> void:
	_check_winner(0)


## Server only. excluded_peer: a peer whose node is being freed (disconnect), 0 = none.
func _check_winner(excluded_peer: int) -> void:
	if not multiplayer.is_server() or state != MatchState.PLAYING or _started_with < 2:
		return
	var alive: Array[int] = []
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and player.is_alive and player.owner_peer_id != excluded_peer \
				and not player.is_queued_for_deletion():
			alive.append(player.owner_peer_id)
	if alive.size() > 1:
		return
	var winner: int = alive[0] if alive.size() == 1 else 0
	sync_state.rpc(MatchState.FINISHED)
	announce_winner.rpc(winner)
	await get_tree().create_timer(victory_seconds).timeout
	# Despawn players first (replicated) so no sync packets for freed nodes reach clients
	# after they leave the arena ("ERR_UNAUTHORIZED ... recv_nodes").
	spawn_manager.despawn_all()
	await get_tree().create_timer(lobby_return_delay).timeout
	NetworkManager.return_to_lobby_open()
	return_to_lobby.rpc()


@rpc("authority", "call_local", "reliable")
func announce_winner(winner_peer_id: int) -> void:
	winner_announced.emit(winner_peer_id)


@rpc("authority", "call_local", "reliable")
func return_to_lobby() -> void:
	SceneLoader.change_scene_to_file(SceneLoader.LOBBY)
