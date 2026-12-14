class_name TimerService
extends Node
## Измеряет длительность игровой сессии монотонными часами.

signal elapsed_second_changed(elapsed_seconds: int)

var _started_at_usec := -1
var _elapsed_usec := 0
var _elapsed_second := 0


func _ready() -> void:
	set_process(_started_at_usec != -1)


func _process(_delta: float) -> void:
	_publish_elapsed_second()


func start() -> void:
	if _started_at_usec == -1:
		_started_at_usec = _now_usec()
		set_process(true)


func stop() -> void:
	if _started_at_usec != -1:
		_elapsed_usec += _now_usec() - _started_at_usec
		_started_at_usec = -1
		set_process(false)
		_publish_elapsed_second()


func reset() -> void:
	_started_at_usec = -1
	_elapsed_usec = 0
	set_process(false)
	_publish_elapsed_second()


func _publish_elapsed_second() -> void:
	var seconds := floori(get_elapsed_seconds())
	if seconds != _elapsed_second:
		_elapsed_second = seconds
		elapsed_second_changed.emit(seconds)


func get_elapsed_seconds() -> float:
	var elapsed_usec := _elapsed_usec
	if _started_at_usec != -1:
		elapsed_usec += _now_usec() - _started_at_usec
	return elapsed_usec / 1_000_000.0


func _now_usec() -> int:
	return Time.get_ticks_usec()


static func format_time(elapsed_seconds: float) -> String:
	var seconds := floori(elapsed_seconds)
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
