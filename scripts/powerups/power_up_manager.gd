class_name PowerUpManager
extends Node
## Arena power-up director. Server: while the match is PLAYING it spawns crates on the predefined
## points (never on or near a player), and grants the power-up of a taken crate. Clients only
## receive the crates through the spawner (spawn_function builds them on every peer).

signal crate_taken(player: Player, index: int, was_mystery: bool)  # server

const CRATE_SCENE: String = "res://scenes/powerups/power_up_crate.tscn"
const CRATE_SPACING: float = 1.5
const RETRY_DELAY: float = 1.0

@export var match_manager: MatchManager
@export var points: Node3D
@export var crates_root: Node3D
@export var spawner: MultiplayerSpawner
@export var players_root: Node3D
@export var max_active: int = 4
@export var first_delay: float = 5.0
## Short enough for max_active crates to exist at once (a crate lives 10 s).
@export var interval: float = 3.0
@export var mystery_chance: float = 0.5
@export var player_clearance: float = 2.0

var _timer: float = 0.0
var _running: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	spawner.spawn_function = _make_crate
	match_manager.state_changed.connect(_on_state_changed)


func _process(delta: float) -> void:
	if not _running or not multiplayer.is_server():
		return
	_timer -= delta
	if _timer > 0.0 or active_count() >= max_active:
		return
	var point: Vector3 = _free_point()
	if point == Vector3.INF:
		_timer = RETRY_DELAY
		return
	var shown: int = -1 if _rng.randf() < mystery_chance else PlayerPowerUps.CATALOG.roll(_rng)
	spawn_crate(point, shown)
	_timer = interval


## Server only: a crate at `position`, showing power-up `shown_index` (-1 = surprise).
func spawn_crate(position: Vector3, shown_index: int) -> PowerUpCrate:
	return spawner.spawn([position, shown_index]) as PowerUpCrate


## Crates on the arena that nobody has taken yet.
func active_count() -> int:
	var n: int = 0
	for c: Node in crates_root.get_children():
		if c is PowerUpCrate and not (c as PowerUpCrate).is_taken:
			n += 1
	return n


## Every peer: the spawner's factory. Data = [position: Vector3, shown_index: int].
func _make_crate(data: Variant) -> Node:
	var args: Array = data
	var pos: Vector3 = args[0]
	var crate := (load(CRATE_SCENE) as PackedScene).instantiate() as PowerUpCrate
	crate.position = pos
	crate.shown_index = args[1]
	crate.taken.connect(_on_crate_taken.bind(crate))
	return crate


func _on_crate_taken(player: Player, crate: PowerUpCrate) -> void:
	if not multiplayer.is_server():
		return
	var was_mystery: bool = crate.shown_index < 0
	var index: int = PlayerPowerUps.CATALOG.roll(_rng) if was_mystery else crate.shown_index
	player.power_ups.grant(index)
	crate_taken.emit(player, index, was_mystery)
	crate.queue_free()


func _on_state_changed(state: MatchManager.MatchState) -> void:
	if not multiplayer.is_server():
		return
	if state == MatchManager.MatchState.PLAYING:
		_running = true
		_timer = first_delay
	elif state == MatchManager.MatchState.FINISHED:
		_running = false
		for c: Node in crates_root.get_children():
			c.queue_free()


## A predefined point with no player within player_clearance and no crate next to it, or INF.
func _free_point() -> Vector3:
	var list: Array[Vector3] = []
	for m: Node in points.get_children():
		if m is Marker3D:
			list.append((m as Marker3D).global_position)
	list.shuffle()
	for pos: Vector3 in list:
		if _is_free(pos):
			return pos
	return Vector3.INF


func _is_free(pos: Vector3) -> bool:
	for p: Node in players_root.get_children():
		if p is Player and _flat_distance(p.global_position, pos) < player_clearance:
			return false
	for c: Node in crates_root.get_children():
		if c is PowerUpCrate and _flat_distance(c.global_position, pos) < CRATE_SPACING:
			return false
	return true


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
