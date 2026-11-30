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

var _state: GameState = GameState.MENU


func start_game() -> bool:
	if is_starting or (_state != GameState.MENU and _state != GameState.FINISHED):
		return false
	_change_state(GameState.LOADING)
	return true


func complete_loading(success: bool) -> bool:
	if _state != GameState.LOADING:
		return false
	_change_state(GameState.PLAYING if success else GameState.MENU)
	return true


func finish_game() -> bool:
	if _state != GameState.PLAYING:
		return false
	_change_state(GameState.FINISHED)
	return true


func return_to_menu() -> bool:
	if _state != GameState.FINISHED:
		return false
	_change_state(GameState.MENU)
	return true


func _change_state(new_state: GameState) -> void:
	var previous_state := _state
	_state = new_state
	state_changed.emit(previous_state, new_state)
