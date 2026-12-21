class_name PlayerRagdoll
extends Node
## Cosmetic physics ragdoll on the model skeleton (presentation only, runs on every peer).
## Builds a PhysicalBoneSimulator3D with one PhysicalBone3D per bone from BONES (model
## geometry), simulates it on start(), keeps the hips near the gameplay capsule, and blends
## back to the animated pose on recover().

## Hips hit the ground hard (speed in m/s) -> dust VFX.
signal hit_ground(position: Vector3, speed: float)

@export var skeleton_path: NodePath
## Physics layer bit of ragdoll bones (layer 3) and what they collide with (world, layer 1).
@export_flags_3d_physics var ragdoll_layer: int = 4
@export_flags_3d_physics var ragdoll_mask: int = 1
@export var bone_mass: float = 2.0
@export var linear_damp: float = 0.3
@export var angular_damp: float = 2.0
## How hard the hips are pulled toward the capsule (horizontal), 1/s.
@export var follow_gain: float = 6.0
## Above this distance (m) from the capsule the hips are pulled vertically too.
@export var follow_vertical_slack: float = 1.2
@export var blend_out_time: float = 0.25
## Muscle tone: every limb is pulled toward its rest (standing) pose relative to its parent,
## so the body loses balance instead of collapsing like a sack. Gain in 1/s (0 = limp).
@export var muscle_strength: float = 9.0
@export_range(0.0, 2.0) var muscle_damping_ratio: float = 0.8
## Torso tries to get upright again (gain in 1/s); ramps in after balance_delay seconds,
## so the hit still throws the body first.
@export var balance_strength: float = 28.0
@export var balance_delay: float = 0.2
@export var balance_ramp: float = 0.4
## Stagger (non-lethal knockdown): the hips are held up and sink to this fraction of the
## standing hip height over stagger_drop_time (knees buckle) instead of hitting the floor.
@export_range(0.2, 1.0) var stagger_height_ratio: float = 0.6
@export var stagger_drop_time: float = 0.3
## Gravity on the bones while staggering (lighter = the body hangs on its hips, not limp).
@export var stagger_gravity_scale: float = 0.35
## Bone friction while staggering: low, so planted feet do not anchor the body while the
## gameplay capsule slides away (the "stuck to the floor" look).
@export var stagger_friction: float = 0.05
## Hips follow gain while staggering (1/s). Higher than follow_gain: measured lag 1.1 m at 6,
## ~0.3 m at 14 during a 9 m strong knockback.
@export var stagger_follow_gain: float = 14.0
## After the stumble the body goes down and stays down (with some muscle tone, not a sack)
## until recover(): seconds after start, and muscle strength fraction while lying.
@export var stagger_fall_delay: float = 0.55
@export_range(0.0, 1.0) var down_muscle_scale: float = 0.35
@export var down_friction: float = 0.4
@export var getup_blend_time: float = 0.45
## Knockout: muscle fraction while the body tumbles (some tone, not a sack).
@export_range(0.0, 1.0) var knockout_muscle_scale: float = 0.5
## Hips fall speed (m/s) that counts as a ground hit, and the pause between hit events.
@export var ground_hit_min_speed: float = 1.2
@export var ground_hit_cooldown: float = 0.3
@export var ground_hits_max: int = 2

## Per bone: shape ("sphere" | "capsule"), radius, capsule height, offset along the bone (+Y),
## cone swing / twist limits in degrees. Sizes match kaos_brawler.glb.
const BONES: Dictionary[String, Array] = {
	"Hips": ["sphere", 0.28, 0.0, 0.08, 0.0, 0.0],
	"Spine": ["sphere", 0.3, 0.0, 0.15, 30.0, 20.0],
	"Head": ["sphere", 0.4, 0.0, 0.42, 35.0, 30.0],
	"UpperArm.L": ["capsule", 0.08, 0.3, 0.1, 80.0, 30.0],
	"UpperArm.R": ["capsule", 0.08, 0.3, 0.1, 80.0, 30.0],
	"LowerArm.L": ["capsule", 0.07, 0.24, 0.075, 70.0, 20.0],
	"LowerArm.R": ["capsule", 0.07, 0.24, 0.075, 70.0, 20.0],
	"Hand.L": ["sphere", 0.19, 0.0, 0.1, 40.0, 20.0],
	"Hand.R": ["sphere", 0.19, 0.0, 0.1, 40.0, 20.0],
	"Leg.L": ["capsule", 0.08, 0.34, 0.14, 60.0, 15.0],
	"Leg.R": ["capsule", 0.08, 0.34, 0.14, 60.0, 15.0],
	"Foot.L": ["sphere", 0.13, 0.0, 0.12, 35.0, 10.0],
	"Foot.R": ["sphere", 0.13, 0.0, 0.12, 35.0, 10.0],
}

var _visual: Node3D
var _skeleton: Skeleton3D
var _sim: PhysicalBoneSimulator3D
var _bodies: Dictionary[String, PhysicalBone3D] = {}
var _active: bool = false
var _blend_tween: Tween
var _last_target: Vector3 = Vector3.INF
## bone name -> parent bone name (only bones that have a body).
var _parent_body: Dictionary[String, String] = {}
## bone name -> rest rotation relative to its parent bone.
var _rest_rel: Dictionary[String, Basis] = {}
var _sim_time: float = 0.0
## Limp = lethal collapse (old full ragdoll). Otherwise a stagger with muscle tone.
var _limp: bool = true
## Standing hip-body height above the player's feet (m), from the rest pose.
var _hips_stand_h: float = 0.9
var _prev_target_vel: Vector3 = Vector3.ZERO
## Stagger phase 2: the body has given up and lies on the ground.
var _down: bool = false
var _prev_hips_vy: float = 0.0
var _ground_hit_left: float = 0.0
var _ground_hits: int = 0


func setup() -> void:
	_visual = get_parent() as Node3D
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if _skeleton == null:
		push_error("PlayerRagdoll: skeleton not found")
		return
	_sim = PhysicalBoneSimulator3D.new()
	_sim.name = "RagdollSimulator"
	_skeleton.add_child(_sim)
	for bone_name: String in BONES.keys():
		_add_bone(bone_name, BONES[bone_name])
	for bone_name: String in _bodies.keys():
		var bone: int = _skeleton.find_bone(bone_name)
		var parent: int = _skeleton.get_bone_parent(bone)
		if parent >= 0 and _bodies.has(_skeleton.get_bone_name(parent)):
			_parent_body[bone_name] = _skeleton.get_bone_name(parent)
			_rest_rel[bone_name] = _skeleton.get_bone_rest(bone).basis.orthonormalized()
	var hips_bone: int = _skeleton.find_bone("Hips")
	if hips_bone >= 0:
		var rest: Transform3D = _skeleton.get_bone_global_rest(hips_bone)
		var hips_rest: Vector3 = _skeleton.global_transform * (rest.origin + rest.basis.y.normalized() * float(BONES["Hips"][3]))
		_hips_stand_h = (_visual.global_transform.affine_inverse() * hips_rest).y
	_sim.active = false


func is_active() -> bool:
	return _active


## Starts the ragdoll and throws it with `impulse` (world space, N·s per kg-ish).
## limp = true: lethal full collapse. false: stagger (muscle tone, hips held up, balance).
## spin: yaw rate (rad/s) the whole body is turning with (spin fall).
func start(impulse: Vector3, limp: bool = false, spin: float = 0.0) -> void:
	if _sim == null:
		return
	if _blend_tween != null:
		_blend_tween.kill()
	_sim.active = true
	_sim.influence = 1.0
	_sim.physical_bones_start_simulation()
	_active = true
	_last_target = Vector3.INF
	_sim_time = 0.0
	_prev_hips_vy = 0.0
	_ground_hit_left = 0.0
	_ground_hits = 0
	_limp = limp
	_down = false
	_prev_target_vel = Vector3.ZERO
	for body: PhysicalBone3D in _bodies.values():
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.gravity_scale = 1.0
		body.friction = 1.0 if limp else down_friction
	# Hit the upper body hardest so it tips over in the push direction.
	for bone_name: String in ["Spine", "Head", "Hips"]:
		if _bodies.has(bone_name):
			_bodies[bone_name].apply_central_impulse(impulse * bone_mass * (1.2 if bone_name == "Head" else 1.0))
	if absf(spin) > 0.0 and _bodies.has("Hips"):
		# Rigid yaw spin about the hips: v = w x r for every bone.
		var w := Vector3.UP * spin
		var center: Vector3 = _bodies["Hips"].global_position
		for body: PhysicalBone3D in _bodies.values():
			body.angular_velocity += w
			body.linear_velocity += w.cross(body.global_position - center)


## Blends back to the animated pose, then stops simulating.
func recover() -> void:
	if _sim == null or not _active:
		return
	if _blend_tween != null:
		_blend_tween.kill()
	_blend_tween = create_tween()
	_blend_tween.tween_property(_sim, "influence", 0.0, blend_out_time if _limp else getup_blend_time)
	_blend_tween.tween_callback(_stop)


func _stop() -> void:
	_sim.physical_bones_stop_simulation()
	_sim.active = false
	_sim.influence = 1.0
	_active = false


func _physics_process(delta: float) -> void:
	if not _active or not _bodies.has("Hips"):
		return
	var hips: PhysicalBone3D = _bodies["Hips"]
	# Hips fall stopped abruptly -> the body hit the ground (dust VFX).
	var vy: float = hips.linear_velocity.y
	_ground_hit_left -= delta
	if _prev_hips_vy < -ground_hit_min_speed and vy > _prev_hips_vy * 0.4 \
			and _ground_hit_left <= 0.0 and _ground_hits < ground_hits_max:
		_ground_hit_left = ground_hit_cooldown
		_ground_hits += 1
		hit_ground.emit(hips.global_position, -_prev_hips_vy)
	_prev_hips_vy = vy
	# Stagger: the hips never slam down, so the dust comes when the knees buckle (feet skid).
	if not _limp and _sim_time < stagger_drop_time and _sim_time + delta >= stagger_drop_time 			and _ground_hits < ground_hits_max:
		_ground_hits += 1
		hit_ground.emit(Vector3(hips.global_position.x, _visual.global_position.y, hips.global_position.z), hips.linear_velocity.length())
	_sim_time += delta
	# Knockout (TASK-045): the gameplay body itself tumbles (its balance is off); the ragdoll
	# follows its hips point and keeps some muscle tone, so the fall is physical, not a sack.
	if not _limp:
		RagdollMuscles.apply_muscles(_bodies, _parent_body, _rest_rel, muscle_strength * knockout_muscle_scale, muscle_damping_ratio, delta)
	var target: Vector3 = _visual.global_transform * Vector3(0.0, _hips_stand_h, 0.0)
	# Feed-forward the capsule's own velocity, so a fast-flying capsule does not leave the
	# ragdoll behind (the spring alone lags by speed / gain).
	var target_vel := Vector3.ZERO
	if _last_target != Vector3.INF and delta > 0.0:
		target_vel = (target - _last_target) / delta
	_last_target = target
	if not _limp:
		# Carry the whole body with the tumbling capsule (no trailing metres behind).
		var accel: Vector3 = target_vel - _prev_target_vel
		for body: PhysicalBone3D in _bodies.values():
			body.linear_velocity += accel
	_prev_target_vel = target_vel
	var to_target: Vector3 = target - hips.global_position
	var pull := Vector3(to_target.x, 0.0, to_target.z)
	var vel: Vector3 = hips.linear_velocity
	if _limp:
		target_vel.y = 0.0
		vel.y = 0.0
		if to_target.length() > follow_vertical_slack:
			pull.y = to_target.y
	else:
		pull.y = to_target.y
	var gain: float = follow_gain if _limp else stagger_follow_gain
	hips.linear_velocity += pull * gain * gain * delta - (vel - target_vel) * gain * delta


## Stagger phase 2: stop holding the hips up and balancing; full gravity, weaker muscles.
func _go_down() -> void:
	_down = true
	for body: PhysicalBone3D in _bodies.values():
		body.gravity_scale = 1.0
		body.friction = down_friction


func _add_bone(bone_name: String, spec: Array) -> void:
	var bone: int = _skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var offset: float = spec[3]
	var body := PhysicalBone3D.new()
	body.name = "PB_" + bone_name.replace(".", "_")
	body.bone_name = bone_name
	body.mass = bone_mass
	body.linear_damp = linear_damp
	body.angular_damp = angular_damp
	body.collision_layer = ragdoll_layer
	body.collision_mask = ragdoll_mask
	body.body_offset = Transform3D(Basis.IDENTITY, Vector3(0.0, offset, 0.0))
	# Joint at the bone origin; the cone twist axis (X) is turned onto the bone axis (Y).
	body.joint_offset = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, -offset, 0.0))
	if _skeleton.get_bone_parent(bone) >= 0:
		body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		body.set("joint_constraints/swing_span", float(spec[4]))
		body.set("joint_constraints/twist_span", float(spec[5]))
	else:
		body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
	var shape_node := CollisionShape3D.new()
	if spec[0] == "capsule":
		var capsule := CapsuleShape3D.new()
		capsule.radius = spec[1]
		capsule.height = maxf(spec[2], capsule.radius * 2.0)
		shape_node.shape = capsule
	else:
		var sphere := SphereShape3D.new()
		sphere.radius = spec[1]
		shape_node.shape = sphere
	body.add_child(shape_node)
	_sim.add_child(body)
	_bodies[bone_name] = body
