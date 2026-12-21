class_name PlayerSpin
extends RefCounted
## Server only: spin-in-place bookkeeping of one player (pure math, no nodes).
## Turned angle builds up while turning and leaks away at decay; Player falls when it is too big.

## Turned angle (rad) built up by spinning in place.
var accum: float = 0.0
var last_yaw: float = 0.0
## Last turn direction (+1 / -1), so a spin fall flings the body the way it was turning.
var dir: float = 1.0


## Smoothed signed yaw rate (rad/s), used by spinning throws.
var yaw_rate: float = 0.0


## Called every physics tick with the current yaw. `held`: being carried, so no spin counts.
func update(yaw: float, decay: float, delta: float, held: bool = false) -> void:
	if held:
		reset(yaw)
		yaw_rate = 0.0
		return
	var signed_dyaw: float = angle_difference(last_yaw, yaw)
	var dyaw: float = absf(signed_dyaw)
	if dyaw > 0.001:
		dir = signf(signed_dyaw)
	yaw_rate = lerpf(yaw_rate, signed_dyaw / maxf(delta, 0.0001), 0.35)
	last_yaw = yaw
	accum = maxf(accum + dyaw - decay * delta, 0.0)


## Clears the built-up angle and remembers the yaw to measure from.
func reset(yaw: float = 0.0) -> void:
	accum = 0.0
	last_yaw = yaw


## Seconds the body has been spinning faster than the slip limit.
var _over_time: float = 0.0


## Feet slip when spinning too FAST for a moment (a quick 180 does not count, a real spin does):
## |yaw rate| x (1 + carry factor) above spin_slip_rate for spin_slip_time seconds. Carrying
## someone overhead adds inertia, so the carrier slips at a lower spin rate.
func slipped(yaw_speed: float, carrying: bool, stats: PlayerStats, delta: float) -> bool:
	var momentum: float = yaw_speed * (1.0 + (stats.spin_slip_carry_factor if carrying else 0.0))
	_over_time = _over_time + delta if momentum > stats.spin_slip_rate else 0.0
	if _over_time >= stats.spin_slip_time:
		_over_time = 0.0
		return true
	return false


## 0..1: a quick turn is near 0, really spinning around is 1 (spinning throws).
func build(full_angle: float) -> float:
	return clampf(accum / maxf(full_angle, 0.01), 0.0, 1.0)
