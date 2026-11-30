extends CenterContainer
## Показывает меню и результат дистанции.

@onready var _state_label: Label = %StateLabel
@onready var _start_button: Button = %StartButton
@onready var _loading_error: Label = %LoadingError
@onready var _menu_button: Button = %MenuButton
@onready var _finish_summary: Label = %FinishSummary


func _ready() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	_show_state(GameManager.state)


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
	_menu_button.visible = is_finished
	_finish_summary.visible = is_finished
	if is_finished:
		_show_finish_results(GameManager.results)
		_start_button.grab_focus()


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


func _on_menu_pressed() -> void:
	GameManager.return_to_menu()


func _on_exit_pressed() -> void:
	get_tree().quit()
