class_name ScoreManager
extends Node
## Интерфейс будущего учёта контрольных точек.

signal checkpoint_captured(checkpoint_id: int)

enum CaptureResult { CAPTURED, ALREADY, WRONG_ORDER, UNAVAILABLE }


func try_capture(_checkpoint_id: int) -> CaptureResult:
	return CaptureResult.UNAVAILABLE


func reset() -> void:
	pass
