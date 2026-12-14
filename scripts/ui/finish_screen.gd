class_name FinishScreen
extends CenterContainer

@onready var _disqualification: Label = %Disqualification
@onready var _elapsed_time: Label = %ElapsedTime
@onready var _checkpoint_count: Label = %CheckpointCount
@onready var _checkpoint_statuses: Label = %CheckpointStatuses
@onready var _status_scroll: ScrollContainer = %StatusScroll
@onready var _retry_button: Button = %RetryButton


func show_results(results: ScoreResults) -> void:
	_disqualification.visible = results.disqualified
	_elapsed_time.text = "Итоговое время: %s" % TimerService.format_time(results.elapsed_seconds)
	_checkpoint_count.text = (
		"Взято КП: %d / %d" % [results.captured_count, results.checkpoint_statuses.size()]
	)
	var statuses := PackedStringArray()
	for index in results.checkpoint_statuses.size():
		var status := "взят" if results.checkpoint_statuses[index] else "не взят"
		statuses.append("КП %d — %s" % [index + 1, status])
	_checkpoint_statuses.text = "\n".join(statuses)
	_status_scroll.custom_minimum_size.y = minf(208.0, _checkpoint_statuses.get_minimum_size().y)
	_status_scroll.scroll_vertical = 0
	show()
	_retry_button.grab_focus()


func _on_retry_pressed() -> void:
	GameManager.restart_game()


func _on_menu_pressed() -> void:
	GameManager.return_to_menu()


func _on_exit_pressed() -> void:
	GameManager.quit_game()
