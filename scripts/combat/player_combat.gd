class_name PlayerCombat
extends Node
## Server-side combat of one player (Sprint 04: physics punch).
##
## Damage pipeline:
##   PlayerInput (owning client) --request_punch RPC--> PlayerCombat.request_punch (server)
##   -> PlayerFists.punch(arm) arms that fist for a short time
##   -> PlayerFists.fist_impact(target, speed, dir) -> _on_fist_impact (damage and tier from speed)
##   -> target PlayerCombat.receive_hit(hit: HitInfo) -> HealthSystem.apply_damage.
## Clients never run any of this; they render replicated state.

signal punch_started(arm: int)
signal hit_landed(target: Node3D, hit: HitInfo)
## Server only: this player was hit (after damage). Knockback listens.
signal hit_received(hit: HitInfo)
## Every peer: this player reacts to a hit (replicated).
signal hit_reacted(tier: int, direction: Vector3)

enum Phase { READY, WIND_UP, ACTIVE, RECOVERY }

## Increments once per punch on the server; replicated (on change). Parity = arm (0 left, 1 right).
var punch_seq: int = 0:
	set = _set_punch_seq
## Server only.
var phase: Phase = Phase.READY
## False when this player must not be hit (dead). Set by the owner.
var is_hittable: bool = true

var _windup: float = 0.08
var _active: float = 0.1
var _recovery: float = 0.2
var _cooldown: float = 0.35
var _phase_time: float = 0.0
var _since_start: float = 0.0
var _body: Player
var _fists: PlayerFists
var _health: HealthSystem
var _stun_medium: float = 0.25
var _stun_heavy: float = 0.5
var _stun_left: float = 0.0

## Replicated reaction data. hit_tier/hit_dir are listed BEFORE hit_seq in the sync config,
## so they are up to date when the hit_seq setter fires.
var hit_tier: int = 0
var hit_dir: Vector3 = Vector3.ZERO
var hit_seq: int = 0:
	set = _set_hit_seq


## Phase durations in seconds. Called once by the owner in _ready.
func setup(windup: float, active: float, recovery: float, cooldown: float) -> void:
	_windup = windup
	_active = active
	_recovery = recovery
	_cooldown = cooldown


## The HealthSystem that takes this player's damage. Called once by the owner in _ready.
func setup_health(health: HealthSystem) -> void:
	_health = health


## The fists of this player. Called once by the owner in _ready (server).
func setup_fists(fists: PlayerFists) -> void:
	_body = get_parent() as Player
	_fists = fists
	_fists.fist_impact.connect(_on_fist_impact)


## Hit reaction timing. Called once by the owner in _ready.
func setup_reactions(stun_medium: float, stun_heavy: float) -> void:
	_stun_medium = stun_medium
	_stun_heavy = stun_heavy


func is_stunned() -> bool:
	return _stun_left > 0.0


func is_punching() -> bool:
	return phase != Phase.READY


## Server entry point for a validated punch request. Ignored while a punch is in progress
## or before the cooldown has passed (no queue, no button mashing). `arm_fists` false: only the
## punch event (a held player's escape punch, GrabEscape). Returns true when a punch started.
func request_punch(arm_fists: bool = true) -> bool:
	if not multiplayer.is_server() or is_punching() or is_stunned():
		return false
	if not is_hittable:  # dead or dying players never punch
		return false
	if punch_seq > 0 and _since_start < _cooldown:
		return false
	phase = Phase.WIND_UP
	_phase_time = 0.0
	_since_start = 0.0
	punch_seq += 1
	if arm_fists:
		_fists.punch((punch_seq - 1) % 2)
	return true


## Server only: abandons a punch in progress (MEDIUM/HEAVY hits, knockdown, death).
func cancel_punch() -> void:
	phase = Phase.READY
	_phase_time = 0.0


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_since_start += delta
	_stun_left = maxf(_stun_left - delta, 0.0)
	if phase == Phase.READY:
		return
	_phase_time += delta
	match phase:
		Phase.WIND_UP:
			if _phase_time >= _windup:
				phase = Phase.ACTIVE
				_phase_time = 0.0
		Phase.ACTIVE:
			if _phase_time >= _active:
				phase = Phase.RECOVERY
				_phase_time = 0.0
		Phase.RECOVERY:
			if _phase_time >= _recovery:
				phase = Phase.READY
				_phase_time = 0.0


## Server only: a fist of this player touched another player. Damage and tier come from the
## relative impact speed (m/s); the target takes the tier as given.
func _on_fist_impact(target: Player, speed: float, dir: Vector3) -> void:
	var s: PlayerStats = _body.stats
	var pu: PlayerPowerUps = _body.power_ups
	var raw: float = (speed - s.punch_min_speed) * s.punch_damage_per_speed * pu.damage_mult()
	var damage: int = maxi(roundi(raw), 1)
	var knock: float = speed * s.punch_knockback_per_speed * pu.knockback_mult()
	var hit := HitInfo.new(_body.owner_peer_id, damage, dir, HitInfo.Tier.LIGHT, knock)
	if speed >= s.punch_heavy_speed * pu.heavy_speed_mult():
		hit.tier = HitInfo.Tier.HEAVY
	elif speed >= s.punch_medium_speed * pu.heavy_speed_mult():
		hit.tier = HitInfo.Tier.MEDIUM
	hit.strong = hit.tier == HitInfo.Tier.HEAVY
	hit.momentum = clampf((speed - s.punch_min_speed) / maxf(s.punch_heavy_speed - s.punch_min_speed, 0.01), 0.0, 1.0)
	target.combat.receive_hit(hit)
	hit_landed.emit(target, hit)


## Server entry point when this player is hit: applies damage, then announces the hit.
func receive_hit(hit: HitInfo) -> void:
	if not multiplayer.is_server() or _health == null or not is_hittable:
		return
	if _body.power_ups.absorb(hit.damage):  # shield: no HP loss, no knockback, no stagger
		_body.last_hit_by = hit.attacker_peer_id
		return
	_health.apply_damage(hit.damage, hit.attacker_peer_id)
	if hit.tier != HitInfo.Tier.LIGHT:
		cancel_punch()
		_stun_left = maxf(_stun_left, _stun_heavy if hit.tier == HitInfo.Tier.HEAVY else _stun_medium)
	hit_tier = hit.tier
	hit_dir = hit.direction
	hit_seq += 1
	hit_received.emit(hit)


## Runs on every peer (server assignment and replication): announces the new punch.
func _set_punch_seq(value: int) -> void:
	if value == punch_seq:
		return
	punch_seq = value
	if value > 0:
		punch_started.emit((value - 1) % 2)


## Every peer (server assignment and replication): play the reaction.
func _set_hit_seq(value: int) -> void:
	if value == hit_seq:
		return
	hit_seq = value
	if value > 0:
		hit_reacted.emit(hit_tier, hit_dir)
