extends Node

const Session := preload("res://scripts/services/game_manager.gd")
const STATE := Session.GameState

var _failures := 0


func _ready() -> void:
	_test_loading_and_retry()
	_test_pause_finish_and_restart()
	_test_controls_and_return_to_menu()
	if _failures == 0:
		print("UNIT-SESSION: loading, retry, pause, finish, restart and menu passed")
	get_tree().quit(0 if _failures == 0 else 1)


func _session() -> Session:
	var session := Session.new()
	add_child(session)
	var score := ScoreManager.new()
	session.add_child(score)
	score.configure_route(8)
	var timer := TimerService.new()
	session.add_child(timer)
	session.bind_session_services(score, timer)
	return session


func _test_loading_and_retry() -> void:
	var session := _session()
	_expect(not session.finish_game() and not session.complete_loading(true), "MENU rejects finish")
	_expect(session.start_game() and session.state == STATE.LOADING, "Start enters LOADING")
	_expect(
		not session.start_game() and not session.pause_game(), "LOADING rejects start and pause"
	)
	_expect(session.get_elapsed_seconds() == 0.0, "Loading time is excluded")
	_expect(session.complete_loading(false) and session.state == STATE.MENU, "Load failure returns")
	_expect(session.start_game() and session.complete_loading(true), "Retry can load the map")
	_expect(session.state == STATE.PLAYING, "Successful retry enters PLAYING")
	session.free()


func _test_pause_finish_and_restart() -> void:
	var session := _session()
	session.start_game()
	session.complete_loading(true)
	_expect(session.pause_game() and session.state == STATE.PAUSED, "Pause enters PAUSED")
	_expect(
		not session.finish_game() and not session.pause_game(), "PAUSED rejects finish and pause"
	)
	_expect(session.resume_game() and session.state == STATE.PLAYING, "Resume enters PLAYING")
	_expect(session.finish_game() and session.state == STATE.FINISHED, "Finish with 0 out of 8")
	var result := session.results
	_expect(result != null and result.disqualified and result.captured_count == 0, "Early finish")
	_expect(not session.finish_game() and session.results == result, "Finish result is immutable")
	_expect(session.restart_game() and session.state == STATE.LOADING, "Retry enters LOADING")
	_expect(session.results == null and session.get_elapsed_seconds() == 0.0, "Retry clears result")
	session.free()


func _test_controls_and_return_to_menu() -> void:
	var session := _session()
	_expect(session.show_controls() and not session.start_game(), "Controls prevent game start")
	_expect(session.close_controls() and session.start_game(), "Start after closing controls")
	session.complete_loading(true)
	session.pause_game()
	_expect(session.return_to_menu() and session.state == STATE.MENU, "Leave paused attempt")
	_expect(session.results == null and session.get_elapsed_seconds() == 0.0, "No abandoned result")
	session.free()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
