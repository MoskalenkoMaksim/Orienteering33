extends Node
## Запуск: godot --headless res://tests/timer_service.tscn

var _failures := 0


func _ready() -> void:
	var timer := TimerService.new()
	add_child(timer)
	_expect(timer.get_elapsed_seconds() == 0.0, "Новый таймер равен нулю")

	timer.start()
	OS.delay_msec(20)
	var elapsed_before_duplicate := timer.get_elapsed_seconds()
	_expect(elapsed_before_duplicate > 0.0, "После запуска время идёт")
	timer.start()
	_expect(
		timer.get_elapsed_seconds() >= elapsed_before_duplicate,
		"Повторный запуск сохраняет накопленное время"
	)

	timer.stop()
	var stopped_time := timer.get_elapsed_seconds()
	OS.delay_msec(20)
	timer.stop()
	_expect(
		timer.get_elapsed_seconds() == stopped_time,
		"Остановка фиксирует время, повторная остановка его не меняет"
	)

	timer.start()
	OS.delay_msec(20)
	_expect(timer.get_elapsed_seconds() > stopped_time, "Запуск после остановки продолжает отсчёт")
	timer.reset()
	OS.delay_msec(20)
	_expect(timer.get_elapsed_seconds() == 0.0, "Сброс останавливает таймер и обнуляет время")
	timer.start()
	OS.delay_msec(20)
	timer.stop()
	_expect(timer.get_elapsed_seconds() > 0.0, "После сброса начинается новый отсчёт")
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
