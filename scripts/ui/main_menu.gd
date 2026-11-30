class_name MainMenu
extends CenterContainer

@onready var _start_button: Button = %StartButton
@onready var _controls_button: Button = %ControlsButton
@onready var _exit_button: Button = %ExitButton
@onready var _loading_screen: VBoxContainer = %LoadingScreen
@onready var _loading_error: Label = %LoadingError


func set_loading(loading: bool) -> void:
	_start_button.disabled = loading
	_controls_button.disabled = loading
	_exit_button.disabled = loading
	_loading_screen.visible = loading
	if loading:
		_loading_error.hide()


func focus_start() -> void:
	_start_button.grab_focus()


func focus_controls() -> void:
	_controls_button.grab_focus()


func show_loading_error() -> void:
	_loading_error.show()


func _on_start_pressed() -> void:
	GameManager.start_game()


func _on_controls_pressed() -> void:
	GameManager.show_controls()


func _on_exit_pressed() -> void:
	GameManager.quit_game()
