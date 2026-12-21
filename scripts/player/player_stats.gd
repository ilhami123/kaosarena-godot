class_name PlayerStats
extends Resource
## All tunable player numbers. Code reads these; never hardcode balance values.

@export_group("Movement")
@export var walk_speed: float = 6.0
@export var sprint_speed: float = 9.5
@export var acceleration: float = 17.0
## Physics (Sprint 04): braking when the stick is released (lower = longer slide).
@export var deceleration: float = 14.0
@export var jump_force: float = 8.0
@export var mass: float = 1.0
@export var gravity_multiplier: float = 2.0
@export var max_fall_speed: float = 50.0
@export_range(0.0, 1.0) var air_control: float = 0.5
@export var turn_speed: float = 12.0
@export var external_damping: float = 6.0
## External push / knockback decay while airborne (lower = longer flight).
@export var external_air_damping: float = 1.5

@export_group("Physics")
## Physics character (Sprint 04): body mass (kg) and floor friction of the body.
@export var body_mass: float = 60.0
@export var body_friction: float = 0.15
## Ground brake (m/s²) when moving faster than wanted (knockback, shoves): low = pushes carry.
@export var push_brake: float = 8.0
## Lean into acceleration: lean (rad-ish) per m/s² and its cap; how hard hits tip the body.
@export var lean_per_accel: float = 0.008
@export var lean_max: float = 0.16
@export var hit_tilt_kick: float = 0.5
## Balance controller: upright gain (1/s) and damping ratio; max turn rate (rad/s).
## Knockout (TASK-045): friction while down, and seconds for the balance to ramp back (get up).
@export var knocked_friction: float = 0.7
@export var knocked_com_height: float = 1.0
## Tip-over spin (rad/s per m/s of push) given at the knockdown.
@export var knockdown_tip: float = 0.7
@export var getup_time: float = 1.0
@export var balance_gain: float = 6.5
## Cancels gravity's tipping torque (rad/s^2 per sin(lean)); see PlayerMovement._balance.
@export var balance_gravity_comp: float = 35.0
@export var balance_damping: float = 0.8
@export var turn_rate_max: float = 21.0

@export_group("Combat")
@export var max_health: int = 1000
@export var punch_damage: int = 8
@export var punch_cooldown: float = 0.35
@export var punch_knockback: float = 8.0
@export var punch_windup: float = 0.08
@export var punch_active: float = 0.1
@export var punch_recovery: float = 0.2
## Physics punch (Sprint 04): damage/knockback from the fist's relative speed at impact (m/s).
@export var punch_min_speed: float = 6.0        # below: no damage (a touch, not a punch)
@export var punch_damage_per_speed: float = 12.0 # damage = (speed - min) * this
@export var punch_knockback_per_speed: float = 0.55 # knockback speed = speed * this
@export var punch_medium_speed: float = 14.0    # >= : MEDIUM reaction
@export var punch_heavy_speed: float = 21.0     # >= : HEAVY (knocks down)
@export var fist_gain: float = 22.0             # fist spring (1/s)
@export var punch_reach: float = 0.95
@export var fist_armed_time: float = 0.2        # a punch deals damage only this long
## Glove path of the hit query during the ACTIVE window (body space, forward -Z, right arm;
## left mirrors X). Measured 2026-11-24 after the longer punch; radius = glove + generous slack
## (players complained of whiffs).
@export var hitbox_from: Vector3 = Vector3(0.52, 0.9, -0.1)
@export var hitbox_to: Vector3 = Vector3(0.0, 0.75, -0.88)
@export var hitbox_radius: float = 0.34
## Upward speed (m/s) added once per hit, before the health multiplier.
@export var knockback_lift: float = 3.0
## Health thresholds (descending) that split the health states of GDD §14.
@export var knockback_health_thresholds: PackedInt32Array = PackedInt32Array([70, 40, 15])
## Knockback multiplier per health state: above 70, 70-40, 40-15, below 15.
@export var knockback_multipliers: PackedFloat32Array = PackedFloat32Array([1.0, 1.3, 1.8, 2.6])
## Below this health (after the hit) hits are MEDIUM: bigger flinch + punch interrupt.
@export var reaction_medium_below: int = 40
## "Shaken too much": this many hits within stagger_window seconds makes the hit HEAVY.
@export var stagger_hits: int = 3
@export var stagger_window: float = 1.5
## Seconds a MEDIUM / HEAVY hit blocks punching (and cancels a punch in progress).
@export var hit_stun_medium: float = 0.25
@export var hit_stun_heavy: float = 0.5
## Knockdown (ragdoll) seconds: HEAVY hits scale between min and max with knockback speed.
@export var knockdown_min: float = 1.6
@export var knockdown_max: float = 2.6
## Knockback speed (m/s) at which the knockdown lasts knockdown_max.
@export var knockdown_full_speed: float = 20.0
## After standing up, this many seconds without a new knockdown (no stun-lock).
## Ground damping of the push while knocked down (low = keeps sliding, no dead stop).
@export var knockdown_damping: float = 2.0
## Strong (HEAVY) hits: knockback and lift multipliers.
@export var strong_knockback_mult: float = 2.2
@export var strong_lift_mult: float = 1.8
## Momentum punch: the attacker's speed toward the target, as a fraction of sprint_speed
## (0..1), adds knockback and damage; at or above momentum_heavy_ratio the hit is HEAVY.
@export var momentum_knockback_bonus: float = 1.0
@export var momentum_damage_bonus: int = 6
@export_range(0.0, 1.0) var momentum_heavy_ratio: float = 0.75
@export var getup_invulnerable: float = 1.0
## Ragdoll throw = hit direction * knockback speed * this, plus ragdoll_lift upward.
@export var ragdoll_impulse_scale: float = 0.45
@export var ragdoll_lift: float = 2.0
## Seconds a player killed by damage stays as a ragdoll before being removed.
@export var death_hide_delay: float = 1.0

@export_group("Spin")
## Spinning in place: turned angle (radians) builds up and leaks away at spin_decay rad/s.
## Above spin_fall_angle the player loses balance and falls (stagger knockdown).
## Spin slip (2026-12-01): feet slip when |yaw rate| x (1 + carry factor) stays above the rate
## (rad/s) for spin_slip_time s. Carrying someone overhead = more angular momentum = slips sooner.
## Roly-poly wobble: spinning faster than wobble_spin_rate (rad/s) builds sway (rad per rad/s
## per s), sudden turns kick it, it decays when calm, circling at wobble_freq (rad/s). Past
## fall_tilt (deg) of body tilt the player falls (planted feet, center of mass too far out).
@export var wobble_spin_rate: float = 6.0
@export var wobble_build: float = 0.08
@export var wobble_turn_kick: float = 0.006
@export var wobble_decay: float = 0.25
@export var wobble_freq: float = 2.0
@export var fall_tilt: float = 45.0
@export var spin_slip_rate: float = 17.0
@export var spin_slip_carry_factor: float = 0.6
@export var spin_slip_time: float = 0.35
@export var spin_fall_angle: float = 12.6  # ~2 full turns
@export var spin_decay: float = 3.5        # rad/s: slow turning never adds up
@export var spin_fall_push: float = 7.0    # m/s fling out of the spin (tangent to the turn)
@export var spin_fall_lift: float = 2.5    # m/s upward on the fling
@export var spin_fall_ragdoll_spin: float = 9.0  # rad/s the falling body keeps turning

@export_group("Grab")
## Grab query: sphere in front of the chest (body space, forward -Z).
@export var grab_reach: float = 0.9
@export var grab_radius: float = 0.45
@export var grab_height: float = 1.0
## E held but nobody in range: keep trying this long after the press, then give up.
@export var grab_attempt_time: float = 0.25
## E pressed: the arms reach out for this long before the hands can close on someone.
@export var grab_reach_time: float = 0.15
## Grabbed: time to lift the body from where it stood to overhead (K-045). A throw pressed
## during the lift happens when the lift is done.
@export var grab_lift_time: float = 0.55
## Where the held player is carried (carrier body space).
@export var hold_offset: Vector3 = Vector3(0.0, 2.2, 0.0)
## Carrying: movement multipliers and extra knockback taken by the carrier.
@export var carry_speed_mult: float = 0.7
@export var carry_turn_mult: float = 0.75
@export var carry_accel_mult: float = 0.7
@export var carry_jump_mult: float = 0.75
@export var carry_knockback_taken_mult: float = 1.3
## Throw (release E): forward base + share of the carrier's velocity + share of the spin's
## tangential speed at the hold point + lift (more when airborne).
## Carry coupling (2026-12-01): spring (1/s) from the held body to the hold point, its damping
## ratio (low = it swings more), how much of the pull sways the carrier, the held body's
## orientation gain, and the carrier tilt (deg) at which its "nailed feet" give way.
@export var carry_com_rise: float = 0.0  # 0: grabbing must not jolt the carrier (K-042)
@export var carry_balance_mult: float = 1.5
@export var carry_spring: float = 9.0
@export var carry_damping: float = 0.45
@export var carry_reaction: float = 0.15
@export var carry_linear_reaction: float = 0.15
@export var carry_max_accel: float = 90.0
@export var carry_turn_gain: float = 8.0
@export var carry_nail_tilt: float = 45.0
@export var throw_base: float = 12.0
@export var throw_velocity_share: float = 1.0
## Arm length (m) of a spinning throw: adds yaw rate x this once the carrier has turned
## throw_spin_full_angle rad (leaks at spin_decay, so a quick turn adds next to nothing).
@export var throw_spin_share: float = 1.0
@export var throw_spin_full_angle: float = 3.1
@export var throw_lift: float = 5.0
@export var throw_jump_bonus: float = 3.0
## Held player's escape (GrabEscape): seconds in the hands before a punch can break the grab,
## damage and shove to the carrier, hop speed off the hands, seconds it cannot be grabbed again.
@export var escape_delay: float = 1.5
@export var escape_damage: int = 60
@export var escape_knockback: float = 4.0
@export var escape_hop: float = 3.0
@export var escape_immunity: float = 1.0
## Horizontal throw speed (m/s) above which the thrown player is knocked down (ragdoll).
@export var throw_knockdown_speed: float = 0.0  # 0 = every throw knocks down (wrestling slam)


## Carry multipliers as Vector4 (x speed, y turn, z accel, w jump) for PlayerMovement.step.
func carry_mult() -> Vector4:
	return Vector4(carry_speed_mult, carry_turn_mult, carry_accel_mult, carry_jump_mult)

## Knockback multiplier for the given current health (GDD §14 health states).
func knockback_multiplier_for(health: int) -> float:
	var state: int = 0
	for threshold: int in knockback_health_thresholds:
		if health < threshold:
			state += 1
	if knockback_multipliers.is_empty():
		return 1.0
	return knockback_multipliers[mini(state, knockback_multipliers.size() - 1)]
