extends CenterContainer
## Показывает меню, HUD и результат дистанции.

@onready var _state_label: Label = %StateLabel
@onready var _start_button: Button = %StartButton
@onready var _loading_error: Label = %LoadingError
@onready var _boundary_hint: Label = %BoundaryHint
@onready var _menu_button: Button = %MenuButton
@onready var _elapsed_time: Label = %ElapsedTime
@onready var _finish_summary: Label = %FinishSummary
@onready var _checkpoint_progress: Label = %CheckpointProgress
@onready var _checkpoint_hint: Label = %CheckpointHint
@onready var _checkpoint_hint_timer: Timer = %CheckpointHintTimer


func _ready() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	_show_state(GameManager.state)


func _process(_delta: float) -> void:
	_update_elapsed_time()


func _on_state_changed(_previous_state: GameManager.GameState, new_state: GameManager.GameState) -> void:
	_show_state(new_state)


func _show_state(state: GameManager.GameState) -> void:
	var is_playing := state == GameManager.GameState.PLAYING
	var is_finished := state == GameManager.GameState.FINISHED
	$Panel.visible = not is_playing
	_state_label.text = "Загрузка карты…" if state == GameManager.GameState.LOADING else ""
	_state_label.visible = state == GameManager.GameState.LOADING
	_start_button.visible = state == GameManager.GameState.MENU or is_finished
	_start_button.text = "Заново" if is_finished else "Играть"
	_boundary_hint.hide()
	_elapsed_time.visible = is_playing
	set_process(is_playing)
	if is_playing:
		_update_elapsed_time()
	_checkpoint_progress.visible = is_playing
	_checkpoint_hint.hide()
	_checkpoint_hint_timer.stop()
	_menu_button.visible = is_finished
	_finish_summary.visible = is_finished
	if is_finished:
		_show_finish_results(GameManager.results)
		_start_button.grab_focus()


func _update_elapsed_time() -> void:
	_elapsed_time.text = TimerService.format_time(GameManager.get_elapsed_seconds())


func _show_finish_results(results: ScoreResults) -> void:
	var lines := PackedStringArray([
		"Итоговое время: %s" % TimerService.format_time(results.elapsed_seconds)
	])
	for index in results.checkpoint_statuses.size():
		var status := "взят" if results.checkpoint_statuses[index] else "не взят"
		lines.append("КП %d — %s" % [index + 1, status])
	_finish_summary.text = "\n".join(lines)


func _on_start_pressed() -> void:
	_loading_error.hide()
	GameManager.start_game()


func show_loading_error() -> void:
	_loading_error.show()


func show_boundary_hint(touching: bool) -> void:
	_boundary_hint.visible = touching and GameManager.state == GameManager.GameState.PLAYING


func show_checkpoint_progress(captured_count: int, total_count: int) -> void:
	_checkpoint_progress.text = "КП: %d / %d" % [captured_count, total_count]
	_checkpoint_hint.hide()
	_checkpoint_hint_timer.stop()


func show_checkpoint_order_hint(_checkpoint_id: int, expected_checkpoint_id: int) -> void:
	_show_checkpoint_hint("Не по порядку. Следующий КП: %d" % expected_checkpoint_id)


func show_finish_locked_hint(expected_checkpoint_id: int) -> void:
	_show_checkpoint_hint("Финиш закрыт. Следующий КП: %d" % expected_checkpoint_id)


func _show_checkpoint_hint(message: String) -> void:
	_checkpoint_hint.text = message
	_checkpoint_hint.show()
	_checkpoint_hint_timer.start()


func _on_menu_pressed() -> void:
	GameManager.return_to_menu()


func _on_exit_pressed() -> void:
	get_tree().quit()
