extends Node3D

@export var mouse_sensitivity: float = 0.15
@export var min_pitch: float = -65.0
@export var max_pitch: float = 20.0

@onready var _spring_arm: SpringArm3D = $SpringArm3D


func _ready() -> void:
	var player := get_parent() as CharacterBody3D
	_spring_arm.add_excluded_object(player.get_rid())
	GameManager.state_changed.connect(_on_state_changed)
	_set_look_enabled(GameManager.state == GameManager.GameState.PLAYING)


func _exit_tree() -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		rotation.y = wrapf(rotation.y - deg_to_rad(event.screen_relative.x * mouse_sensitivity), -PI, PI)
		_spring_arm.rotation_degrees.x = clampf(
			_spring_arm.rotation_degrees.x - event.screen_relative.y * mouse_sensitivity,
			min_pitch,
			max_pitch
		)


func _on_state_changed(_previous_state: GameManager.GameState, new_state: GameManager.GameState) -> void:
	_set_look_enabled(new_state == GameManager.GameState.PLAYING)


func _set_look_enabled(enabled: bool) -> void:
	set_process_input(enabled)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
