class_name TimerService
extends Node
## Измеряет длительность игровой сессии монотонными часами.

var _started_at_usec := -1
var _elapsed_usec := 0


func start() -> void:
	if _started_at_usec == -1:
		_started_at_usec = Time.get_ticks_usec()


func stop() -> void:
	if _started_at_usec != -1:
		_elapsed_usec += Time.get_ticks_usec() - _started_at_usec
		_started_at_usec = -1


func reset() -> void:
	_started_at_usec = -1
	_elapsed_usec = 0


func get_elapsed_seconds() -> float:
	var elapsed_usec := _elapsed_usec
	if _started_at_usec != -1:
		elapsed_usec += Time.get_ticks_usec() - _started_at_usec
	return elapsed_usec / 1_000_000.0


static func format_time(elapsed_seconds: float) -> String:
	var seconds := floori(elapsed_seconds)
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
