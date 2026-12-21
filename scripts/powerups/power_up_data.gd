class_name PowerUpData
extends Resource
## One power-up type. Data only: multipliers and timings, no behaviour. Read by PlayerPowerUps.

@export var id: StringName = &""
@export var display_name: String = ""
@export var color: Color = Color.WHITE
## Seconds until the power-up ends by itself (a shield can also end when it breaks).
@export var duration: float = 12.0
## Relative chance in a surprise crate.
@export var weight: float = 1.0
@export var body_scale: float = 1.0
@export var mass_mult: float = 1.0
@export var speed_mult: float = 1.0
@export var damage_mult: float = 1.0
@export var knockback_mult: float = 1.0
## Multiplies the fist speed needed for MEDIUM and HEAVY hits (below 1 = easier to knock down).
@export var heavy_speed_mult: float = 1.0
@export var throw_mult: float = 1.0
@export var knockback_taken_mult: float = 1.0
@export var shield_hp: int = 0
## Growth shrinks back when the player is knocked down.
@export var lost_on_knockdown: bool = false
