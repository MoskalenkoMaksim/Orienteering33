extends Node
## Управляет состоянием игровой сессии.

signal state_changed(previous_state: GameState, new_state: GameState)
signal controls_visibility_changed(visible: bool)

enum GameState { MENU, LOADING, PLAYING, FINISHED, PAUSED }

var state: GameState:
	get:
		return _state

var is_starting: bool:
	get:
		return _state == GameState.LOADING

var results: ScoreResults:
	get:
		return _results

var _state: GameState = GameState.MENU
var _controls_visible := false
var _score: ScoreManager
var _timer: TimerService
var _results: ScoreResults


func bind_session_services(score: ScoreManager, timer: TimerService) -> void:
	_score = score
	_timer = timer


func get_elapsed_seconds() -> float:
	return _timer.get_elapsed_seconds() if is_instance_valid(_timer) else 0.0


func start_game() -> bool:
	if _controls_visible or (_state != GameState.MENU and _state != GameState.FINISHED):
		return false
	return _begin_attempt()


func restart_game() -> bool:
	return (_state == GameState.PAUSED or _state == GameState.FINISHED) and _begin_attempt()


func _begin_attempt() -> bool:
	if not is_instance_valid(_score) or not is_instance_valid(_timer):
		return false
	_timer.reset()
	_score.reset()
	_results = null
	_change_state(GameState.LOADING)
	return true


func pause_game() -> bool:
	if _state != GameState.PLAYING:
		return false
	_timer.stop()
	_change_state(GameState.PAUSED)
	return true


func resume_game() -> bool:
	if _state != GameState.PAUSED:
		return false
	_timer.start()
	_change_state(GameState.PLAYING)
	return true


func show_controls() -> bool:
	if _state != GameState.MENU or _controls_visible:
		return false
	_controls_visible = true
	controls_visibility_changed.emit(true)
	return true


func close_controls() -> bool:
	if not _controls_visible:
		return false
	_controls_visible = false
	controls_visibility_changed.emit(false)
	return true


func quit_game() -> void:
	if _state == GameState.FINISHED or (_state == GameState.MENU and not _controls_visible):
		get_tree().quit()


func complete_loading(success: bool) -> bool:
	if _state != GameState.LOADING:
		return false
	if success:
		_timer.start()
	_change_state(GameState.PLAYING if success else GameState.MENU)
	return true


func finish_game() -> bool:
	if _state != GameState.PLAYING or not _score.can_finish():
		return false
	_timer.stop()
	_results = _score.build_results(_timer.get_elapsed_seconds())
	_change_state(GameState.FINISHED)
	return true


func return_to_menu() -> bool:
	if _state != GameState.PAUSED and _state != GameState.FINISHED:
		return false
	_timer.reset()
	_results = null
	_change_state(GameState.MENU)
	return true


func _change_state(new_state: GameState) -> void:
	var previous_state := _state
	_state = new_state
	state_changed.emit(previous_state, new_state)
