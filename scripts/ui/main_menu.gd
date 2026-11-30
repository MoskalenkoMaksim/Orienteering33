extends CenterContainer
## Временный экран для проверки жизненного цикла сессии.

@onready var _state_label: Label = %StateLabel
@onready var _start_button: Button = %StartButton
@onready var _loading_actions: VBoxContainer = %LoadingActions
@onready var _finish_button: Button = %FinishButton
@onready var _menu_button: Button = %MenuButton


func _ready() -> void:
	GameManager.state_changed.connect(_on_state_changed)
	_show_state(GameManager.state)


func _on_state_changed(_previous_state: GameManager.GameState, new_state: GameManager.GameState) -> void:
	_show_state(new_state)


func _show_state(state: GameManager.GameState) -> void:
	var is_playing := state == GameManager.GameState.PLAYING
	$Panel.visible = not is_playing
	_state_label.text = GameManager.GameState.keys()[state]
	_start_button.visible = state == GameManager.GameState.MENU or state == GameManager.GameState.FINISHED
	_start_button.text = "Заново" if state == GameManager.GameState.FINISHED else "Играть"
	_loading_actions.visible = state == GameManager.GameState.LOADING
	_finish_button.visible = is_playing
	if is_playing:
		_finish_button.grab_focus()
	_menu_button.visible = state == GameManager.GameState.FINISHED


func _on_start_pressed() -> void:
	GameManager.start_game()


func _on_loading_succeeded() -> void:
	GameManager.complete_loading(true)


func _on_loading_failed() -> void:
	GameManager.complete_loading(false)


func _on_finish_pressed() -> void:
	GameManager.finish_game()


func _on_menu_pressed() -> void:
	GameManager.return_to_menu()


func _on_exit_pressed() -> void:
	get_tree().quit()
