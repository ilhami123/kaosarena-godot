class_name DebugOverlay
extends CanvasLayer
## Dev-build diagnostics (FPS, draw calls, network, match state, ping). Toggle: toggle_debug.

@export var refresh_seconds: float = 0.25

@onready var _panel: Control = %Panel
@onready var _text: Label = %Text


func _ready() -> void:
	_panel.visible = false
	var timer := Timer.new()
	timer.wait_time = refresh_seconds
	timer.autostart = true
	timer.timeout.connect(_refresh)
	add_child(timer)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		_panel.visible = not _panel.visible
		_refresh()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not _panel.visible:
		return
	var lines: PackedStringArray = []
	lines.append("FPS: %d  (%.1f ms)" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	lines.append("Draw calls: %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	lines.append("Peer ID: %d   Sunucu: %s" % [multiplayer.get_unique_id(), "evet" if multiplayer.is_server() else "hayır"])
	lines.append("Bağlantı: %s" % ("çevrimiçi" if NetworkManager.is_online() else "çevrimdışı"))
	lines.append("Ping: %s" % _ping_text())
	lines.append_array(_match_lines())
	_text.text = "\n".join(lines)


func _ping_text() -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null or not NetworkManager.is_online():
		return "-"
	if not multiplayer.is_server():
		var server: ENetPacketPeer = enet.get_peer(1)
		return "-" if server == null else "%d ms" % int(server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	var parts: PackedStringArray = []
	for peer_id: int in multiplayer.get_peers():
		var packet_peer: ENetPacketPeer = enet.get_peer(peer_id)
		if packet_peer != null:
			parts.append("%d: %d ms" % [peer_id, int(packet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))])
	return "-" if parts.is_empty() else ", ".join(parts)


func _match_lines() -> PackedStringArray:
	var out: PackedStringArray = []
	var scene: Node = get_tree().current_scene
	var match_manager := scene.get_node_or_null("MatchManager") as MatchManager if scene != null else null
	if match_manager == null:
		out.append("Maç: - (sahne: %s)" % (scene.name if scene != null else "-"))
		return out
	out.append("Maç durumu: %s" % MatchManager.MatchState.keys()[match_manager.state])
	var total: int = 0
	var alive: int = 0
	var local_auth: String = "-"
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player == null:
			continue
		total += 1
		alive += 1 if player.is_alive else 0
		if player.is_local_owner():
			local_auth = "%d (sahip %d)" % [player.get_multiplayer_authority(), player.owner_peer_id]
	out.append("Oyuncular: %d hayatta / %d" % [alive, total])
	out.append("Yerel oyuncu authority: %s" % local_auth)
	return out
