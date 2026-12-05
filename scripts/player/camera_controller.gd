extends Node3D

@export var mouse_sensitivity: float = 0.15
@export var min_pitch: float = -85.0
@export var max_pitch: float = 85.0

var _cursor_released := false

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	_set_look_enabled(GameManager.state == GameManager.GameState.PLAYING)


func _exit_tree() -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_cursor"):
		_cursor_released = not _cursor_released
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _cursor_released else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not _cursor_released:
		rotation.y = wrapf(rotation.y - deg_to_rad(event.screen_relative.x * mouse_sensitivity), -PI, PI)
		_camera.rotation_degrees.x = clampf(
			_camera.rotation_degrees.x - event.screen_relative.y * mouse_sensitivity,
			min_pitch,
			max_pitch
		)


func _on_state_changed(_previous_state: GameManager.GameState, new_state: GameManager.GameState) -> void:
	_set_look_enabled(new_state == GameManager.GameState.PLAYING)


func _set_look_enabled(enabled: bool) -> void:
	_cursor_released = not enabled
	set_process_input(enabled)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
