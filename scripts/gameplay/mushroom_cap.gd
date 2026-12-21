class_name MushroomCap
extends StaticBody3D
## Builds the cap collision as a dome surface matching the visual SphereMesh (radius/height).
## History (2026-11-17): create_trimesh_shape() snagged players at the dome center — the
## SphereMesh pole produces degenerate (zero-area) triangles. create_convex_shape() fixed the
## snag but made physics ~20-60 ms/frame. This hand-built surface has no degenerate triangles
## (single center vertex + triangle fan + ring quads) and costs about the same as a small trimesh.

@export var cap_mesh: MeshInstance3D
## Rings from center to rim and segments around the dome (collision resolution only).
@export var rings: int = 8
@export var segments: int = 32


func _ready() -> void:
	var src := cap_mesh.mesh as SphereMesh
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(_dome_faces(src.radius, src.height))
	var shape := CollisionShape3D.new()
	shape.name = "CapCollision"
	shape.shape = concave
	add_child(shape)


## Ellipsoidal dome y = height * sqrt(1 - (r / radius)^2), sampled on a polar grid.
func _dome_faces(radius: float, height: float) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var center := Vector3(0.0, height, 0.0)
	for ring: int in rings:
		var r0: float = radius * float(ring) / float(rings)
		var r1: float = radius * float(ring + 1) / float(rings)
		for seg: int in segments:
			var a0: float = TAU * float(seg) / float(segments)
			var a1: float = TAU * float(seg + 1) / float(segments)
			var p01: Vector3 = _dome_point(r1, a0, radius, height)
			var p11: Vector3 = _dome_point(r1, a1, radius, height)
			# Winding gives UP-facing normals: Jolt ray queries (ground probe) only hit front
			# faces of a concave shape, even with backface_collision on (found 2026-12-01).
			if ring == 0:
				faces.append_array([center, p01, p11])
				continue
			var p00: Vector3 = _dome_point(r0, a0, radius, height)
			var p10: Vector3 = _dome_point(r0, a1, radius, height)
			faces.append_array([p00, p11, p10, p00, p01, p11])
	return faces


func _dome_point(r: float, angle: float, radius: float, height: float) -> Vector3:
	var y: float = height * sqrt(maxf(0.0, 1.0 - (r * r) / (radius * radius)))
	return Vector3(cos(angle) * r, y, sin(angle) * r)
