extends Node

const ROUTE_SIZE := 8
const RESULT := ScoreManager.CaptureResult

var _score: ScoreManager
var _captured: Array[Vector2i] = []
var _wrong_order: Array[Vector2i] = []
var _completion_count := 0
var _failures := 0


func _ready() -> void:
	_score = ScoreManager.new()
	add_child(_score)
	_score.checkpoint_captured.connect(
		func(id: int, count: int) -> void: _captured.append(Vector2i(id, count))
	)
	_score.wrong_order.connect(
		func(id: int, expected: int) -> void: _wrong_order.append(Vector2i(id, expected))
	)
	_score.all_checkpoints_captured.connect(func() -> void: _completion_count += 1)

	_test_sequence()
	_test_repeated_visit()
	_test_wrong_order()
	_test_reset()
	_test_invalid_checkpoint_ids()
	_test_partial_results()
	if _failures == 0:
		print(
			"UNIT-SCORE: sequence, repeated visit, wrong order, reset, invalid IDs and results passed"
		)
	get_tree().quit(0 if _failures == 0 else 1)


func _test_sequence() -> void:
	_start_route()
	for id in range(1, ROUTE_SIZE + 1):
		_expect(_score.expected_checkpoint_id == id, "Перед входом ожидается КП %d" % id)
		_expect(_score.try_capture(id) == RESULT.CAPTURED, "КП %d взят по порядку" % id)
		_expect(_score.captured_count == id, "Счёт увеличился на КП %d" % id)
		_expect(
			_captured.size() == id and _captured.back() == Vector2i(id, id),
			"Отправлен сигнал взятия КП %d" % id
		)
		_expect(_completion_count == int(id == ROUTE_SIZE), "Завершение только после последнего КП")
	_expect(_score.expected_checkpoint_id == 0, "После завершения следующего КП нет")
	_expect(_wrong_order.is_empty(), "Правильная последовательность не вызывает ошибку")


func _test_repeated_visit() -> void:
	_start_route()
	_score.try_capture(1)
	_expect(_score.try_capture(1) == RESULT.ALREADY, "Повторный вход возвращает ALREADY")
	_expect(
		_score.captured_count == 1 and _score.expected_checkpoint_id == 2,
		"Повторный вход сохраняет прогресс"
	)
	_expect(
		_captured.size() == 1 and _wrong_order.is_empty() and _completion_count == 0,
		"Повторный вход не отправляет сигналы"
	)
	for id in range(2, ROUTE_SIZE + 1):
		_score.try_capture(id)
	_expect(
		_score.try_capture(ROUTE_SIZE) == RESULT.ALREADY, "Последний КП можно посетить повторно"
	)
	_expect(
		_score.captured_count == ROUTE_SIZE and _completion_count == 1,
		"Повтор последнего КП не завершает дистанцию второй раз"
	)


func _test_wrong_order() -> void:
	_start_route()
	_score.try_capture(1)
	_expect(_score.try_capture(3) == RESULT.WRONG_ORDER, "Пропуск КП возвращает WRONG_ORDER")
	_expect(
		_score.captured_count == 1 and _score.expected_checkpoint_id == 2,
		"Нарушение порядка сохраняет прогресс"
	)
	_expect(
		_wrong_order == [Vector2i(3, 2)] and _captured.size() == 1 and _completion_count == 0,
		"Сигнал ошибки передаёт посещённый и ожидаемый КП"
	)
	_expect(
		_score.try_capture(2) == RESULT.CAPTURED and _score.try_capture(3) == RESULT.CAPTURED,
		"После исправления порядка ранее пропущенный КП засчитывается"
	)


func _test_reset() -> void:
	_start_route()
	for id in range(1, ROUTE_SIZE + 1):
		_score.try_capture(id)
	_score.reset()
	_expect(
		_score.captured_count == 0 and _score.expected_checkpoint_id == 1,
		"Сброс обнуляет счёт и возвращает первый КП"
	)
	for id in range(1, ROUTE_SIZE + 1):
		_expect(_score.try_capture(id) == RESULT.CAPTURED, "После сброса КП %d снова доступен" % id)
	_expect(_completion_count == 2, "Новая попытка снова отправляет сигнал завершения")
	_score.configure_route(1)
	var incomplete := _score.build_results(1.0)
	_expect(
		incomplete.disqualified and incomplete.checkpoint_statuses == [false],
		"Пропуск единственного КП приводит к снятию"
	)
	_score.try_capture(1)
	var complete := _score.build_results(1.0)
	_expect(
		not complete.disqualified and complete.checkpoint_statuses == [true],
		"Результат использует фактическое число КП"
	)


func _start_route() -> void:
	_score.configure_route(ROUTE_SIZE)
	_captured.clear()
	_wrong_order.clear()
	_completion_count = 0


func _test_invalid_checkpoint_ids() -> void:
	_start_route()
	for invalid_id in [-1, 0, ROUTE_SIZE + 1]:
		_expect(_score.try_capture(invalid_id) == RESULT.WRONG_ORDER, "Некорректный номер отклонён")
	_expect(_score.captured_count == 0, "Некорректные номера не меняют счёт")


func _test_partial_results() -> void:
	_score.configure_route(3)
	var empty := _score.build_results(1.25)
	_expect(empty.disqualified and empty.checkpoint_statuses == [false, false, false], "0 из 3")
	_score.try_capture(1)
	var partial := _score.build_results(2.5)
	_expect(partial.disqualified and partial.checkpoint_statuses == [true, false, false], "1 из 3")
	_expect(partial.captured_count == 1 and partial.elapsed_seconds == 2.5, "Результат 1 из 3")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
