class_name OrienteeringPlayer
extends CharacterBody3D

signal boundary_contact_changed(touching: bool)
signal navigation_updated(world_position: Vector3, view_forward: Vector3)

@export var walk_speed: float = 4.0
@export var run_speed: float = 7.0

@onready var _camera_controller: Node3D = $CameraController
@onready var _visual: Node3D = $Visual

var _touching_boundary := false


func _process(_delta: float) -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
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
