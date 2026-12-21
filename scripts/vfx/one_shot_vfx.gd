class_name OneShotVfx
extends GPUParticles3D
## Cosmetic one-shot particle burst: emits once on spawn, then frees itself.


func _ready() -> void:
	one_shot = true
	emitting = true
	get_tree().create_timer(lifetime + 0.2).timeout.connect(queue_free)
