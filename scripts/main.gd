extends Node

@export var map_id: StringName = &"map_01"

@onready var _world: WorldManager = $WorldManager
@onready var _score: ScoreManager = $ScoreManager
@onready var _timer: TimerService = $TimerService
@onready var _screen_background: ColorRect = $ScreenBackground
@onready var _menu: MainMenu = $MainMenu
@onready var _controls: Control = $ControlsScreen
@onready var _finish: FinishScreen = $FinishScreen
@onready var _hud: HUDController = $HUD


func _ready() -> void:
	GameManager.bind_session_services(_score, _timer)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.controls_visibility_changed.connect(_on_controls_visibility_changed)
	GameManager.state_changed.connect(_hud.show_session_state)
	_world.boundary_contact_changed.connect(_hud.show_boundary_hint)
	_world.instruments_ready.connect(_bind_instruments)
	_world.minimap_loaded.connect(_hud.show_minimap)
	_world.course_generated.connect(_hud.show_course)
	_world.navigation_updated.connect(_hud.update_navigation)
	_world.checkpoint_entered.connect(_on_checkpoint_entered)
	_world.finish_entered.connect(_on_finish_entered)
	_score.checkpoint_captured.connect(_on_checkpoint_captured)
	_score.checkpoint_captured.connect(_hud.mark_checkpoint_captured)
	_score.checkpoint_captured.connect(AudioManager.play_checkpoint.unbind(2))
	_score.progress_changed.connect(_hud.show_checkpoint_progress)
	_score.wrong_order.connect(_hud.show_checkpoint_order_hint)
	_score.wrong_order.connect(AudioManager.play_wrong_order.unbind(2))
	_timer.elapsed_second_changed.connect(_hud.show_elapsed_time)
	_menu.focus_start.call_deferred()
	if "--verify-installation" in OS.get_cmdline_user_args():
		_verify_installation.call_deferred()


func _verify_installation() -> void:
	# Диагностика экспорта запускает обычную загрузку дистанции.
	if not GameManager.start_game():
		get_tree().quit(1)
		return
	while GameManager.state == GameManager.GameState.LOADING:
		await GameManager.state_changed
	var ready := GameManager.state == GameManager.GameState.PLAYING
	if ready:
		var details := {
			"map": String(map_id),
			"checkpoints": _world.map_config.checkpoints.size(),
			"first_checkpoint": _score.expected_checkpoint_id,
		}
		print("ORIENTEERING33_READY " + JSON.stringify(details))
	get_tree().quit(0 if ready else 1)


func _bind_instruments(instruments: HandInstruments) -> void:
	var map := instruments.cartography
	_world.minimap_loaded.connect(map.set_terrain)
	_world.course_generated.connect(map.set_course)
	_world.navigation_updated.connect(instruments.update_heading)
	_score.checkpoint_captured.connect(map.mark_checkpoint_captured.unbind(1))
	_score.progress_changed.connect(instruments.show_progress)


func _on_state_changed(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	_screen_background.visible = (
		state != GameManager.GameState.PLAYING and state != GameManager.GameState.PAUSED
	)
	_menu.visible = state == GameManager.GameState.MENU or state == GameManager.GameState.LOADING
	_menu.set_loading(state == GameManager.GameState.LOADING)
	if state != GameManager.GameState.FINISHED:
		_finish.hide()
	if state == GameManager.GameState.LOADING:
		_hud.reset_attempt()
		_load_attempt.call_deferred()
	elif state == GameManager.GameState.MENU:
		_menu.focus_start()
		_world.reset()
		_score.reset()
		_hud.reset_attempt()
	elif state == GameManager.GameState.FINISHED:
		_finish.show_results(GameManager.results)


func _on_controls_visibility_changed(controls_visible: bool) -> void:
	_menu.visible = not controls_visible
	_controls.visible = controls_visible
	if not controls_visible:
		_menu.focus_controls()


func _load_attempt() -> void:
	_world.reset()
	# Даём экрану загрузки кадр отрисовки перед синхронной сборкой мира.
	await get_tree().process_frame
	await get_tree().process_frame
	if GameManager.state != GameManager.GameState.LOADING:
		return
	var result := _world.load_map(map_id)
	if result != OK:
		_menu.show_loading_error()
		push_warning("Ошибка загрузки карты. %s" % _world.last_error)
	else:
		_score.configure_route(_world.map_config.checkpoints.size())
	GameManager.complete_loading(result == OK)


func _on_checkpoint_entered(checkpoint_id: int) -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		_score.try_capture(checkpoint_id)


func _on_checkpoint_captured(checkpoint_id: int, _captured_count: int) -> void:
	_world.show_checkpoint_captured(checkpoint_id)


func _on_finish_entered() -> void:
	GameManager.finish_game()
