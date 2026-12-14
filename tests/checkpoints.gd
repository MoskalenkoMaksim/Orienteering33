extends Node
## Запуск: godot --headless res://tests/checkpoints.tscn
# Сквозной сценарий использует общую игровую сцену и общие фикстуры.
# gdlint: disable=max-file-lines

const MAIN_SCENE := preload("res://scenes/main.tscn")
const ROUTE_SIZE := 8
const RESULT := ScoreManager.CaptureResult
const CheckpointGenerator := preload("res://scripts/world/checkpoint_generator.gd")


class WorldWithTooFewSites:
	extends WorldManager

	func _read_config(data: Dictionary, map_id: StringName) -> MapConfig:
		var config := super._read_config(data, map_id)
		config.checkpoint_sites.resize(7)
		return config


var _score: ScoreManager
var _captured: Array[Vector2i] = []
var _wrong_order: Array[Vector2i] = []
var _completion_count := 0
var _failures := 0


func _ready() -> void:
	var audio_driver := AudioServer.get_driver_name()
	print(
		(
			"Ф11: driver=%s outputs=%s available=%s"
			% [audio_driver, AudioServer.get_output_device_list(), AudioManager.available]
		)
	)
	if audio_driver == "Dummy":
		_expect(not AudioManager.available, "Драйвер Dummy отключает звуковые эффекты")
	if not AudioManager.available:
		_expect(AudioManager.get_child_count() == 0, "Без аудиовыхода плееры не создаются")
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
	_test_checkpoint_settings()
	_test_disconnected_checkpoint_sites()
	_test_insufficient_checkpoint_sites()
	await _test_map_triggers()

	if _failures == 0:
		print(
			(
				"Ф1–Ф12, Ф14: проверки меню, рельефа, управления, HUD, "
				+ "генерации и легенды КП, финиша, звука и перезапуска пройдены."
			)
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


func _test_checkpoint_settings() -> void:
	var manager := WorldManager.new()
	var settings := MapConfig.CheckpointGeneration.new()
	var seed_text := "-9223372036854775808"
	_expect(
		(
			manager._read_checkpoint_generation({"count": 3.0, "seed": seed_text}, settings)
			and settings.count == 3
			and settings.seed == seed_text
		),
		"JSON поддерживает произвольное число КП в диапазоне и полный целочисленный seed"
	)
	_expect(
		(
			not manager._read_checkpoint_generation({"count": 2.5}, settings)
			and not manager._read_checkpoint_generation({"seed": "9223372036854775808"}, settings)
		),
		"Дробное число КП и переполнение seed отклоняются"
	)
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/maps/map_01.json")
	)
	var last: Dictionary = data.checkpoint_sites[-1]
	var original := last.duplicate()
	last.code = data.checkpoint_sites[0].code
	_expect(manager._read_config(data, &"map_01") == null, "JSON отклоняет повтор кода")
	last.code = original.code
	last.position = data.checkpoint_sites[0].position
	_expect(manager._read_config(data, &"map_01") == null, "JSON отклоняет повтор координат")
	last.position = original.position
	last.description = " "
	_expect(manager._read_config(data, &"map_01") == null, "JSON требует описание ориентира")
	manager.free()


func _test_insufficient_checkpoint_sites() -> void:
	var manager := WorldWithTooFewSites.new()
	_expect(
		(
			manager.load_map(&"map_01") == ERR_CANT_CREATE
			and manager.map_config == null
			and manager.get_child_count() == 0
			and manager.last_error.contains("8 КП")
		),
		"Нехватка мест завершает загрузку ошибкой без частично размещённых КП"
	)
	manager.free()


func _test_disconnected_checkpoint_sites() -> void:
	var config := MapConfig.new()
	config.bounds = Rect2(0, 0, 80, 80)
	config.start = Vector2(12, 12)
	config.finish = Vector2(12, 68)
	for z in range(2, 80, 2):
		config.rocks.append(Vector3(40, z, 4))
	config.checkpoint_sites = [
		MapConfig.CheckpointSite.new(Vector2(24.25, 40.75), 31, "доступное место"),
		MapConfig.CheckpointSite.new(Vector2(40, 40), 32, "препятствие"),
		MapConfig.CheckpointSite.new(Vector2(64, 40), 33, "за препятствием"),
	]
	var world := ForestMap.new()
	world.build(config)
	var sites := world.reachable_checkpoint_sites(
		config.start, config.checkpoint_sites, 0.5, 0.36, 2.0
	)
	_expect(
		sites == [config.checkpoint_sites[0]],
		"Сохраняются точные координаты доступного места, изолированные и занятые места отсекаются"
	)
	config.checkpoint_generation.count = 2
	config.checkpoint_generation.min_distance = 115.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_expect(
		CheckpointGenerator.generate(world, config, rng, 0.36, PI / 4).is_empty(),
		"Невозможные ограничения не создают частичную дистанцию"
	)
	world.free()


func _test_seeded_checkpoint_generation(
	config: MapConfig, forest: ForestMap, player: OrienteeringPlayer
) -> void:
	var route := config.checkpoints
	var settings := config.checkpoint_generation
	var rng := RandomNumberGenerator.new()
	rng.seed = config.checkpoint_seed
	var capsule: CapsuleShape3D = player.get_node("CollisionShape3D").shape
	var clearance := capsule.radius + player.safe_margin
	var grade := tan(minf(deg_to_rad(settings.max_slope_degrees), player.floor_max_angle))
	var reachable := forest.reachable_checkpoint_sites(
		config.start,
		config.checkpoint_sites,
		grade,
		clearance,
		CheckpointGenerator.CHECKPOINT_CLEARANCE
	)
	for index in config.checkpoint_sites.size():
		var site := config.checkpoint_sites[index]
		_expect(reachable.has(site), "Место %d доступно со старта и находится на суше" % site.code)
		_expect(
			(
				site.position.distance_to(config.start) >= settings.start_finish_clearance
				and site.position.distance_to(config.finish) >= settings.start_finish_clearance
			),
			"Место %d удалено от старта и финиша" % site.code
		)
	_expect(
		(
			CheckpointGenerator.generate(forest, config, rng, clearance, player.floor_max_angle)
			== route
		),
		"Seed воспроизводит места и порядок сгенерированных КП"
	)
	var distinct_routes: Dictionary[String, bool] = {}
	for seed_value in [7, 42, 101, 5731]:
		rng.seed = seed_value
		var generated := CheckpointGenerator.generate(
			forest, config, rng, clearance, player.floor_max_angle
		)
		_expect(generated.size() == ROUTE_SIZE, "Seed %d строит полную дистанцию" % seed_value)
		if generated.size() == ROUTE_SIZE:
			_expect(
				(
					generated[7].code == 100
					and is_equal_approx(generated[7].position.distance_to(config.finish), 100.0)
				),
				"КП 8 имеет код 100 и находится в 100 м от финиша при seed %d" % seed_value
			)
		var codes := PackedStringArray()
		for index in generated.size():
			var site := generated[index]
			var point := site.position
			_expect(
				reachable.has(site) and not codes.has(str(site.code)),
				"Дистанция содержит доступные места из каталога с уникальными кодами"
			)
			codes.append(str(site.code))
			_expect(
				(
					point.distance_to(config.start) >= settings.start_finish_clearance
					and point.distance_to(config.finish) >= settings.start_finish_clearance
				),
				"КП удалён от старта и финиша"
			)
			for earlier in index:
				_expect(
					point.distance_to(generated[earlier].position) >= settings.min_distance,
					"Между КП выдержано минимальное расстояние"
				)
		distinct_routes[",".join(codes)] = true
	_expect(distinct_routes.size() == 4, "Четыре seed дают разные дистанции")


func _test_map_triggers() -> void:
	var main := MAIN_SCENE.instantiate()
	add_child(main)
	get_window().size = Vector2i(1920, 1080)
	await _test_menu(main)
	var state_connections_in_menu := GameManager.state_changed.get_connections().size()
	var menu := main.get_node("MainMenu") as MainMenu
	var start_button := menu.get_node("%StartButton") as Button
	start_button.pressed.emit()
	_expect(
		(
			GameManager.state == GameManager.GameState.LOADING
			and GameManager.get_elapsed_seconds() == 0.0
		),
		"В LOADING таймер ещё не запущен"
	)
	_expect(
		(
			menu.visible
			and start_button.disabled
			and menu.get_node("%LoadingScreen").visible
			and not GameManager.start_game()
		),
		"Экран загрузки блокирует двойной запуск"
	)
	await get_tree().process_frame
	_expect(menu.get_node("%LoadingScreen").visible, "Загрузка остаётся видимой в течение кадра")
	await GameManager.state_changed
	await _wait_for_physics()
	var world := main.get_node("WorldManager") as WorldManager
	var score := main.get_node("ScoreManager") as ScoreManager
	var checkpoint_sound := AudioManager.get_node_or_null("CheckpointSound") as AudioStreamPlayer
	if AudioManager.available:
		score.checkpoint_captured.connect(
			func(_id: int, _count: int) -> void: _expect_audio(&"CheckpointSound")
		)
		score.wrong_order.connect(
			func(_id: int, _expected: int) -> void: _expect_audio(&"WrongOrderSound")
		)
		GameManager.state_changed.connect(
			func(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
				if state == GameManager.GameState.FINISHED:
					_expect_audio(&"FinishSound"),
			CONNECT_ONE_SHOT
		)
	var forest := world.get_node_or_null("Forest") as ForestMap
	_expect(
		forest != null and GameManager.state == GameManager.GameState.PLAYING, "Карта запустилась"
	)
	if forest == null:
		return

	var checkpoints := forest.get_node("Checkpoints")
	var player := forest.get_node("Player") as OrienteeringPlayer
	var hud := main.get_node("HUD") as HUDController
	var map_panel := hud.get_node("%MapPanel") as PanelContainer
	var minimap := hud.get_node("%Minimap") as MinimapWidget
	var progress := hud.get_node("%CheckpointProgress") as Label
	var next := hud.get_node("%NextCheckpoint") as Label
	var hint := hud.get_node("%CheckpointHint") as Label
	var elapsed := hud.get_node("%ElapsedTime") as Label
	var finish_screen := main.get_node("FinishScreen") as FinishScreen
	var instruments := (
		player.get_node("CameraController/Camera3D/HandInstruments") as HandInstruments
	)
	var sheet := instruments.get_node("Map") as MeshInstance3D
	_expect(
		(
			instruments.cartography._checkpoints == world.map_config.checkpoints
			and instruments.cartography._texture == minimap._texture
			and not sheet.visible
		),
		"На старте лист убран и получает карту и дистанцию текущей попытки"
	)
	_send_map_key(false, KEY_G)
	_send_map_key(true, KEY_G)
	await get_tree().create_timer(0.5).timeout
	_expect(
		(
			sheet.visible
			and sheet.position.is_equal_approx(HandInstruments.RAISED)
			and not map_panel.visible
		),
		"G поднимает лист, автоповтор оставляет его поднятым"
	)
	_send_map_key(false, KEY_G)
	await get_tree().create_timer(0.5).timeout
	_expect(
		not sheet.visible and sheet.position.is_equal_approx(HandInstruments.LOWERED),
		"Повторное нажатие G опускает лист"
	)
	await _test_first_person(player)
	player.set_physics_process(false)
	var start := player.position
	_test_landforms(world.map_config, forest)
	_test_seeded_checkpoint_generation(world.map_config, forest, player)
	var route := world.map_config.checkpoints.duplicate()
	_test_course_legend(hud, route)
	_expect(
		minimap._checkpoints == route, "Миникарта показывает сгенерированные КП в порядке дистанции"
	)
	_expect(
		minimap._start == world.map_config.start and minimap._finish == world.map_config.finish,
		"Слой дистанции получает старт и финиш из конфигурации мира"
	)
	_expect(checkpoints.get_child_count() == ROUTE_SIZE, "Загружены восемь триггеров")
	_expect(
		hud.visible and progress.text == "КП: 0 / 8" and next.text.ends_with("1"),
		"HUD показывает начальный счёт и номер первого КП"
	)
	var controls_hint := hud.get_node("%ControlsHint") as Label
	_expect(
		controls_hint.visible and controls_hint.text.contains("M —"),
		"На старте видна подсказка с клавишей M"
	)
	if checkpoints.get_child_count() != ROUTE_SIZE:
		return

	_expect(not map_panel.visible, "На старте карта скрыта")
	_send_map_key()
	_expect(
		map_panel.is_visible_in_tree() and GameManager.state == GameManager.GameState.PLAYING,
		"M открывает карту в PLAYING"
	)
	_send_map_key(true)
	_expect(map_panel.is_visible_in_tree(), "Автоповтор M оставляет карту открытой")
	await _test_navigation(hud, player)
	await _test_hud_layout(hud)
	await _test_map_zoom(hud, player)
	var finish := forest.get_node("Finish") as Node3D
	var before_finish := GameManager.get_elapsed_seconds()
	_expect(
		elapsed.visible and before_finish > 0.0, "После загрузки в PLAYING виден работающий таймер"
	)
	await get_tree().create_timer(1.05).timeout
	_expect(
		(
			map_panel.is_visible_in_tree()
			and GameManager.get_elapsed_seconds() > before_finish
			and elapsed.text != "00:00"
		),
		"Таймер и показания HUD обновляются при открытой карте"
	)
	_send_map_key()
	_expect(not map_panel.visible, "Повторное нажатие M закрывает карту")
	var closed_scale := minimap.scale
	_send_map_wheel(MOUSE_BUTTON_WHEEL_UP)
	_expect(minimap.scale.is_equal_approx(closed_scale), "Колесо не меняет масштаб закрытой карты")
	var second := checkpoints.get_child(1) as Checkpoint
	player.position = second.position
	await _wait_for_physics()
	_expect(
		(
			score.captured_count == 0
			and progress.text == "КП: 0 / 8"
			and hint.visible
			and hint.text.begins_with("Не по порядку")
			and hint.text.ends_with("1")
		),
		"Вход в КП 2 первым показывает подсказку и сохраняет счёт"
	)
	if checkpoint_sound != null:
		_expect(not checkpoint_sound.playing, "КП не по порядку не запускает сигнал отметки")

	for index in checkpoints.get_child_count():
		var checkpoint := checkpoints.get_child(index) as Checkpoint
		_expect(checkpoint.checkpoint_id == index + 1, "Номер КП задан порядком дистанции")
		_expect(
			checkpoint.position.is_equal_approx(forest.ground_position(route[index].position)),
			"КП сохраняет сгенерированные координаты при прохождении"
		)
		var number := checkpoint.get_node("Number") as Label3D
		var front_plate := checkpoint.get_node("Equipment/FrontPlate/FrontCode") as Label3D
		var back_plate := checkpoint.get_node("Equipment/BackPlate/BackCode") as Label3D
		_expect(
			(
				checkpoint.site == route[index]
				and front_plate.text == str(route[index].code)
				and back_plate.text == front_plate.text
			),
			"Обе стороны таблички показывают код места из записи маршрута"
		)
		_expect(not number.visible, "Визуальная отметка скрыта до взятия КП")
		player.position = checkpoint.position
		await _wait_for_physics()
		_expect(score.captured_count == index + 1, "Вход игрока в Area3D засчитывает КП")
		_expect(
			number.visible and number.text.ends_with("✓"), "Взятый КП получает визуальную отметку"
		)
		_expect(
			(
				instruments.cartography._captured_checkpoints.has(index + 1)
				and minimap._captured_checkpoints.has(index + 1)
			),
			"Взятый КП отмечен на миникарте"
		)
		if index == 0:
			if checkpoint_sound != null:
				checkpoint_sound.stop()
			player.position = start
			await _wait_for_physics()
			player.position = checkpoint.position
			await _wait_for_physics()
			_expect(score.captured_count == 1, "Повторный вход в триггер сохраняет счёт")
			if checkpoint_sound != null:
				_expect(not checkpoint_sound.playing, "Повторный вход не запускает сигнал отметки")
			_send_map_key()
			_expect(
				map_panel.is_visible_in_tree() and minimap._captured_checkpoints.has(1),
				"При открытии карты видна отметка КП, взятого при скрытой карте"
			)
		if index < ROUTE_SIZE - 1:
			_expect(GameManager.state == GameManager.GameState.PLAYING, "До КП 8 игра продолжается")
			_expect(next.text.ends_with(str(index + 2)), "HUD показывает следующий номер КП")

	var time_at_last_checkpoint := GameManager.get_elapsed_seconds()
	await _wait_for_physics()
	_expect(
		(
			GameManager.state == GameManager.GameState.PLAYING
			and GameManager.results == null
			and not finish_screen.visible
			and GameManager.get_elapsed_seconds() > time_at_last_checkpoint
			and next.text == "К финишу"
		),
		"После КП 8 таймер идёт, HUD направляет к финишу"
	)
	var before_finish_entry := GameManager.get_elapsed_seconds()
	player.position = finish.position
	await _wait_for_physics()
	_expect(
		GameManager.state == GameManager.GameState.FINISHED,
		"Вход в финишную зону после всех КП завершает дистанцию"
	)
	var camera_pivot := player.get_node("CameraController") as Node3D
	var finished_yaw := camera_pivot.rotation.y
	_send_mouse_motion(Vector2(400.0, 400.0))
	_expect(
		(
			not camera_pivot.is_processing_input()
			and is_equal_approx(camera_pivot.rotation.y, finished_yaw)
		),
		"На экране финиша движение мыши не меняет обзор"
	)
	var results := GameManager.results
	_expect(results != null, "Результат сохранён перед переходом в FINISHED")
	if results == null:
		return
	var stopped_time := results.elapsed_seconds
	_expect(
		(
			stopped_time > before_finish_entry
			and not results.disqualified
			and results.captured_count == ROUTE_SIZE
			and results.checkpoint_statuses == [true, true, true, true, true, true, true, true]
		),
		"Результат содержит итоговое время и статусы восьми КП"
	)
	var finish_time := finish_screen.get_node("%ElapsedTime") as Label
	var finish_count := finish_screen.get_node("%CheckpointCount") as Label
	var finish_statuses := finish_screen.get_node("%CheckpointStatuses") as Label
	_expect(
		(
			finish_screen.visible
			and not hud.visible
			and not map_panel.is_visible_in_tree()
			and not menu.visible
			and finish_time.text == "Итоговое время: " + TimerService.format_time(stopped_time)
			and finish_count.text == "Взято КП: 8 / 8"
			and not finish_screen.get_node("%Disqualification").visible
			and finish_statuses.text.ends_with("КП 8 — взят")
		),
		"Финиш показывает время, число и статусы КП"
	)
	_expect_panel_fits(finish_screen)
	player.position = finish.position
	await _wait_for_physics()
	_expect(
		(
			not GameManager.finish_game()
			and GameManager.results == results
			and GameManager.get_elapsed_seconds() == stopped_time
		),
		"Повторный финиш сохраняет результат и время"
	)

	await _test_restarts(main, start, state_connections_in_menu)


func _test_landforms(config: MapConfig, forest: ForestMap) -> void:
	var texture := load("res://assets/maps/map_01.png") as Texture2D
	var map := texture.get_image()
	var space := forest.get_world_3d().direct_space_state
	var counts := Vector4i.ZERO
	for feature in config.landforms:
		counts[feature.kind] += 1
		var point := feature.path[0]
		if feature.path.size() > 1:
			point = point.lerp(feature.path[1], 0.5)
		var ground := forest.ground_position(point)
		var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP, ground + Vector3.DOWN)
		var hit := space.intersect_ray(ray)
		_expect(
			(
				hit.get("collider") == forest.get_node("Ground")
				and absf(hit.position.y - ground.y) < 0.01
			),
			"Коллизия дна соответствует рельефу в точке %s" % point
		)
		var wet := feature.water_depth > 0.0
		var depth := forest.water_depth_at(ground)
		_expect(
			(
				(depth > 0.2 if wet else is_zero_approx(depth))
				and is_zero_approx(forest.water_depth_at(ground + Vector3.UP * 1.5))
			),
			"Затопление определяется по глубине и высоте ног в точке %s" % point
		)
		var pixel := Vector2i(
			(point - config.bounds.position) / config.bounds.size * Vector2(map.get_size())
		)
		var symbol_found := false
		for y in range(-4, 5):
			for x in range(-4, 5):
				var color := map.get_pixelv(pixel + Vector2i(x, y))
				if color.b > color.r + 0.2 if wet else color.r > color.g + 0.17 and color.r < 0.65:
					symbol_found = true
		_expect(symbol_found, "Ориентир в точке %s обозначен на PNG" % point)
		if feature.kind == MapConfig.Landform.Kind.STREAM:
			_test_stream_profile(forest, feature)
	_expect(
		counts == Vector4i(1, 1, 3, 2), "Загружены один ручей, одно озеро, три ямки и две канавы"
	)


func _test_stream_profile(forest: ForestMap, stream: MapConfig.Landform) -> void:
	var previous_level := INF
	for index in range(1, stream.path.size()):
		var from := stream.path[index - 1]
		var to := stream.path[index]
		var middle := from.lerp(to, 0.5)
		var center := forest.ground_position(middle)
		var depth := forest.water_depth_at(center)
		var level := center.y + depth
		var offset := (to - from).normalized().orthogonal() * stream.radius * 0.55
		var left_bank := forest.ground_position(middle - offset)
		var right_bank := forest.ground_position(middle + offset)
		_expect(
			depth > 0.2 and level < previous_level,
			"Вода в русле понижается по течению возле %s" % middle
		)
		_expect(
			(
				minf(left_bank.y, right_bank.y) > level
				and is_zero_approx(forest.water_depth_at(left_bank))
				and is_zero_approx(forest.water_depth_at(right_bank))
			),
			"У ручья два сухих берега выше воды возле %s" % middle
		)
		previous_level = level


func _test_menu(main: Node) -> void:
	var menu := main.get_node("MainMenu") as MainMenu
	var controls := main.get_node("ControlsScreen") as Control
	var start := menu.get_node("%StartButton") as Button
	var controls_button := menu.get_node("%ControlsButton") as Button
	await _wait_for_navigation()
	_expect(
		(
			menu.visible
			and not controls.visible
			and start.text == "Начать игру"
			and controls_button.text == "Управление"
			and menu.get_node("%ExitButton").text == "Выход"
		),
		"Главное меню содержит три основные кнопки"
	)
	_expect_panel_fits(menu)
	controls_button.pressed.emit()
	var bindings := controls.get_node("%Bindings") as Label
	_expect(
		(
			controls.visible
			and not menu.visible
			and GameManager.state == GameManager.GameState.MENU
			and not GameManager.start_game()
		),
		"Управление открывается внутри состояния MENU"
	)
	for binding in [
		"Вперёд — W",
		"Назад — S",
		"Влево — A",
		"Вправо — D",
		"Shift",
		"мыши",
		"Открыть / закрыть карту — M",
		"Escape"
	]:
		_expect(bindings.text.contains(binding), "На экране управления указано «%s»" % binding)
	_expect_bound_key(&"move_forward", KEY_W)
	_expect_bound_key(&"move_backward", KEY_S)
	_expect_bound_key(&"move_left", KEY_A)
	_expect_bound_key(&"move_right", KEY_D)
	_expect_bound_key(&"sprint", KEY_SHIFT)
	_send_map_key()
	_expect(
		not main.get_node("HUD").get_node("%MapPanel").visible, "M в меню оставляет карту скрытой"
	)
	await _wait_for_navigation()
	_expect_panel_fits(controls)
	controls.get_node("%BackButton").pressed.emit()
	_expect(menu.visible and not controls.visible, "Кнопка «Назад» возвращает в главное меню")
	controls_button.pressed.emit()
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	get_viewport().push_input(escape)
	_expect(menu.visible and not controls.visible, "Escape закрывает экран управления")

	main.set("map_id", &"missing_map")
	start.pressed.emit()
	await GameManager.state_changed
	_expect(
		(
			GameManager.state == GameManager.GameState.MENU
			and not start.disabled
			and menu.get_node("%LoadingError").visible
			and main.get_node("WorldManager").get_child_count() == 0
		),
		"Сбой загрузки возвращает в меню и разблокирует запуск"
	)
	main.set("map_id", &"map_01")


func _expect_bound_key(action: StringName, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	_expect(
		Input.is_action_pressed(action),
		"Клавиша %s активирует %s" % [OS.get_keycode_string(key), action]
	)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _send_map_key(echo := false, key := KEY_M) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	get_viewport().push_input(event)
	if not echo:
		var release := event.duplicate() as InputEventKey
		release.pressed = false
		get_viewport().push_input(release)


func _expect_panel_fits(screen: Control) -> void:
	var panel := screen.get_node("Panel") as PanelContainer
	_expect(
		Rect2(Vector2.ZERO, screen.size).encloses(panel.get_rect()),
		"Панель %s помещается в окне" % screen.name
	)


func _test_restarts(main: Node, spawn: Vector3, state_connections_in_menu: int) -> void:
	var world := main.get_node("WorldManager") as WorldManager
	var score := main.get_node("ScoreManager") as ScoreManager
	var hud := main.get_node("HUD") as HUDController
	var finish := main.get_node("FinishScreen") as FinishScreen
	var retry := finish.get_node("%RetryButton") as Button
	var menu := finish.get_node("%MenuButton") as Button
	var minimap := hud.get_node("%Minimap") as MinimapWidget
	var world_signal_connections := world.get_signal_connection_list(&"checkpoint_entered").size()
	var captures: Array[int] = []
	score.checkpoint_captured.connect(func(id: int, _count: int) -> void: captures.append(id))

	var disqualification := finish.get_node("%Disqualification") as Label
	for target_count in [0, ROUTE_SIZE - 1, ROUTE_SIZE]:
		var old_world_id := world.get_child(0).get_instance_id()
		var old_route := world.map_config.checkpoints
		captures.clear()
		retry.pressed.emit()
		_expect(
			(
				GameManager.state == GameManager.GameState.LOADING
				and not GameManager.restart_game()
				and GameManager.get_elapsed_seconds() == 0.0
				and GameManager.results == null
				and score.captured_count == 0
				and not finish.visible
				and minimap._checkpoints.is_empty()
				and hud.get_node("%CourseLegend").text.is_empty()
			),
			"Повтор сбрасывает время, результат и счёт до загрузки"
		)
		await GameManager.state_changed
		await _wait_for_physics()
		var forest := world.get_node_or_null("Forest") as ForestMap
		_expect(
			(
				GameManager.state == GameManager.GameState.PLAYING
				and world.get_child_count() == 1
				and forest != null
				and not is_instance_id_valid(old_world_id)
			),
			"Старая карта удалена"
		)
		if forest == null:
			return
		_expect(
			world.map_config.checkpoints != old_route,
			"Повтор генерирует новую дистанцию без фиксированного seed"
		)
		var player := forest.get_node("Player") as OrienteeringPlayer
		var instruments := (
			player.get_node("CameraController/Camera3D/HandInstruments") as HandInstruments
		)
		_expect(
			(
				instruments.cartography._checkpoints == world.map_config.checkpoints
				and instruments.cartography._captured_checkpoints.is_empty()
				and not instruments.get_node("Map").visible
			),
			"При повторе лист опущен и показывает новую дистанцию с чистыми отметками"
		)
		var checkpoints := forest.get_node("Checkpoints")
		player.set_physics_process(false)
		_expect(
			(
				player.position.distance_to(spawn) < 0.2
				and forest.find_children("*", "CharacterBody3D", true, false).size() == 1
			),
			"Один игрок находится на старте"
		)
		_expect(
			(
				checkpoints.get_child_count() == ROUTE_SIZE
				and (
					GameManager.state_changed.get_connections().size()
					== state_connections_in_menu + 2
				)
				and (
					world.get_signal_connection_list(&"checkpoint_entered").size()
					== world_signal_connections
				)
			),
			"Число КП и подключений сигналов одинаково на каждой попытке"
		)
		_expect(
			minimap._checkpoints == world.map_config.checkpoints,
			"После перезапуска на карте показана новая дистанция в порядке прохождения"
		)
		_test_course_legend(hud, world.map_config.checkpoints)
		_expect(
			(
				hud.visible
				and hud.get_node("%CheckpointProgress").text == "КП: 0 / 8"
				and hud.get_node("%NextCheckpoint").text.ends_with("1")
				and hud.get_node("%ElapsedTime").text == "00:00"
				and not hud.get_node("%MapPanel").visible
				and minimap.scale.is_equal_approx(Vector2.ONE)
				and minimap.position.is_zero_approx()
				and minimap._north.is_equal_approx(Vector2.UP)
				and instruments.cartography._north.is_equal_approx(Vector2.UP)
				and not hud.get_node("%CheckpointHint").visible
				and not hud.get_node("%BoundaryHint").visible
				and minimap._captured_checkpoints.is_empty()
			),
			"HUD и отметки миникарты сброшены"
		)
		player.get_node("CameraController").rotation.y = -PI / 2.0
		await _wait_for_navigation()
		_send_map_key()
		_send_map_key(false, KEY_G)
		_expect(
			(
				hud.get_node("%MapPanel").visible
				and instruments.get_node("Map").visible
				and minimap._north.is_equal_approx(Vector2.LEFT)
				and instruments.cartography._north.is_equal_approx(Vector2.LEFT)
			),
			"При первом открытии обе карты сразу ориентированы по текущему взгляду"
		)
		_send_map_key()
		_send_map_key(false, KEY_G)
		player.get_node("CameraController").rotation.y = 0.0
		for node in checkpoints.get_children():
			var checkpoint := node as Checkpoint
			var point := Vector2(checkpoint.position.x, checkpoint.position.z)
			_expect(
				minimap._checkpoints[checkpoint.checkpoint_id - 1].position == point,
				"На карте и в новом 3D-мире совпадают координаты КП %d" % checkpoint.checkpoint_id
			)
			_expect(
				(
					checkpoint.get_node("Number").text == "КП %d" % checkpoint.checkpoint_id
					and checkpoint.player_entered.get_connections().size() == 1
				),
				"КП имеет исходную метку и одно подключение"
			)
			if checkpoint.checkpoint_id <= target_count:
				player.position = checkpoint.position
				await _wait_for_physics()
		_expect(
			GameManager.state == GameManager.GameState.PLAYING and not finish.visible,
			"Взятие КП оставляет попытку активной"
		)
		player.position = forest.get_node("Finish").position
		await _wait_for_physics()
		var results := GameManager.results
		_expect(
			(
				captures == range(1, target_count + 1)
				and finish.visible
				and results != null
				and GameManager.state == GameManager.GameState.FINISHED
			),
			"Финиш доступен с %d КП" % target_count
		)
		if results == null:
			return
		var is_disqualified: bool = target_count < ROUTE_SIZE
		_expect(
			(
				results.captured_count == target_count
				and results.disqualified == is_disqualified
				and disqualification.visible == is_disqualified
			),
			"Итог попытки с %d КП верен" % target_count
		)
		if is_disqualified:
			_expect(
				(
					disqualification.text == "Снят (неправильная отметка)"
					and finish.get_node("%CheckpointStatuses").text.ends_with("КП 8 — не взят")
				),
				"Экран сообщает о снятии и показывает пропущенный КП"
			)
			_expect_panel_fits(finish)
		await _wait_for_physics()
		_expect(
			GameManager.get_elapsed_seconds() == results.elapsed_seconds,
			"Финиш с %d КП останавливает таймер" % target_count
		)

	menu.pressed.emit()
	await _wait_for_physics()
	_expect(
		(
			GameManager.state == GameManager.GameState.MENU
			and main.get_node("MainMenu").visible
			and not finish.visible
			and not hud.visible
			and world.get_child_count() == 0
			and GameManager.state_changed.get_connections().size() == state_connections_in_menu
			and GameManager.results == null
			and GameManager.get_elapsed_seconds() == 0.0
		),
		"Главное меню завершает цикл и очищает мир, сигналы, время и результат"
	)


func _test_first_person(player: OrienteeringPlayer) -> void:
	var pivot := player.get_node("CameraController") as Node3D
	var camera := pivot.get_node_or_null("Camera3D") as Camera3D
	_expect(
		(
			camera != null
			and get_viewport().get_camera_3d() == camera
			and (camera.global_position - player.global_position).is_equal_approx(Vector3.UP * 1.6)
			and (
				player.find_children("*", "MeshInstance3D", true, false).size()
				== camera.find_children("*", "MeshInstance3D", true, false).size()
			)
		),
		"Активная камера находится на уровне глаз, у игрока нет видимой модели"
	)
	if camera == null:
		return

	_send_mouse_motion(Vector2(600.0, -1000.0))
	_expect(
		(
			is_equal_approx(pivot.rotation_degrees.y, -90.0)
			and is_equal_approx(camera.rotation_degrees.x, 85.0)
		),
		"Мышь разворачивает камеру вправо, наклон вверх ограничен"
	)
	_send_mouse_motion(Vector2(0.0, 2000.0))
	_expect(is_equal_approx(camera.rotation_degrees.x, -85.0), "Наклон вниз ограничен")

	var start := player.position
	Input.action_press(&"move_forward")
	await _wait_for_physics()
	var walk := Vector2(player.velocity.x, player.velocity.z)
	_expect(
		player.position.x > start.x and walk.is_equal_approx(Vector2.RIGHT * player.walk_speed),
		"W ведёт по направлению взгляда с полной скоростью при предельном наклоне камеры"
	)
	Input.action_press(&"sprint")
	await _wait_for_physics()
	var run := Vector2(player.velocity.x, player.velocity.z)
	_expect(
		run.is_equal_approx(Vector2.RIGHT * player.run_speed),
		"Shift ускоряет движение от первого лица"
	)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _wait_for_physics()
	player.position = start
	pivot.rotation.y = 0.0
	camera.rotation.x = 0.0


func _send_mouse_motion(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = relative
	get_viewport().push_input(event, true)


func _test_navigation(hud: HUDController, player: OrienteeringPlayer) -> void:
	var compass := hud.get_node("%Compass") as CompassWidget
	var minimap := hud.get_node("%Minimap") as MinimapWidget
	var pivot := player.get_node("CameraController") as Node3D
	var camera := pivot.get_node("Camera3D") as Camera3D
	var instruments := camera.get_node("HandInstruments") as HandInstruments
	var surface := instruments.get_node("Map") as Node3D
	var needle := instruments.get_node("Compass/Needle") as Node3D
	var north_tip := needle.get_node("North") as Node3D
	var legend := hud.get_node("%Legend") as Control
	var start := player.position
	var start_yaw := pivot.rotation.y
	await _wait_for_navigation()
	var map_transform := minimap.get_global_transform()
	var texture_rect := minimap._texture_rect()
	var sheet_scale := minimap._sheet_transform(texture_rect).get_scale()
	var legend_transform := legend.get_global_transform()
	var directions := [
		Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2(1, -1).normalized()
	]
	var north_on_dial := [
		Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT, Vector2(-1, -1).normalized()
	]
	_send_map_key(false, KEY_G)
	for index in directions.size():
		pivot.rotation.y = Vector2(directions[index]).angle_to(Vector2.UP)
		await _wait_for_navigation()
		var projected_needle := (
			camera.unproject_position(north_tip.global_position)
			- camera.unproject_position(needle.global_position)
		)
		_expect(
			projected_needle.normalized().distance_to(north_on_dial[index]) < 0.001,
			"Красная стрелка ручного компаса показывает север при взгляде %s" % directions[index]
		)
		_expect(
			compass._heading.is_equal_approx(directions[index]),
			"Камера передаёт компасу направление %s" % directions[index]
		)
		_expect(
			CompassWidget.north_in_view(compass._heading).is_equal_approx(north_on_dial[index]),
			"Стрелка указывает север при направлении взгляда %s" % directions[index]
		)
		var transform := minimap._sheet_transform(texture_rect)
		_expect(
			(
				transform.basis_xform(Vector2.UP).normalized().is_equal_approx(north_on_dial[index])
				and (transform * texture_rect.get_center()).is_equal_approx(
					texture_rect.get_center()
				)
				and transform.get_scale().is_equal_approx(sheet_scale)
				and legend.get_global_transform().is_equal_approx(legend_transform)
			),
			"Экранная карта поворачивается вокруг центра в одном масштабе, легенда неподвижна"
		)
		var hand_rect := instruments.cartography._texture_rect()
		var hand_transform := instruments.cartography._sheet_transform(hand_rect)
		var hand_north := hand_transform.basis_xform(Vector2.UP)
		var projected_map := (
			camera.unproject_position(
				surface.to_global(Vector3(hand_north.x, -hand_north.y, 0) * 0.1)
			)
			- camera.unproject_position(surface.global_position)
		)
		_expect(
			projected_map.normalized().distance_to(projected_needle.normalized()) < 0.001,
			"На экране север ручной карты совпадает со стрелкой при взгляде %s" % directions[index]
		)
	_send_map_key(false, KEY_G)
	var rotated_sheet := minimap._sheet_transform(texture_rect)
	_expect(
		(rotated_sheet * texture_rect).size.is_equal_approx(texture_rect.size),
		"При диагональном повороте карта целиком помещается в исходном масштабе"
	)

	var positions := [
		Vector2(30, 408),
		Vector2(-500, -500),
		Vector2(500, -500),
		Vector2(-500, 500),
		Vector2(500, 500),
		Vector2(25, 280),
		Vector2.ZERO
	]
	var expected_uv := [
		Vector2(0.53, 0.908),
		Vector2.ZERO,
		Vector2.RIGHT,
		Vector2.DOWN,
		Vector2.ONE,
		Vector2(0.525, 0.78),
		Vector2(0.5, 0.5)
	]
	for index in positions.size():
		var point: Vector2 = positions[index]
		# Над зоной триггера, чтобы проверить проекцию независимо от взятия КП.
		player.position = Vector3(point.x, 100, point.y)
		await _wait_for_navigation()
		_expect(
			(
				minimap.get_global_transform().is_equal_approx(map_transform)
				and minimap._sheet_transform(texture_rect).is_equal_approx(rotated_sheet)
			),
			"Положение игрока %s не меняет положение и масштаб миникарты" % point
		)
		_expect(
			minimap.map_to_local(point).is_equal_approx(expected_uv[index] * minimap.size),
			"Проекция карты совпадает с точкой PNG для %s" % point
		)
	player.position = start
	pivot.rotation.y = start_yaw
	await _wait_for_navigation()

	var test_map := MinimapWidget.new()
	add_child(test_map)
	var texture := ImageTexture.create_from_image(
		Image.create_empty(200, 100, false, Image.FORMAT_RGB8)
	)
	test_map.set_terrain(Rect2(-80, 120, 200, 100), texture)
	test_map.size = Vector2(300, 240)
	_expect(
		test_map.map_to_local(Vector2(-80, 120)).is_equal_approx(Vector2(0, 45)),
		"Несимметричные границы и отступ сверху учитываются"
	)
	test_map.size = Vector2(240, 100)
	_expect(
		test_map.map_to_local(Vector2(120, 220)).is_equal_approx(Vector2(220, 100)),
		"После изменения размера маркер учитывает боковое поле"
	)
	test_map.set_course(
		Vector2(-40, 160),
		[MapConfig.CheckpointSite.new(Vector2(45, 170), 31, "ориентир")],
		Vector2(90, 200)
	)
	_expect(
		(
			test_map._texture == texture
			and test_map.map_to_local(Vector2(120, 220)).is_equal_approx(Vector2(220, 100))
		),
		"Новая дистанция сохраняет подложку и её проекцию"
	)
	test_map.queue_free()

	var normal_leg := MinimapWidget._leg_endpoints(Vector2.ZERO, Vector2(40, 0), 10, 8)
	_expect(
		(
			normal_leg[0].is_equal_approx(Vector2(11.5, 0))
			and normal_leg[1].is_equal_approx(Vector2(30.5, 0))
		),
		"Прямой перегон учитывает внешние размеры символов"
	)
	var short_leg := MinimapWidget._leg_endpoints(Vector2.ZERO, Vector2(13.5, 0), 10, 8)
	_expect(
		short_leg[0].x > 0.0 and short_leg[0].x < short_leg[1].x and short_leg[1].x < 13.5,
		"Короткий перегон остаётся видимым между пунктами"
	)


func _test_course_legend(hud: HUDController, route: Array[MapConfig.CheckpointSite]) -> void:
	var legend := hud.get_node("%CourseLegend") as RichTextLabel
	var lines := legend.text.split("\n", false)
	_expect(lines.size() == route.size(), "В легенде по одной строке на КП")
	for index in mini(lines.size(), route.size()):
		var site := route[index]
		_expect(
			lines[index] == "%d · %d · %s" % [index + 1, site.code, site.description],
			"Легенда показывает номер, код и ориентир из маршрута"
		)


func _test_hud_layout(hud: HUDController) -> void:
	var window := get_window()
	var initial_size := window.size
	for resolution in [Vector2i(800, 600), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		window.size = resolution
		await _wait_for_navigation()
		_expect(window.size == resolution, "Установлен размер окна %s" % resolution)
		var layout := hud.get_node("Layout") as Control
		var status := layout.get_node("Status") as Control
		var map_panel := layout.get_node("MapPanel") as Control
		var map_viewport := hud.get_node("%MapViewport") as Control
		var hud_rect := Rect2(Vector2.ZERO, layout.size)
		_expect(
			(
				hud_rect.encloses(status.get_rect())
				and hud_rect.encloses(map_panel.get_rect())
				and not status.get_rect().intersects(map_panel.get_rect())
			),
			"Панели HUD помещаются в окне %s" % resolution
		)
		var map_rect := map_viewport.get_global_rect()
		var legend := hud.get_node("%CourseLegend") as RichTextLabel
		var legend_rect := legend.get_global_rect()
		_expect(
			(
				hud_rect.encloses(legend_rect)
				and not map_rect.intersects(legend_rect)
				and legend_rect.size.y >= legend.get_content_height()
			),
			"Восемь строк легенды помещаются рядом с картой при %s" % resolution
		)
		_expect(
			(
				map_rect.get_center().distance_to(hud_rect.get_center()) < 2.0
				and map_rect.size.x > 0
				and is_equal_approx(map_rect.size.x, map_rect.size.y)
			),
			"Квадратная карта расположена по центру при %s (факт: %s)" % [resolution, map_rect]
		)
	window.size = initial_size
	await _wait_for_navigation()


func _test_map_zoom(hud: HUDController, player: OrienteeringPlayer) -> void:
	var map_viewport := hud.get_node("%MapViewport") as Control
	var minimap := hud.get_node("%Minimap") as MinimapWidget
	var full_size := minimap.size
	_expect(
		map_viewport.clip_contents and minimap.scale.is_equal_approx(Vector2.ONE),
		"Карта открывается целиком, область просмотра обрезает увеличенные края"
	)
	for step in 10:
		_send_map_wheel(MOUSE_BUTTON_WHEEL_UP)
	var zoom := minimap.scale.x
	_expect(
		(
			zoom > 2.9
			and zoom <= 3.0
			and is_equal_approx(minimap.scale.y, zoom)
			and (minimap.position + full_size * zoom * 0.5).is_equal_approx(full_size * 0.5)
		),
		"Колесо увеличивает оба слоя вокруг центра до трёх раз"
	)
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_RIGHT
	arrow.pressed = true
	for step in 30:
		get_viewport().push_input(arrow)
		arrow.echo = true
	_expect(
		is_equal_approx(minimap.position.x + full_size.x * zoom, full_size.x),
		"Стрелка сдвигает увеличенную карту до её края"
	)
	var pivot := player.get_node("CameraController") as Node3D
	var yaw := pivot.rotation.y
	var panned_position := minimap.position
	var legend := hud.get_node("%Legend") as Control
	var legend_transform := legend.get_global_transform()
	pivot.rotation.y = -PI / 4.0
	await _wait_for_navigation()
	var center := full_size * 0.5
	var sheet := minimap._sheet_transform(minimap._texture_rect())
	var point := minimap.map_to_local(minimap._checkpoints[0].position)
	var map_transform := minimap.get_transform()
	_expect(
		(
			minimap.position.is_equal_approx(panned_position)
			and (map_transform * (sheet * center)).is_equal_approx(panned_position + center * zoom)
			and (map_transform * (sheet * point)).is_equal_approx(
				panned_position + (sheet * point) * zoom
			)
			and legend.get_global_transform().is_equal_approx(legend_transform)
		),
		"Поворот увеличенной карты сохраняет сдвиг, масштаб, проекцию КП и легенду"
	)
	_send_map_key()
	pivot.rotation.y = PI / 2.0
	await _wait_for_navigation()
	_send_map_key()
	sheet = minimap._sheet_transform(minimap._texture_rect())
	_expect(
		(
			hud.get_node("%MapPanel").visible
			and minimap.position.is_equal_approx(panned_position)
			and is_equal_approx(minimap.scale.x, zoom)
			and sheet.basis_xform(Vector2.UP).normalized().is_equal_approx(Vector2.RIGHT)
		),
		"Повторное открытие сразу показывает новый поворот и сохраняет масштаб и сдвиг"
	)
	pivot.rotation.y = yaw
	await _wait_for_navigation()
	for step in 10:
		_send_map_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_expect(
		minimap.scale.is_equal_approx(Vector2.ONE) and minimap.position.is_zero_approx(),
		"Уменьшение возвращает полную карту по центру"
	)
	_send_map_wheel(MOUSE_BUTTON_WHEEL_UP)


func _send_map_wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	get_viewport().push_input(event)


func _wait_for_navigation() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _start_route() -> void:
	_score.configure_route(ROUTE_SIZE)
	_captured.clear()
	_wrong_order.clear()
	_completion_count = 0


func _wait_for_physics() -> void:
	for frame in 3:
		await get_tree().physics_frame


func _expect_audio(player_name: StringName) -> void:
	var player := AudioManager.get_node_or_null(NodePath(player_name)) as AudioStreamPlayer
	_expect(player != null and player.playing, "Ф11: запущен %s" % player_name)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
