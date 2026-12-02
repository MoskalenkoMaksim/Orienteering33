class_name OrienteeringPlayer
extends CharacterBody3D

signal boundary_contact_changed(touching: bool)
signal navigation_updated(world_position: Vector3, view_forward: Vector3)

@export var walk_speed: float = 4.0
@export var run_speed: float = 7.0

var water_depth_at: Callable

@onready var _camera_controller: Node3D = $CameraController
@onready var _visual: Node3D = $Visual
@onready var _left_arm: Node3D = $Visual/LeftArm
@onready var _right_arm: Node3D = $Visual/RightArm
@onready var _left_leg: Node3D = $Visual/LeftLeg
@onready var _right_leg: Node3D = $Visual/RightLeg

var _touching_boundary := false
var _stride_phase := 0.0


func _process(delta: float) -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		var actual_velocity := get_real_velocity()
		var ground_speed := Vector2(actual_velocity.x, actual_velocity.z).length()
		_stride_phase = fposmod(_stride_phase + ground_speed * 2.45 * delta, TAU)
		var stride := sin(_stride_phase) * minf(ground_speed * 0.11, 0.67)
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, stride, 1.0 - exp(-18.0 * delta))
		_right_leg.rotation.x = -_left_leg.rotation.x
		_left_arm.rotation.x = -_left_leg.rotation.x * 0.61
		_right_arm.rotation.x = -_left_arm.rotation.x
		navigation_updated.emit(global_position, -_camera_controller.global_basis.z)


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING:
		velocity = Vector3.ZERO
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	var movement := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var direction := _camera_controller.global_basis * Vector3(movement.x, 0.0, movement.y)
	var speed := run_speed if Input.is_action_pressed(&"sprint") else walk_speed
	if water_depth_at.is_valid():
		var depth: float = water_depth_at.call(position)
		speed *= lerpf(1.0, 0.62, smoothstep(0.06, 0.85, depth))
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

	if not direction.is_zero_approx():
		_visual.rotation.y = atan2(-direction.x, -direction.z) - global_rotation.y
	move_and_slide()
	var touching := false
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider() as Node
		if collider != null and collider.is_in_group("map_boundary"):
			touching = true
			break
	if touching != _touching_boundary:
		_touching_boundary = touching
		boundary_contact_changed.emit(touching)
