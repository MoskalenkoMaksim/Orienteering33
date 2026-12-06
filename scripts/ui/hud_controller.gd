class_name HUDController
extends CanvasLayer
## Отображает состояние дистанции, полученное от игровых компонентов.

const MIN_MAP_ZOOM_LEVEL := 0
const MAX_MAP_ZOOM_LEVEL := 6
const MAP_ZOOM_STEP := 1.2
const MAP_PAN_STEP := 0.08

var _map_zoom_level := MIN_MAP_ZOOM_LEVEL
var _map_offset := Vector2.ZERO

@onready var _layout: Control = $Layout
@onready var _status: PanelContainer = $Layout/Status
@onready var _compass: CompassWidget = %Compass
@onready var _map_panel: PanelContainer = %MapPanel
@onready var _map_content: HBoxContainer = %MapContent
@onready var _map_sheet: VBoxContainer = %Sheet
@onready var _map_legend: VBoxContainer = %Legend
@onready var _course_legend: RichTextLabel = %CourseLegend
@onready var _map_viewport: Control = %MapViewport
@onready var _minimap: MinimapWidget = %Minimap
@onready var _elapsed_time: Label = %ElapsedTime
@onready var _progress: Label = %CheckpointProgress
@onready var _next_checkpoint: Label = %NextCheckpoint
@onready var _checkpoint_hint: Label = %CheckpointHint
@onready var _checkpoint_hint_timer: Timer = %CheckpointHintTimer
@onready var _boundary_hint: Label = %BoundaryHint
@onready var _controls_hint: Label = %ControlsHint
@onready var _controls_hint_timer: Timer = %ControlsHintTimer
@onready var _pause_overlay: Control = %PauseOverlay
@onready var _resume_button: Button = %ResumeButton


func _ready() -> void:
	_layout.resized.connect(_layout_map)
	_status.resized.connect(_layout_map)
	_map_viewport.resized.connect(_update_map_view)
	_resume_button.pressed.connect(GameManager.resume_game)
	%RestartButton.pressed.connect(GameManager.restart_game)
	%MenuButton.pressed.connect(GameManager.return_to_menu)
	_layout_map()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	match GameManager.state:
		GameManager.GameState.PLAYING:
			GameManager.pause_game()
		GameManager.GameState.PAUSED:
			GameManager.resume_game()
		_:
			return
	get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if GameManager.state == GameManager.GameState.PLAYING and event.is_action_pressed(&"toggle_map"):
		_map_panel.visible = not _map_panel.visible
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _map_panel.is_visible_in_tree() or GameManager.state != GameManager.GameState.PLAYING:
		return

	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_change_map_zoom(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				_change_map_zoom(-1)
			_:
				return
	elif event.is_action_pressed(&"ui_left", true):
		_map_offset.x -= MAP_PAN_STEP
	elif event.is_action_pressed(&"ui_right", true):
		_map_offset.x += MAP_PAN_STEP
	elif event.is_action_pressed(&"ui_up", true):
		_map_offset.y -= MAP_PAN_STEP
	elif event.is_action_pressed(&"ui_down", true):
		_map_offset.y += MAP_PAN_STEP
	else:
		return

	_update_map_view()
	get_viewport().set_input_as_handled()


func _change_map_zoom(step: int) -> void:
	_map_zoom_level = clampi(_map_zoom_level + step, MIN_MAP_ZOOM_LEVEL, MAX_MAP_ZOOM_LEVEL)


func _layout_map() -> void:
	var panel_minimum := _map_panel.get_combined_minimum_size()
	var panel_chrome := _map_panel.get_theme_stylebox(&"panel").get_minimum_size()
	var legend_width := _map_legend.get_combined_minimum_size().x + _map_content.get_theme_constant(&"separation")
	var sheet_chrome := _map_sheet.get_combined_minimum_size().y + panel_chrome.y
	var available := _layout.size - Vector2(panel_chrome.x + legend_width * 2.0, sheet_chrome)
	# Оставляем место для таймера слева от карты или над ней.
	var status_edge := _status.get_rect().end + Vector2(12.0, 12.0)
	var side_below := minf(available.x - 32.0, available.y - status_edge.y * 2.0)
	var side_beside := minf(available.x - status_edge.x * 2.0, available.y - 32.0)
	var side := floorf(maxf(0.0, maxf(side_below, side_beside)))
	_map_panel.size = Vector2(side + panel_chrome.x + legend_width, side + sheet_chrome).max(panel_minimum)
	_map_panel.position = (_layout.size - _map_panel.size + Vector2(legend_width, 0.0)) * 0.5


func _update_map_view() -> void:
	var view_size := _map_viewport.size
	var zoom := pow(MAP_ZOOM_STEP, _map_zoom_level)
	var max_offset := (zoom - 1.0) * 0.5
	_map_offset = _map_offset.clamp(Vector2.ONE * -max_offset, Vector2.ONE * max_offset)
	_minimap.size = view_size
	_minimap.scale = Vector2.ONE * zoom
	_minimap.position = -view_size * (Vector2.ONE * max_offset + _map_offset)


func reset_attempt() -> void:
	show_elapsed_time(0)
	update_navigation(Vector2.ZERO, Vector2.UP)
	_map_panel.hide()
	_map_zoom_level = MIN_MAP_ZOOM_LEVEL
	_map_offset = Vector2.ZERO
	_update_map_view()
	show_course(Vector2.ZERO, [], Vector2.ZERO)


func show_session_state(previous: GameManager.GameState, state: GameManager.GameState) -> void:
	var paused := state == GameManager.GameState.PAUSED
	visible = state == GameManager.GameState.PLAYING or paused
	_pause_overlay.visible = paused
	_checkpoint_hint_timer.paused = paused
	_controls_hint_timer.paused = paused
	if paused:
		_resume_button.grab_focus()
		return
	if previous == GameManager.GameState.PAUSED and state == GameManager.GameState.PLAYING:
		return
	_clear_checkpoint_hint()
	_boundary_hint.hide()
	_controls_hint.visible = visible
	if visible:
		_controls_hint_timer.start()
	else:
		_map_panel.hide()
		_controls_hint_timer.stop()


func show_minimap(bounds: Rect2, texture: Texture2D) -> void:
	_minimap.set_terrain(bounds, texture)


func show_course(start: Vector2, checkpoints: Array[MapConfig.CheckpointSite], finish: Vector2) -> void:
	_minimap.set_course(start, checkpoints, finish)
	var rows := PackedStringArray()
	for index in checkpoints.size():
		var site := checkpoints[index]
		rows.append("%d · %d · %s" % [index + 1, site.code, site.description])
	_course_legend.text = "\n".join(rows)
	_course_legend.scroll_to_line(0)


func update_navigation(_map_position: Vector2, view_heading: Vector2) -> void:
	_compass.set_heading(view_heading)
	_minimap.set_north(CompassWidget.north_in_view(view_heading))


func show_elapsed_time(elapsed_seconds: int) -> void:
	_elapsed_time.text = TimerService.format_time(elapsed_seconds)


func show_checkpoint_progress(captured: int, total: int, expected: int) -> void:
	_progress.text = "КП: %d / %d" % [captured, total]
	if total > 0 and captured == total:
		_next_checkpoint.text = "К финишу"
	else:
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
