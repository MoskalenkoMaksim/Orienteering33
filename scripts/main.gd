extends Node

@export var map_id: StringName = &"map_01"

@onready var _world: WorldManager = $WorldManager
@onready var _menu: CenterContainer = $MainMenu


func _ready() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	_world.boundary_contact_changed.connect(_menu.show_boundary_hint)


func _on_state_changed(_previous: GameManager.GameState, state: GameManager.GameState) -> void:
	if state == GameManager.GameState.LOADING:
		_load_map.call_deferred()
	elif state == GameManager.GameState.MENU:
		_world.reset()


func _load_map() -> void:
	if GameManager.state != GameManager.GameState.LOADING:
		return
	var result := _world.load_map(map_id)
	if result != OK:
		_menu.show_loading_error()
		push_warning("Ошибка загрузки карты. %s" % _world.last_error)
	GameManager.complete_loading(result == OK)
