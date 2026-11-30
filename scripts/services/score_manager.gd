class_name ScoreManager
extends Node
## Учитывает взятие КП в порядке, заданном конфигурацией дистанции.

signal checkpoint_captured(checkpoint_id: int, captured_count: int)
signal wrong_order(checkpoint_id: int, expected_checkpoint_id: int)
signal all_checkpoints_captured
signal progress_changed(captured_count: int, total_count: int, expected_checkpoint_id: int)

enum CaptureResult { CAPTURED, ALREADY, WRONG_ORDER }

var captured_count: int:
	get:
		return _captured_count

## Ноль означает, что нет следующего КП.
var expected_checkpoint_id: int:
	get:
		return _captured_count + 1 if _captured_count < _checkpoint_count else 0

var _checkpoint_count := 0
var _captured_count := 0


func configure_route(checkpoint_count: int) -> void:
	_checkpoint_count = checkpoint_count
	reset()


func try_capture(checkpoint_id: int) -> CaptureResult:
	if checkpoint_id >= 1 and checkpoint_id <= _captured_count:
		return CaptureResult.ALREADY

	var expected := expected_checkpoint_id
	if expected == 0 or checkpoint_id != expected:
		wrong_order.emit(checkpoint_id, expected)
		return CaptureResult.WRONG_ORDER

	_captured_count += 1
	var route_completed := _captured_count == _checkpoint_count
	checkpoint_captured.emit(checkpoint_id, _captured_count)
	progress_changed.emit(_captured_count, _checkpoint_count, expected_checkpoint_id)
	if route_completed:
		all_checkpoints_captured.emit()
	return CaptureResult.CAPTURED


func reset() -> void:
	_captured_count = 0
	progress_changed.emit(_captured_count, _checkpoint_count, expected_checkpoint_id)


func can_finish() -> bool:
	return _checkpoint_count == MapConfig.REQUIRED_CHECKPOINT_COUNT and _captured_count == _checkpoint_count


func build_results(elapsed_seconds: float) -> ScoreResults:
	var results := ScoreResults.new()
	results.elapsed_seconds = elapsed_seconds
	results.captured_count = _captured_count
	for index in _checkpoint_count:
		results.checkpoint_statuses.append(index < _captured_count)
	return results
