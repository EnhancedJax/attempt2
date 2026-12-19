class_name FloorTransition extends ColorRect

var _loading: bool = false
var _elapsed: float = 0.0

func fade(alpha: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", alpha, 0.4)
	await tween.finished

func set_loading(active: bool) -> void:
	_loading = active
	_elapsed = 0.0
	set_process(active)
	queue_redraw()

func _process(delta: float) -> void:
	var previous_frame: int = floori(_elapsed * 14.0)
	_elapsed += delta
	if floori(_elapsed * 14.0) != previous_frame:
		queue_redraw()

func _draw() -> void:
	if not _loading:
		return
	var center: Vector2 = (size / 2.0).floor()
	for i: int in 8:
		var angle: float = (i + floorf(_elapsed * 14)) * TAU / 8.0
		var point: Vector2 = center + (Vector2.from_angle(angle) * 8).round()
		draw_rect(Rect2(point - Vector2.ONE, Vector2(3, 3)), Color(1, 0.79, 0.42, (i + 1) / 8.0))
