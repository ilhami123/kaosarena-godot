class_name CameraSettings
extends Resource
## Tunables for the shared dynamic camera.

@export_range(10.0, 80.0) var pitch_degrees: float = 40.0
@export var fov_degrees: float = 50.0
@export var min_distance: float = 12.0
@export var max_distance: float = 34.0
## Extra space (meters) kept around the outermost players.
@export var padding: float = 3.0
## Height of a player (feet to head) that must stay in view.
@export var subject_height: float = 1.8
@export var follow_speed: float = 4.0
@export var zoom_speed: float = 3.0
## Screen shake added per hit tier (LIGHT, MEDIUM, HEAVY); trauma is 0..1.
@export var shake_per_tier: Array[float] = [0.3, 0.5, 0.9]
## Extra trauma for a knockdown, a grab and a throw/let-go.
@export var shake_knockdown: float = 0.45
@export var shake_grab: float = 0.15
@export var shake_throw: float = 0.3
@export var shake_bomb: float = 0.7
@export var shake_decay: float = 2.0
@export var shake_max_offset: float = 0.6
@export var shake_max_roll_degrees: float = 3.0
