extends Node

@export var map_id: StringName = &"map_01"

@onready var _world: WorldManager = $WorldManager
@onready var _score: ScoreManager = $ScoreManager
@onready var _timer: TimerService = $TimerService
@onready var _menu: CenterContainer = $MainMenu


func _ready() -> void:
	GameManager.bind_session_services(_score, _timer)
	GameManager.state_changed.connect(_on_state_changed)
	_world.boundary_contact_changed.connect(_menu.show_boundary_hint)
	_world.checkpoint_entered.connect(_on_checkpoint_entered)
	_world.finish_entered.connect(_on_finish_entered)
	_score.checkpoint_captured.connect(_on_checkpoint_captured)
	_score.wrong_order.connect(_menu.show_checkpoint_order_hint)
	_score.all_checkpoints_captured.connect(GameManager.finish_game)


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
		var checkpoint_count := _world.map_config.checkpoints.size()
		_score.configure_route(checkpoint_count)
		_menu.show_checkpoint_progress(_score.captured_count, checkpoint_count)
	GameManager.complete_loading(result == OK)


func _on_checkpoint_entered(checkpoint_id: int) -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		_score.try_capture(checkpoint_id)


func _on_checkpoint_captured(checkpoint_id: int, captured_count: int) -> void:
	_world.show_checkpoint_captured(checkpoint_id)
	_menu.show_checkpoint_progress(captured_count, _world.map_config.checkpoints.size())


func _on_finish_entered() -> void:
	if GameManager.state == GameManager.GameState.PLAYING and not GameManager.finish_game():
		_menu.show_finish_locked_hint(_score.expected_checkpoint_id)
