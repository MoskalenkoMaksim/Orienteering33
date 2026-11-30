extends Node
## Запуск: godot --headless res://tests/checkpoints.tscn

const MAIN_SCENE := preload("res://scenes/main.tscn")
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
	_score.checkpoint_captured.connect(func(id: int, count: int) -> void:
		_captured.append(Vector2i(id, count)))
	_score.wrong_order.connect(func(id: int, expected: int) -> void:
		_wrong_order.append(Vector2i(id, expected)))
	_score.all_checkpoints_captured.connect(func() -> void: _completion_count += 1)

	_test_sequence()
	_test_repeated_visit()
	_test_wrong_order()
	_test_reset()
	await _test_map_triggers()

	if _failures == 0:
		print("Ф7: четыре проверки ScoreManager и проверка триггеров пройдены.")
	get_tree().quit(0 if _failures == 0 else 1)


func _test_sequence() -> void:
	_start_route()
	for id in range(1, ROUTE_SIZE + 1):
		_expect(_score.expected_checkpoint_id == id, "Перед входом ожидается КП %d" % id)
		_expect(_score.try_capture(id) == RESULT.CAPTURED, "КП %d взят по порядку" % id)
		_expect(_score.captured_count == id, "Счёт увеличился на КП %d" % id)
		_expect(_captured.size() == id and _captured.back() == Vector2i(id, id),
			"Отправлен сигнал взятия КП %d" % id)
		_expect(_completion_count == int(id == ROUTE_SIZE), "Завершение только после последнего КП")
	_expect(_score.expected_checkpoint_id == 0, "После завершения следующего КП нет")
	_expect(_wrong_order.is_empty(), "Правильная последовательность не вызывает ошибку")


func _test_repeated_visit() -> void:
	_start_route()
	_score.try_capture(1)
	_expect(_score.try_capture(1) == RESULT.ALREADY, "Повторный вход возвращает ALREADY")
	_expect(_score.captured_count == 1 and _score.expected_checkpoint_id == 2,
		"Повторный вход сохраняет прогресс")
	_expect(_captured.size() == 1 and _wrong_order.is_empty() and _completion_count == 0,
		"Повторный вход не отправляет сигналы")
	for id in range(2, ROUTE_SIZE + 1):
		_score.try_capture(id)
	_expect(_score.try_capture(ROUTE_SIZE) == RESULT.ALREADY, "Последний КП можно посетить повторно")
	_expect(_score.captured_count == ROUTE_SIZE and _completion_count == 1,
		"Повтор последнего КП не завершает дистанцию второй раз")


func _test_wrong_order() -> void:
	_start_route()
	_score.try_capture(1)
	_expect(_score.try_capture(3) == RESULT.WRONG_ORDER, "Пропуск КП возвращает WRONG_ORDER")
	_expect(_score.captured_count == 1 and _score.expected_checkpoint_id == 2,
		"Нарушение порядка сохраняет прогресс")
	_expect(_wrong_order == [Vector2i(3, 2)] and _captured.size() == 1 and _completion_count == 0,
		"Сигнал ошибки передаёт посещённый и ожидаемый КП")
	_expect(_score.try_capture(2) == RESULT.CAPTURED and _score.try_capture(3) == RESULT.CAPTURED,
		"После исправления порядка ранее пропущенный КП засчитывается")


func _test_reset() -> void:
	_start_route()
	for id in range(1, ROUTE_SIZE + 1):
		_score.try_capture(id)
	_score.reset()
	_expect(_score.captured_count == 0 and _score.expected_checkpoint_id == 1,
		"Сброс обнуляет счёт и возвращает первый КП")
	for id in range(1, ROUTE_SIZE + 1):
		_expect(_score.try_capture(id) == RESULT.CAPTURED, "После сброса КП %d снова доступен" % id)
	_expect(_completion_count == 2, "Новая попытка снова отправляет сигнал завершения")


func _test_map_triggers() -> void:
	var main := MAIN_SCENE.instantiate()
	add_child(main)
	GameManager.start_game()
	await _wait_for_physics()
	var world := main.get_node("WorldManager") as WorldManager
	var score := main.get_node("ScoreManager") as ScoreManager
	var forest := world.get_node_or_null("Forest") as ForestMap
	_expect(forest != null and GameManager.state == GameManager.GameState.PLAYING, "Карта запустилась")
	if forest == null:
		return

	var checkpoints := forest.get_node("Checkpoints")
	var player := forest.get_node("Player") as OrienteeringPlayer
	var progress := main.get_node("MainMenu/PlayOverlay/CheckpointProgress") as Label
	var hint := main.get_node("MainMenu/PlayOverlay/CheckpointHint") as Label
	player.set_physics_process(false)
	var start := player.position
	_expect(checkpoints.get_child_count() == ROUTE_SIZE, "Загружены восемь триггеров")
	_expect(progress.visible and progress.text == "КП: 0 / 8", "HUD показывает начальный счёт")
	if checkpoints.get_child_count() != ROUTE_SIZE:
		return

	var second := checkpoints.get_child(1) as Checkpoint
	player.position = second.position
	await _wait_for_physics()
	_expect(score.captured_count == 0 and hint.visible and hint.text.ends_with("1"),
		"Вход в КП 2 первым показывает подсказку и сохраняет счёт")

	for index in checkpoints.get_child_count():
		var checkpoint := checkpoints.get_child(index) as Checkpoint
		_expect(checkpoint.checkpoint_id == index + 1, "Номер КП задан порядком JSON")
		_expect(checkpoint.position.is_equal_approx(
			forest.ground_position(world.map_config.checkpoints[index])), "КП размещён по координатам JSON")
		player.position = checkpoint.position
		await _wait_for_physics()
		_expect(score.captured_count == index + 1, "Вход игрока в Area3D засчитывает КП")
		var number := checkpoint.get_node("Number") as Label3D
		_expect(number.text.ends_with("✓"), "Взятый КП получает визуальную отметку")

	_expect(progress.text == "КП: 8 / 8" and hint.visible and hint.text == "Все контрольные пункты взяты",
		"HUD показывает завершение дистанции")
	player.position = second.position
	await _wait_for_physics()
	_expect(score.captured_count == ROUTE_SIZE and hint.text == "Все контрольные пункты взяты",
		"Повторный вход в КП сохраняет завершённую дистанцию")

	GameManager.finish_game()
	GameManager.start_game()
	await _wait_for_physics()
	_expect(score.captured_count == 0 and score.expected_checkpoint_id == 1,
		"Перезапуск карты сбрасывает прогресс")
	_expect(progress.text == "КП: 0 / 8" and not hint.visible, "HUD сбрасывается при перезапуске")
	var restarted_player := world.get_node_or_null("Forest/Player") as OrienteeringPlayer
	_expect(restarted_player != null and restarted_player.position.distance_to(start) < 0.2,
		"Перезапуск возвращает игрока на старт")


func _start_route() -> void:
	_score.configure_route(ROUTE_SIZE)
	_captured.clear()
	_wrong_order.clear()
	_completion_count = 0


func _wait_for_physics() -> void:
	for frame in 3:
		await get_tree().physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
