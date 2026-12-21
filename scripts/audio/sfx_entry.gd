class_name SfxEntry
extends Resource
## One sound effect: stream + playback settings.

@export var id: StringName
@export var stream: AudioStream
@export var volume_db: float = 0.0
## Random pitch in [1 - v, 1 + v].
@export_range(0.0, 0.5) var pitch_variation: float = 0.08
@export var unit_size: float = 6.0
@export var max_distance: float = 40.0
