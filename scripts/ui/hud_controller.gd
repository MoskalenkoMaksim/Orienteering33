class_name HUDController
extends CanvasLayer
## Отображает состояние дистанции, полученное от игровых компонентов.

@onready var _compass: CompassWidget = %Compass
@onready var _map_panel: PanelContainer = %MapPanel
@onready var _minimap: MinimapWidget = %Minimap
@onready var _elapsed_time: Label = %ElapsedTime
@onready var _progress: Label = %CheckpointProgress
@onready var _next_checkpoint: Label = %NextCheckpoint
@onready var _checkpoint_hint: Label = %CheckpointHint
@onready var _checkpoint_hint_timer: Timer = %CheckpointHintTimer
@onready var _boundary_hint: Label = %BoundaryHint
@onready var _controls_hint: Label = %ControlsHint
@onready var _controls_hint_timer: Timer = %ControlsHintTimer


func _unhandled_key_input(event: InputEvent) -> void:
	if GameManager.state == GameManager.GameState.PLAYING and event.is_action_pressed(&"toggle_map"):
		_map_panel.visible = not _map_panel.visible
		get_viewport().set_input_as_handled()


func reset_attempt() -> void:
	show_elapsed_time(0)
	_compass.set_heading(Vector2.UP)
	_map_panel.hide()
	_minimap.set_course(Vector2.ZERO, [], Vector2.ZERO)


func show_session_state(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	visible = state == GameManager.GameState.PLAYING
	_clear_checkpoint_hint()
	_boundary_hint.hide()
	_controls_hint.visible = visible
	if visible:
		_controls_hint_timer.start()
	else:
		_controls_hint_timer.stop()


func show_minimap(bounds: Rect2, texture: Texture2D) -> void:
	_minimap.set_terrain(bounds, texture)


func show_course(start: Vector2, checkpoints: Array[Vector2], finish: Vector2) -> void:
	_minimap.set_course(start, checkpoints, finish)


func update_navigation(_map_position: Vector2, view_heading: Vector2) -> void:
	_compass.set_heading(view_heading)


func show_elapsed_time(elapsed_seconds: int) -> void:
	_elapsed_time.text = TimerService.format_time(elapsed_seconds)


func show_checkpoint_progress(captured: int, total: int, expected: int) -> void:
	_progress.text = "КП: %d / %d" % [captured, total]
	_next_checkpoint.text = "Следующий КП: %s" % (str(expected) if expected > 0 else "—")
	_minimap.set_next_checkpoint(expected)
	_clear_checkpoint_hint()


func mark_checkpoint_captured(checkpoint_id: int, _captured_count: int) -> void:
	_minimap.mark_checkpoint_captured(checkpoint_id)


func show_checkpoint_order_hint(_checkpoint_id: int, expected: int) -> void:
	_show_checkpoint_hint("Не по порядку. Следующий КП: %d" % expected)


func show_finish_locked_hint(expected: int) -> void:
	_show_checkpoint_hint("Финиш закрыт. Следующий КП: %d" % expected)


func show_boundary_hint(touching: bool) -> void:
	_boundary_hint.visible = visible and touching


func _show_checkpoint_hint(message: String) -> void:
	_checkpoint_hint.text = message
	_checkpoint_hint.show()
	_checkpoint_hint_timer.start()


func _clear_checkpoint_hint() -> void:
	_checkpoint_hint.hide()
	_checkpoint_hint_timer.stop()
