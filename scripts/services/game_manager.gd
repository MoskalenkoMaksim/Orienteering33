extends Node
## Управляет состоянием игровой сессии.

signal state_changed(previous_state: GameState, new_state: GameState)

enum GameState { MENU, LOADING, PLAYING, FINISHED }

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
var _score: ScoreManager
var _timer: TimerService
var _results: ScoreResults


func bind_session_services(score: ScoreManager, timer: TimerService) -> void:
	_score = score
	_timer = timer


func get_elapsed_seconds() -> float:
	return _timer.get_elapsed_seconds() if is_instance_valid(_timer) else 0.0


func start_game() -> bool:
	if is_starting or (_state != GameState.MENU and _state != GameState.FINISHED):
		return false
	if not is_instance_valid(_score) or not is_instance_valid(_timer):
		return false
	_timer.reset()
	_results = null
	_change_state(GameState.LOADING)
	return true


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
	if _state != GameState.FINISHED:
		return false
	_timer.reset()
	_results = null
	_change_state(GameState.MENU)
	return true


func _change_state(new_state: GameState) -> void:
	var previous_state := _state
	_state = new_state
	state_changed.emit(previous_state, new_state)
