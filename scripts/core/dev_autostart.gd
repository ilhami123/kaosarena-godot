class_name DevAutostart
extends Node
## Developer shortcut (debug builds only): host/join from the command line, auto-ready in the
## lobby and let the host start the match once enough players are ready. Used by
## kaosarena/dev/kaos_oyna.sh. Never changes gameplay rules; it only presses the menu buttons.
##
## User args (after "--"):
##   --kaos-host               host a game
##   --kaos-join=<ip>          join a game
##   --kaos-port=<port>        port (default NetworkManager.DEFAULT_PORT)
##   --kaos-players=<n>        host starts the match when n players are ready (0 = stay in lobby)

var _host: bool = false
var _join_address: String = ""
var _port: int = 0
var _players: int = 0
var _start_sent: bool = false
var _retry_left: int = 20


## Returns a DevAutostart configured from the command line, or null when no --kaos-* args.
static func from_cmdline() -> DevAutostart:
	if not OS.is_debug_build():
		return null
	var node := DevAutostart.new()
	node._port = NetworkManager.DEFAULT_PORT
	var found: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--kaos-host":
			node._host = true
			found = true
		elif arg.begins_with("--kaos-join="):
			node._join_address = arg.trim_prefix("--kaos-join=")
			found = true
		elif arg.begins_with("--kaos-port="):
			node._port = arg.trim_prefix("--kaos-port=").to_int()
		elif arg.begins_with("--kaos-players="):
			node._players = arg.trim_prefix("--kaos-players=").to_int()
	if not found:
		node.free()
		return null
	node.name = "DevAutostart"
	return node


func _ready() -> void:
	NetworkManager.lobby.roster_changed.connect(_on_roster_changed)
	NetworkManager.join_failed.connect(_on_join_failed)
	get_tree().scene_changed.connect(_on_scene_changed)
	var recorder := DevRecorder.new()
	recorder.name = "DevRecorder"
	recorder.role = "host" if _host else "istemci_%d" % OS.get_process_id()
	recorder.is_host = _host
	add_child(recorder)
	var tuning := DevTuning.new()
	tuning.name = "DevTuning"
	add_child(tuning)
	_connect.call_deferred()


func _connect() -> void:
	if _host:
		print("DEV: host port=%d players=%d" % [_port, _players])
		NetworkManager.host_game(_port)
	else:
		print("DEV: join %s:%d" % [_join_address, _port])
		# The lobby scene is opened by the normal join flow; join_failed -> retry below.
		if NetworkManager.join_game(_join_address, _port) == OK:
			_check_connected()


## ENet keeps trying for a long time before it reports a failure: give up after 5 s and retry.
func _check_connected() -> void:
	await get_tree().create_timer(5.0).timeout
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		_on_join_failed("timeout")


func _on_join_failed(_reason: String) -> void:
	if _host or _retry_left <= 0:
		return
	_retry_left -= 1
	print("DEV: join failed, retrying (%d left)" % _retry_left)
	NetworkManager.close_connection()
	await get_tree().create_timer(1.0).timeout
	_connect()


func _on_roster_changed() -> void:
	var roster: Dictionary[int, bool] = NetworkManager.lobby.ready_by_peer
	var me: int = multiplayer.get_unique_id()
	if roster.has(me) and not roster[me]:
		NetworkManager.lobby.request_set_ready.rpc_id(1, true)
	if _host and _players > 0 and not _start_sent and roster.size() >= _players \
			and NetworkManager.lobby.can_start():
		_start_sent = true
		print("DEV: starting match with %d players" % roster.size())
		# Deferred: starting changes the scene; doing it inside roster_changed would free the
		# lobby UI while it is still handling the same signal.
		_start_match.call_deferred()


func _start_match() -> void:
	NetworkManager.lobby.request_start_match.rpc_id(1)


func _on_scene_changed() -> void:
	var scene: Node = get_tree().current_scene
	print("DEV: scene -> %s" % (scene.name if scene != null else "<none>"))
