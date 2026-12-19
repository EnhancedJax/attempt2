class_name OffscreenEnemyIndicators extends Control

class ArrowIndicator:
	var position: Vector2 = Vector2.ZERO
	var angle: float = 0.0

@export_group("Layout")
## Distance in viewport pixels from the screen edge where arrows are placed.
@export var edge_margin: float = 14.0

@export_group("Arrow Style")
## Length of the arrow shaft in viewport pixels.
@export var shaft_length: float = 8.0
## Size of the arrowhead wings in viewport pixels.
@export var head_size: float = 4.0
## Stroke width of the arrow.
@export var line_width: float = 1.5
## Stroke width of the dark outline behind the arrow.
@export var outline_width: float = 3.0
@export var arrow_color: Color = Color(1.0, 0.35, 0.35, 0.95)
@export var outline_color: Color = Color(0.08, 0.04, 0.06, 0.85)

var _arrows: Array[ArrowIndicator] = []
var _had_arrows: bool = false

func _process(_delta: float) -> void:
	_arrows.clear()
	if Main.player == null or Main.player.is_dead or not Main.player.visible:
		if _had_arrows:
			_had_arrows = false
			queue_redraw()
		return

	var viewport: Viewport = Main.player.get_viewport()
	if viewport == null:
		return

	var viewport_rect: Rect2 = viewport.get_visible_rect()
	var canvas_transform: Transform2D = viewport.get_canvas_transform()
	var ui_size: Vector2 = size
	if ui_size.x <= 0.0 or ui_size.y <= 0.0 or viewport_rect.size.x <= 0.0 or viewport_rect.size.y <= 0.0:
		return
	var scale_to_ui: Vector2 = Vector2(ui_size.x / viewport_rect.size.x, ui_size.y / viewport_rect.size.y)
	var center: Vector2 = ui_size * 0.5
	var half_w: float = maxf(1.0, ui_size.x * 0.5 - edge_margin)
	var half_h: float = maxf(1.0, ui_size.y * 0.5 - edge_margin)

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for enemy: Node in enemies:
		if enemy is CharacterBody2D:
			if enemy is EntityBase and (enemy as EntityBase).is_dead:
				continue
			var enemy_node: Node2D = enemy as Node2D
			var screen_pos: Vector2 = canvas_transform * enemy_node.global_position
			if viewport_rect.has_point(screen_pos):
				continue

			var ui_pos: Vector2 = Vector2(screen_pos.x * scale_to_ui.x, screen_pos.y * scale_to_ui.y)
			var dir: Vector2 = ui_pos - center
			if dir.length_squared() < 0.0001:
				continue

			var t_x: float = half_w / absf(dir.x) if absf(dir.x) > 0.0001 else INF
			var t_y: float = half_h / absf(dir.y) if absf(dir.y) > 0.0001 else INF
			var t: float = minf(t_x, t_y)

			var arrow: ArrowIndicator = ArrowIndicator.new()
			arrow.position = center + dir * t
			arrow.angle = dir.angle()
			_arrows.append(arrow)

	if not _arrows.is_empty() or _had_arrows:
		_had_arrows = not _arrows.is_empty()
		queue_redraw()

func _draw() -> void:
	for arrow: ArrowIndicator in _arrows:
		_draw_arrow(arrow.position, arrow.angle)

func _draw_arrow(pos: Vector2, angle: float) -> void:
	var forward: Vector2 = Vector2.RIGHT.rotated(angle)
	var right_perp: Vector2 = Vector2(-forward.y, forward.x)
	var tip: Vector2 = pos + forward * (shaft_length * 0.5)
	var tail: Vector2 = pos - forward * (shaft_length * 0.5)
	var wing_base: Vector2 = tip - forward * head_size
	var wing_left: Vector2 = wing_base - right_perp * (head_size * 0.75)
	var wing_right: Vector2 = wing_base + right_perp * (head_size * 0.75)

	draw_line(tail, tip, outline_color, outline_width)
	draw_line(wing_left, tip, outline_color, outline_width)
	draw_line(wing_right, tip, outline_color, outline_width)

	draw_line(tail, tip, arrow_color, line_width)
	draw_line(wing_left, tip, arrow_color, line_width)
	draw_line(wing_right, tip, arrow_color, line_width)
