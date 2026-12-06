class_name ScoreResults
extends RefCounted
## Снимок результата завершённой дистанции.

var elapsed_seconds: float
var captured_count: int
var disqualified: bool
## Индекс 0 соответствует КП 1.
var checkpoint_statuses: Array[bool] = []
