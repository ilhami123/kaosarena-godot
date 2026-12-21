class_name LobbyUI
extends Control
## Lobby screen. Shows the roster (color, character, ready), forwards Ready/Start/Leave and
## the character choice. No game logic.

const ITEM_SCENE: PackedScene = preload("res://scenes/lobby/player_lobby_item.tscn")
const READY_COLOR: Color = Color(0.45, 0.95, 0.45)
const WAIT_COLOR: Color = Color(1.0, 1.0, 1.0, 0.6)

@onready var _count_label: Label = %CountLabel
@onready var _player_list: VBoxContainer = %PlayerList
@onready var _ready_button: Button = %ReadyButton
@onready var _start_button: Button = %StartButton
@onready var _leave_button: Button = %LeaveButton
@onready var _hint_label: Label = %HintLabel
@onready var _preview: CharacterPreview = %Preview
@onready var _selector: CharacterSelector = %Selector

var _catalog: CharacterCatalog = CharacterCatalog.load_default()


func _ready() -> void:
	_ready_button.toggled.connect(_on_ready_toggled)
	_start_button.pressed.connect(_on_start_pressed)
	_leave_button.pressed.connect(_on_leave_pressed)
	_selector.skin_changed.connect(_on_skin_changed)
	NetworkManager.lobby.roster_changed.connect(_refresh)
	_start_button.visible = multiplayer.is_server()
	_selector.set_index(PlayerPrefs.get_skin())
	_refresh()


func _refresh() -> void:
	if not is_inside_tree():
		return  # leaving the lobby (match starting) while the roster broadcast is still running
	var lobby: LobbyRoster = NetworkManager.lobby
	var roster: Dictionary[int, bool] = lobby.ready_by_peer
	for child: Node in _player_list.get_children():
		child.queue_free()
	var me: int = multiplayer.get_unique_id()
	# Spawn hands out colors in roster order (SpawnManager._lowest_free_color), so the
	# swatch shows the color each player will most likely get.
	var order: int = 0
	var my_color: int = 0
	for peer_id: int in roster.keys():
		var item: Control = ITEM_SCENE.instantiate()
		var label: String = "Oyuncu %d" % peer_id
		if peer_id == 1:
			label += " (Host)"
		if peer_id == me:
			label += " (Sen)"
			my_color = order
		(item.get_node("Row/Swatch") as ColorRect).color = PlayerVisuals.TEAM_COLORS[order % PlayerVisuals.TEAM_COLORS.size()]
		(item.get_node("Row/NameLabel") as Label).text = label
		(item.get_node("Row/SkinLabel") as Label).text = _catalog.get_skin(lobby.skin_of(peer_id)).display_name
		var ready_label := item.get_node("Row/ReadyLabel") as Label
		ready_label.text = "Hazır" if roster[peer_id] else "Bekliyor"
		ready_label.modulate = READY_COLOR if roster[peer_id] else WAIT_COLOR
		_player_list.add_child(item)
		order += 1
	_count_label.text = "Oyuncular: %d / %d (en az %d)" % [roster.size(), LobbyRoster.MAX_PLAYERS, LobbyRoster.MIN_PLAYERS]
	var am_ready: bool = roster.get(me, false)
	_ready_button.set_pressed_no_signal(am_ready)
	_ready_button.text = "Hazırsın (iptal)" if am_ready else "Hazırım"
	_start_button.disabled = not lobby.can_start()
	_hint_label.text = "" if lobby.can_start() else "Başlamak için en az 2 oyuncu ve herkesin hazır olması gerekir."
	if roster.has(me):
		_selector.set_index(lobby.skin_of(me))
	_preview.show_skin(_selector.index, my_color)


func _on_skin_changed(index: int) -> void:
	PlayerPrefs.set_skin(index)
	_preview.show_skin(index, _preview_color())
	NetworkManager.lobby.request_set_skin.rpc_id(1, index)


func _preview_color() -> int:
	var keys: Array[int] = NetworkManager.lobby.ready_by_peer.keys()
	return maxi(keys.find(multiplayer.get_unique_id()), 0)


func _on_ready_toggled(pressed: bool) -> void:
	NetworkManager.lobby.request_set_ready.rpc_id(1, pressed)


func _on_start_pressed() -> void:
	NetworkManager.lobby.request_start_match.rpc_id(1)


func _on_leave_pressed() -> void:
	NetworkManager.close_connection()
	SceneLoader.change_scene_to_file(SceneLoader.MAIN_MENU)
