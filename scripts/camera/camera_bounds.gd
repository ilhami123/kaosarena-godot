class_name CameraBounds
extends Resource
## Circular arena limit for the camera focus point (XZ plane).

@export var center: Vector3 = Vector3.ZERO
@export var radius: float = 12.0


func clamp_point(point: Vector3) -> Vector3:
	var offset := Vector2(point.x - center.x, point.z - center.z)
	if offset.length() > radius:
		offset = offset.normalized() * radius
	return Vector3(center.x + offset.x, point.y, center.z + offset.y)
