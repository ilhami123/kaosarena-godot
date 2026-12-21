extends Node
## Autoload: plays sound effects from the SfxLibrary. Presentation only; never changes gameplay.

const BUS_MASTER: StringName = &"Master"
const LIBRARY_PATH: String = "res://resources/audio/sfx_library.tres"
const POOL_SIZE: int = 16

var library: SfxLibrary
## id -> times played (tests / debug).
var play_counts: Dictionary[StringName, int] = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _stopped: bool = false
var _next: int = 0


func _ready() -> void:
	library = load(LIBRARY_PATH) as SfxLibrary
	for i: int in POOL_SIZE:
		var player := AudioStreamPlayer3D.new()
		player.bus = BUS_MASTER
		add_child(player)
		_pool.append(player)


## Plays sound `id` at a world position (round-robin pool, oldest voice is reused).
## Quitting while a sound plays left its stream "still in use" at exit: stop and release them.
## (The audio server frees playbacks a few frames later: tools call this, then wait, then quit.)
func stop_all() -> void:
	_stopped = true  # no new sounds afterwards (quitting)
	for player: AudioStreamPlayer3D in _pool:
		player.stop()
		player.stream = null


func _exit_tree() -> void:
	stop_all()


func play_3d(id: StringName, position: Vector3) -> void:
	if _stopped:
		return
	var entry: SfxEntry = library.find(id) if library != null else null
	if entry == null or entry.stream == null:
		push_warning("AudioManager: unknown sfx '%s'" % id)
		return
	play_counts[id] = play_counts.get(id, 0) + 1
	var player: AudioStreamPlayer3D = _pool[_next]
	_next = (_next + 1) % _pool.size()
	player.stream = entry.stream
	player.volume_db = entry.volume_db
	player.unit_size = entry.unit_size
	player.max_distance = entry.max_distance
	player.pitch_scale = randf_range(1.0 - entry.pitch_variation, 1.0 + entry.pitch_variation)
	player.global_position = position
	player.play()


func play_count(id: StringName) -> int:
	return play_counts.get(id, 0)
