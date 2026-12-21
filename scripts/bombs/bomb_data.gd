class_name BombData
extends Resource
## Tuning values of the hand bomb (one shared resource, also edited by the F1 panel).

@export_group("Rules")
## Seconds from taking the bomb in the hand to the explosion, wherever it is by then.
@export var fuse_time: float = 4.0
## Live bombs one player may have at once (in the hand or on the arena).
@export var max_per_player: int = 3
## Seconds between a throw and lighting the next bomb.
@export var relight_delay: float = 0.4
@export_group("Throw")
@export var throw_base: float = 5.0
@export var throw_lift: float = 3.0
@export var throw_velocity_share: float = 0.2
@export var throw_spin_share: float = 0.5
@export var hold_height: float = 2.3
## E picks up a loose bomb this close (m, flat) in front of the player.
@export var pick_range: float = 1.6
@export_group("Ball")
@export var ball_radius: float = 0.44  # about a character's head (K-053)
@export var bounce: float = 0.35
@export var friction: float = 0.7
@export var linear_damp: float = 0.0
@export var angular_damp: float = 0.0
## Share of the speed lost per second while rolling. Proportional: it keeps slowing down but never
## stops dead on flat ground.
@export var roll_drag: float = 0.45
## Constant slowing (m/s^2) while touching the ground: friction that brings the ball to a stop.
@export var roll_resist: float = 8.0
## Share of the flat speed kept at each bounce.
@export var bounce_keep: float = 0.6
@export var gravity_scale: float = 1.6
@export_group("Blast")
@export var radius: float = 3.0
## Closer than this counts as a full hit (m, to the middle of the body).
@export var core_radius: float = 1.2
@export var damage_core: float = 250.0
@export var damage_edge: float = 60.0
## Horizontal and upward speed (m/s) given at the core and at the edge.
@export var push_core: float = 13.0
@export var push_edge: float = 5.0
@export var lift_core: float = 7.0
@export var lift_edge: float = 2.5
## Blast strength (0..1) from which the player is knocked down.
@export var knockdown_strength: float = 0.3
## Speed (m/s) other loose bombs get at the core.
@export var bomb_push: float = 9.0


## 1 at the core, 0 at the rim, -1 outside.
func strength_at(distance: float) -> float:
	if distance > radius:
		return -1.0
	return 1.0 - clampf((distance - core_radius) / maxf(radius - core_radius, 0.01), 0.0, 1.0)
