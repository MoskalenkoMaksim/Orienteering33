extends Node

@export var map_id: StringName = &"map_01"

@onready var _world: WorldManager = $WorldManager
@onready var _score: ScoreManager = $ScoreManager
@onready var _timer: TimerService = $TimerService
@onready var _menu: CenterContainer = $MainMenu
@onready var _hud: HUDController = $HUD


func _ready() -> void:
	GameManager.bind_session_services(_score, _timer)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.state_changed.connect(_hud.show_session_state)
	_world.boundary_contact_changed.connect(_hud.show_boundary_hint)
	_world.minimap_loaded.connect(_hud.show_minimap)
	_world.navigation_updated.connect(_hud.update_navigation)
	_world.checkpoint_entered.connect(_on_checkpoint_entered)
	_world.finish_entered.connect(_on_finish_entered)
	_score.checkpoint_captured.connect(_on_checkpoint_captured)
	_score.checkpoint_captured.connect(_hud.mark_checkpoint_captured)
	_score.progress_changed.connect(_hud.show_checkpoint_progress)
	_score.wrong_order.connect(_hud.show_checkpoint_order_hint)
	_score.all_checkpoints_captured.connect(GameManager.finish_game)
	_timer.elapsed_second_changed.connect(_hud.show_elapsed_time)


func _on_state_changed(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	if state == GameManager.GameState.LOADING:
		_load_map.call_deferred()
	elif state == GameManager.GameState.MENU:
		_world.reset()
		_score.reset()


func _load_map() -> void:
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
	if GameManager.state == GameManager.GameState.PLAYING and not GameManager.finish_game():
		_hud.show_finish_locked_hint(_score.expected_checkpoint_id)
