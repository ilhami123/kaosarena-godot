class_name Player
extends RigidBody3D
## Root player coordinator. Server (peer 1) is authority; owner_peer_id routes input.
## Physics body (Sprint 04): the server simulates it; clients keep it kinematic and show it.

signal alive_changed(alive: bool)
signal knocked_down
signal got_up
## Server only: emitted once when the player is removed from play (fall or HP 0).
signal eliminated(peer_id: int)

@export var stats: PlayerStats

## Peer that controls this player, taken from the node name set by the spawner.
var owner_peer_id: int = 0
var is_alive: bool = true:
	set = _set_is_alive
## `velocity` = linear velocity; assigning `external_velocity` adds a horizontal push.
var velocity: Vector3:
	get:
		return linear_velocity
	set(value):
		linear_velocity = value
var external_velocity: Vector3:
	get:
		return Vector3.ZERO
	set(value):
		linear_velocity += Vector3(value.x, 0.0, value.z)
## Balance controller on/off (off = the body tumbles freely) and its 0..1 strength.
var balance_enabled: bool = true
var balance_weight: float = 1.0
## Server only. MatchManager locks this during the countdown.
var controls_enabled: bool = true
## Extra knockback taken multiplier (power-ups have their own). Server only.
var knockback_taken_multiplier: float = 1.0
## Replicated knockdown state (listed BEFORE knockdown_seq in the sync config).
var knockdown_impulse: Vector3 = Vector3.ZERO
## Yaw spin (rad/s) given to the ragdoll on a knockdown (spin fall); also listed BEFORE knockdown_seq.
var knockdown_spin: float = 0.0
var knockdown_seq: int = 0:
	set = _set_knockdown_seq
var is_knocked_down: bool = false:
	set = _set_is_knocked_down

var _knockdown_left: float = 0.0
var _getup_protect_left: float = 0.0
## Server only: spin-in-place bookkeeping (see PlayerSpin).
var _spin: PlayerSpin = PlayerSpin.new()
var _dying: bool = false
## Server only: peer id of the last player who hit this one (future scoring). 0 = nobody.
var last_hit_by: int = 0
## Index into PlayerVisuals.team_colors (set at spawn).
var color_index: int = 0
var skin_index: int = 0  ## CharacterCatalog index (set at spawn, replicated on spawn). Cosmetic.
## Server: linear velocity at the frame start (fist contact speed).
var prev_velocity: Vector3 = Vector3.ZERO
## Server: smoothed yaw rate (rad/s, signed), for spinning throws.
var yaw_rate: float:
	get:
		return _spin.yaw_rate

@onready var _input: PlayerInput = $PlayerInput
@onready var _movement: PlayerMovement = $PlayerMovement
@onready var _visuals: PlayerVisuals = $VisualRoot
@onready var _model: Node3D = $VisualRoot/Model
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _local_marker: Label3D = $VisualRoot/LocalMarker
@onready var health: HealthSystem = $HealthSystem
@onready var combat: PlayerCombat = $PlayerCombat
@onready var fists: PlayerFists = $PlayerFists
@onready var _animation: PlayerAnimation = $VisualRoot/PlayerAnimation
@onready var _locomotion: PlayerLocomotion = $VisualRoot/PlayerLocomotion
@onready var _ragdoll: PlayerRagdoll = $VisualRoot/PlayerRagdoll
@onready var _audio: PlayerAudio = $PlayerAudio
@onready var _vfx: PlayerVfx = $PlayerVfx
@onready var _power_vfx: PlayerPowerUpVfx = $VisualRoot/PowerUpVfx
@onready var grab: PlayerGrab = $PlayerGrab
@onready var power_ups: PlayerPowerUps = $PlayerPowerUps
@onready var bombs: PlayerBombs = $PlayerBombs

func _enter_tree() -> void:
	add_to_group(&"players")
	owner_peer_id = String(name).to_int()
	set_multiplayer_authority(1)
	$PlayerInput.set_multiplayer_authority(owner_peer_id if owner_peer_id != 0 else 1)
	# Inputs matter only to the server: do not relay one player's input to other clients.
	var input_sync: MultiplayerSynchronizer = $PlayerInput/InputSynchronizer
	input_sync.public_visibility = false
	input_sync.set_visibility_for(1, true)

## Stops sending this player's input to the server (match over). Called on every peer.
func stop_input_sync() -> void:
	($PlayerInput/InputSynchronizer as MultiplayerSynchronizer).set_visibility_for(1, false)

func _ready() -> void:
	_model = _visuals.apply_skin(skin_index, [_locomotion, _animation, _ragdoll, _power_vfx])
	PlayerReactions.configure_body(self)
	_movement.set_facing(rotation.y)
	health.setup(stats.max_health)
	combat.setup(stats.punch_windup, stats.punch_active, stats.punch_recovery, stats.punch_cooldown)
	combat.setup_health(health)
	fists.setup(self)
	combat.setup_fists(fists)
	_spin.reset(rotation.y)
	grab.setup(self)
	power_ups.setup(self)
	grab.reach_started.connect(func() -> void: _animation.play_reach(stats.grab_reach_time + stats.grab_attempt_time))
	grab.holding_changed.connect(func(holding: bool) -> void: _animation.set_holding(holding, grab.held_visual(), stats.grab_lift_time))
	grab.held_changed.connect(_animation.set_held)
	bombs.setup(self)
	bombs.holding_changed.connect(_on_bomb_holding)
	combat.setup_reactions(stats.hit_stun_medium, stats.hit_stun_heavy)
	combat.hit_reacted.connect(_animation.play_hit)
	health.died.connect(_on_died)
	combat.hit_received.connect(func(hit: HitInfo) -> void: PlayerReactions.on_hit_received(self, hit))
	_locomotion.setup(stats.sprint_speed)
	_animation.setup(stats.punch_windup, stats.punch_active, stats.punch_recovery)
	_ragdoll.setup()
	combat.punch_started.connect(_animation.play_punch)
	_visuals.setup(self)
	_visuals.apply_team_color(color_index)
	_input.owner_peer_id = owner_peer_id
	_apply_alive_state()
	_local_marker.visible = is_local_owner()
	_audio.setup(self)
	_ragdoll.hit_ground.connect(_audio.on_ground_hit)
	_vfx.setup(self, _ragdoll)
	_power_vfx.setup(self)

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	prev_velocity = linear_velocity
	if not is_alive:
		return
	_getup_protect_left = maxf(_getup_protect_left - delta, 0.0)
	_spin.update(rotation.y, stats.spin_decay, delta, grab.is_held())
	if _spin.slipped(absf(angular_velocity.y), grab.is_holding(), stats, delta) and not is_knocked_down and _getup_protect_left <= 0.0:
		PlayerReactions.spin_fall(self)  # spinning too fast for too long: the feet slip out
	var can_act: bool = controls_enabled and not is_knocked_down and not _dying and not grab.is_held()
	var grab_pressed: bool = bombs.server_step(_input.consume_bomb(), _input.consume_grab_press(), can_act, delta)
	grab.server_step(grab_pressed, can_act, delta)
	if is_knocked_down:
		_spin.accum = 0.0
		_input.consume_jump()
		_input.consume_punch()
		_knockdown_left -= delta
		if _knockdown_left <= 0.0 and not _dying:
			is_knocked_down = false
			_getup_protect_left = stats.getup_invulnerable
			PlayerReactions.set_knocked_physics(self, false)  # balance ramps back: it stands up
		_step(Vector2.ZERO, false, false, delta, stats.knockdown_damping)
		grab.carry_tick()
		return
	var wants_punch: bool = _input.consume_punch() and not _dying and not grab.is_busy()
	if not controls_enabled:
		_input.consume_jump()
		_step(Vector2.ZERO, false, false, delta)
		grab.carry_tick()
		return
	# Never trust client input: reject NaN/inf and clamp length to 1 (anti speed hack).
	var move: Vector2 = _input.move_vector
	if not move.is_finite():
		move = Vector2.ZERO
	if wants_punch and not grab.escape.punch():
		combat.request_punch()
	_step(move.limit_length(1.0), _input.is_sprinting, _input.consume_jump(), delta)
	grab.carry_tick()

## Server only. A held player is placed by its carrier (carry_tick), not by its own input.
func _step(move: Vector2, sprint: bool, jump: bool, delta: float, damping: float = -1.0) -> void:
	if grab.is_held():
		return
	var mult: Vector4 = stats.carry_mult() if grab.is_holding() else Vector4.ONE
	mult.x *= power_ups.speed_mult()
	_movement.step(self, move, sprint, jump, delta, damping, mult)

## Kept for compatibility (physics needs no movement reset).
func reset_movement() -> void:
	_movement.reset()

func is_on_floor() -> bool:
	return _movement.is_on_floor()

## Server only: a carried player is frozen and moved with its carrier (one rigid body).
func set_carried(carried: bool) -> void:
	if multiplayer.is_server():
		balance_enabled = not carried
		freeze = carried

func set_shape_enabled(enabled: bool) -> void:
	_collision.set_deferred(&"disabled", not enabled)

## Every peer: held -> visuals locked to the carrier's; released -> back to normal.
func on_held_presentation(held: bool, carrier: Player) -> void:
	_locomotion.carried = held
	if held and carrier != null:
		_visuals.attach(carrier._visuals, carrier.grab.carry_offset, stats.grab_lift_time)
	else:
		_visuals.detach()

## Server only. Adds an outside horizontal push.
func apply_push(push: Vector3) -> void:
	if multiplayer.is_server():
		linear_velocity += Vector3(push.x, 0.0, push.z)

## Every peer: arms up; the "SEN" label makes room for the bomb and its seconds.
func _on_bomb_holding(holding: bool) -> void:
	_animation.set_holding(holding, null, 0.0)
	_local_marker.visible = is_alive and is_local_owner() and not holding

func is_ragdoll_active() -> bool:
	return _ragdoll != null and _ragdoll.is_active()

func is_local_owner() -> bool:
	return owner_peer_id != 0 and multiplayer.get_unique_id() == owner_peer_id

## Server only: mass = own body x power-up mass, plus the carried player's (grab merges them).
func refresh_mass() -> void:
	if not multiplayer.is_server():
		return
	var m: float = stats.body_mass * power_ups.mass_mult()
	if grab.is_holding() and is_instance_valid(grab.holding):
		m += grab.holding.stats.body_mass  # plain: a shield must not weigh the carrier down
	mass = m

## Server only: removes the player from play. Replication of is_alive does the rest on clients.
func eliminate() -> void:
	if not multiplayer.is_server() or not is_alive:
		return
	velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	set_deferred(&"freeze", true)  # out of play: stop simulating
	grab.release(Vector3.ZERO)
	if grab.holder != null and is_instance_valid(grab.holder):
		grab.holder.grab.release(Vector3.ZERO)
	combat.cancel_punch()
	_input.consume_punch()
	power_ups.clear()
	bombs.drop()
	is_alive = false  # set first: the got_up sound checks it
	is_knocked_down = false  # stops the (now hidden) ragdoll on every peer
	eliminated.emit(owner_peer_id)

## Server: health reached 0 -> same elimination path as falling into the Death Volume.
func _on_died(_source_peer_id: int) -> void:
	_dying = true
	combat.is_hittable = false
	combat.cancel_punch()  # a half-finished punch must not land on anyone
	get_tree().create_timer(stats.death_hide_delay).timeout.connect(eliminate)

func throw_knock_down(knock_velocity: Vector3, spin: float) -> void:
	if multiplayer.is_server() and is_alive and not is_knocked_down: _knock_down(knock_velocity, spin)

## Server: start a knockdown; duration grows with the knockback speed.
func _knock_down(knock_velocity: Vector3, spin: float = 0.0) -> void:
	PlayerReactions.knock_down(self, knock_velocity, spin)

## Every peer: a new knockdown started -> normal size again, then throw the ragdoll.
func _set_knockdown_seq(value: int) -> void:
	if value == knockdown_seq:
		return
	knockdown_seq = value
	if value > 0 and is_node_ready():
		_locomotion.snap_scale()  # the ragdoll skeleton must be at normal size
		_ragdoll.start(knockdown_impulse, health.health <= 0, knockdown_spin)  # lethal = limp collapse, else stagger
		knocked_down.emit()

## Every peer: standing up -> blend the ragdoll back to the animated pose.
func _set_is_knocked_down(value: bool) -> void:
	if value == is_knocked_down:
		return
	is_knocked_down = value
	if not value and is_node_ready():
		_ragdoll.recover()
		got_up.emit()

func _set_is_alive(value: bool) -> void:
	if value == is_alive:
		return
	is_alive = value
	if is_node_ready():
		_apply_alive_state()
	alive_changed.emit(value)

## Re-reads tuning values from stats into the components that copied them in _ready
## (DevTuning panel). Health is not reset.
func reapply_stats() -> void:
	combat.setup(stats.punch_windup, stats.punch_active, stats.punch_recovery, stats.punch_cooldown)
	combat.setup_reactions(stats.hit_stun_medium, stats.hit_stun_heavy)
	_locomotion.set_sprint_speed(stats.sprint_speed)
	_animation.setup(stats.punch_windup, stats.punch_active, stats.punch_recovery)
	power_ups.apply_body()  # growth size from the tuning panel

func _apply_alive_state() -> void:
	combat.is_hittable = is_alive
	_model.visible = is_alive
	_local_marker.visible = is_alive and is_local_owner()
	# May run inside a physics callback (body_entered): change the shape deferred.
	_collision.set_deferred(&"disabled", not is_alive)
