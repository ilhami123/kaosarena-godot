class_name PlayerAudio
extends Node
## Combat sounds of one player, driven by replicated events (runs on every peer).

const HIT_SOUNDS: Array[StringName] = [&"hit_light", &"hit_medium", &"hit_heavy"]

var _player: Player
var _last_shield: int = 0
## Set by a shield break: the power-up end that follows it must stay silent (the break sound plays).
var _breaking: bool = false


func setup(player: Player) -> void:
	_player = player
	player.combat.punch_started.connect(_on_punch_started)
	player.combat.hit_reacted.connect(_on_hit_reacted)
	player.knocked_down.connect(_play.bind(&"knockdown"))
	player.got_up.connect(_on_got_up)
	player.grab.holding_changed.connect(_on_holding_changed)
	player.bombs.holding_changed.connect(_on_holding_changed)
	player.power_ups.picked_up.connect(_on_power_picked_up)
	player.power_ups.power_up_changed.connect(_on_power_up_changed)
	player.power_ups.shield_changed.connect(_on_shield_changed)
	player.power_ups.shield_broken.connect(_on_shield_broken)


## Every peer: grabbing someone = hands slap on; letting go (throw or fall) = heavy whoosh.
func _on_holding_changed(holding: bool) -> void:
	_play(&"grab" if holding else &"throw")


## Every peer (from the ragdoll): the body slams into the ground.
func on_ground_hit(_position: Vector3, _speed: float) -> void:
	_play(&"body_thud")


func _on_punch_started(_arm: int) -> void:
	_play(&"punch_swing")


func _on_hit_reacted(tier: int, _direction: Vector3) -> void:
	_play(HIT_SOUNDS[clampi(tier, 0, HIT_SOUNDS.size() - 1)])


func _on_got_up() -> void:
	if _player.is_alive:
		_play(&"recovery")


func _play(id: StringName) -> void:
	if not is_inside_tree():
		return  # the player is being removed (a grab ends as it leaves)
	# Looked up by path: the autoload global is not visible to scripts compiled before
	# autoloads exist (headless -s tools), and the player must still work there.
	var manager: Node = get_node_or_null(^"/root/AudioManager")
	if manager != null:
		manager.call(&"play_3d", id, _player.global_position + Vector3.UP)


## Every peer: a power-up was taken (the crate is gone).
func _on_power_picked_up(_data: PowerUpData) -> void:
	_play(&"power_pickup")


## Every peer: power-up ended (null). Deferred, so a break in the same network update is known.
func _on_power_up_changed(data: PowerUpData) -> void:
	if data == null:
		_end_sound.call_deferred()


func _end_sound() -> void:
	if _breaking:
		_breaking = false
		return
	if _player.is_alive:  # an elimination ends the power-up silently
		_play(&"power_end")


## Every peer: a hit was absorbed (the shield dropped but still holds). A break is not a hit.
func _on_shield_changed(shield: int, _max_shield: int) -> void:
	if shield > 0 and shield < _last_shield:
		_play(&"shield_hit")
	_last_shield = shield


func _on_shield_broken() -> void:
	_breaking = true
	_play(&"shield_break")
