extends Node
## Запуск: godot --headless res://tests/timer_service.tscn


class ManualTimer:
	extends TimerService
	var now_usec := 0

	func _now_usec() -> int:
		return now_usec


var _failures := 0


func _ready() -> void:
	var timer := ManualTimer.new()
	add_child(timer)
	_expect(timer.get_elapsed_seconds() == 0.0, "Новый таймер равен нулю")

	timer.start()
	timer.now_usec += 1_250_000
	var elapsed_before_duplicate := timer.get_elapsed_seconds()
	_expect(elapsed_before_duplicate > 0.0, "После запуска время идёт")
	timer.start()
	_expect(
		timer.get_elapsed_seconds() == elapsed_before_duplicate,
		"Повторный запуск сохраняет накопленное время"
	)

	timer.stop()
	var stopped_time := timer.get_elapsed_seconds()
	timer.now_usec += 5_000_000
	timer.stop()
	_expect(
		timer.get_elapsed_seconds() == stopped_time,
		"Остановка фиксирует время, повторная остановка его не меняет"
	)

	timer.start()
	timer.now_usec += 750_000
	_expect(timer.get_elapsed_seconds() == 2.0, "Пауза не входит в накопленное время")
	timer.reset()
	timer.now_usec += 5_000_000
	_expect(timer.get_elapsed_seconds() == 0.0, "Сброс останавливает таймер и обнуляет время")
	timer.start()
	timer.now_usec += 500_000
	timer.stop()
	_expect(timer.get_elapsed_seconds() == 0.5, "После сброса начинается новый отсчёт")
	timer.reset()
	_expect(timer.get_elapsed_seconds() == 0.0, "Сброс очищает и остановленный таймер")

	_expect(TimerService.format_time(0.0) == "00:00", "Нулевое время отображается как 00:00")
	_expect(TimerService.format_time(59.99) == "00:59", "Доли секунды отбрасываются")
	_expect(TimerService.format_time(60.0) == "01:00", "Минута отображается как 01:00")
	_expect(TimerService.format_time(6003.0) == "100:03", "Минуты свыше 99 не обрезаются")

	if _failures == 0:
		print("Ф8: проверки TimerService пройдены.")
	get_tree().quit(0 if _failures == 0 else 1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
