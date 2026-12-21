class_name HudUI
extends CanvasLayer
## In-game HUD. Presentation only: reacts to signals, never changes game state.

@export var match_manager: MatchManager
@export var players_root: Node3D

@onready var _alive_label: Label = %AliveLabel
@onready var _status_label: Label = %StatusLabel
@onready var _local_label: Label = %LocalLabel
@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_bars: PlayerHealthBars = %HealthBars
@onready var _power_box: VBoxContainer = %PowerBox
@onready var _power_label: Label = %PowerLabel
@onready var _power_bar: ProgressBar = %PowerBar
@onready var _bomb_label: Label = %BombLabel
## The local player's power-up state (polled every frame; null until bound).
var _local_power: PlayerPowerUps = null
var _local_player: Player = null


func _ready() -> void:
	_health_bars.players_root = players_root
	match_manager.state_changed.connect(_on_state_changed)
	players_root.child_entered_tree.connect(_on_player_added)
	players_root.child_exiting_tree.connect(_on_player_removed)
	for child: Node in players_root.get_children():
		_on_player_added(child)
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_on_state_changed(match_manager.state)
	_refresh()


func _on_player_added(node: Node) -> void:
	var player := node as Player
	if player != null and not player.alive_changed.is_connected(_on_alive_changed):
		player.alive_changed.connect(_on_alive_changed)
	# child_entered_tree fires before the player's @onready health is set: bind on the next idle frame.
	if player != null:
		_bind_local_player.call_deferred(player)
	_refresh.call_deferred()


func _bind_local_player(player: Player) -> void:
	if not is_instance_valid(player) or not player.is_local_owner():
		return
	_local_power = player.power_ups
	_local_player = player
	if player.health.health_changed.is_connected(_on_local_health_changed):
		return
	player.health.health_changed.connect(_on_local_health_changed)
	_on_local_health_changed(player.health.health, player.health.max_health)


## Filled dots = bombs that can be lit now; empty ones are still out there.
func _update_bombs() -> void:
	var field := get_tree().get_first_node_in_group(&"bomb_field") as BombField
	_bomb_label.visible = field != null and is_instance_valid(_local_player) and _local_player.is_alive
	if _bomb_label.visible:
		var left: int = field.available(_local_player.owner_peer_id)
		_bomb_label.text = "Bomba  " + "●".repeat(left) + "○".repeat(Bomb.tuning.max_per_player - left)


func _process(_delta: float) -> void:
	_update_bombs()
	var data: PowerUpData = _local_power.data() if is_instance_valid(_local_power) else null
	_power_box.visible = data != null
	if data == null:
		return
	_power_label.text = data.display_name
	_power_label.modulate = data.color.lightened(0.25)  # LabelSettings ignore theme colors
	_power_bar.max_value = data.duration
	_power_bar.value = _local_power.time_left
	_power_bar.modulate = data.color


func _on_local_health_changed(health: int, max_health: int) -> void:
	_health_bar.max_value = float(max_health)
	_health_bar.value = float(health)


func _on_player_removed(_node: Node) -> void:
	# The node is still in the tree during this signal; count after it is gone.
	_refresh.call_deferred()


func _on_alive_changed(_alive: bool) -> void:
	_refresh()


func _on_state_changed(new_state: MatchManager.MatchState) -> void:
	match new_state:
		MatchManager.MatchState.LOBBY:
			_status_label.text = "Oyuncular yükleniyor..."
		MatchManager.MatchState.COUNTDOWN:
			_status_label.text = "Hazırlan!"
		MatchManager.MatchState.PLAYING:
			_status_label.text = "Dövüş! Son kalan kazanır"
		MatchManager.MatchState.FINISHED:
			_status_label.text = "Maç bitti"


func _refresh() -> void:
	var total: int = 0
	var alive: int = 0
	var local: Player = null
	for child: Node in players_root.get_children():
		var player := child as Player
		if player == null or player.is_queued_for_deletion() or not player.is_inside_tree():
			continue
		total += 1
		if player.is_alive:
			alive += 1
		if player.is_local_owner():
			local = player
	_alive_label.text = "Hayatta: %d / %d" % [alive, total]
	if local == null:
		_local_label.text = "İzleyici"
	elif local.is_alive:
		_local_label.text = "Sen: Oyuncu %d — hayattasın" % local.owner_peer_id
	else:
		_local_label.text = "Sen: Oyuncu %d — elendin, izliyorsun" % local.owner_peer_id
