class_name UtilityJoystick extends Control

signal signal_aim_started()
signal signal_aim_updated(aim_vector: Vector2)
signal signal_aim_released(aim_vector: Vector2)
signal signal_secondary_pressed()

@export var clampzone_size: float = 16.0
@export var base_radius: float = 20.0
@export var tip_radius: float = 9.0
@export var base_color: Color = Color(0.12, 0.14, 0.18, 0.55)
@export var ring_color: Color = Color(1.0, 1.0, 1.0, 0.72)
@export var tip_color: Color = Color(1.0, 1.0, 1.0, 0.85)
@export var tip_pressed_color: Color = Color(0.75, 0.92, 1.0, 0.95)
@export var secondary_bg_color: Color = Color(0.95, 0.42, 0.22, 0.82)
@export var secondary_ring_color: Color = Color(1.0, 0.92, 0.7, 0.95)
@export var charge_arc_color: Color = Color(0.45, 0.85, 1.0, 0.9)

var _touch_index: int = -1
var _current_vector: Vector2 = Vector2.ZERO
var _is_dragging: bool = false

var _has_utility: bool = false
var _charges: int = 0
var _max_charges: int = 1
var _refill_progress: float = 1.0
var _cooldown_remaining: float = 0.0
var _cooldown_duration: float = 0.0
var _is_secondary_mode: bool = false
var _secondary_label: String = ""
var _icon_texture: Texture2D = null

@onready var _status_label: Label = $StatusLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	visibility_changed.connect(_on_visibility_changed)
	_refresh_label()


func _exit_tree() -> void:
	cancel_interaction()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED:
		cancel_interaction()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		cancel_interaction()


func cancel_interaction() -> void:
	if _is_dragging or _touch_index != -1:
		_cancel_drag()
		queue_redraw()


func set_utility_equipped(equipped: bool, icon_texture: Texture2D = null) -> void:
	_has_utility = equipped
	_icon_texture = icon_texture
	visible = equipped
	if not equipped:
		_cancel_drag()
		_is_secondary_mode = false
	_refresh_label()
	queue_redraw()


func set_charges(current: int, maximum: int, refill_progress: float) -> void:
	_charges = current
	_max_charges = maximum
	_refill_progress = refill_progress
	_refresh_label()
	queue_redraw()


func set_cooldown(remaining: float, duration: float) -> void:
	_cooldown_remaining = remaining
	_cooldown_duration = duration
	_refresh_label()
	queue_redraw()


func set_secondary_mode(active: bool, action_label: String) -> void:
	if _is_secondary_mode == active and _secondary_label == action_label:
		return
	_is_secondary_mode = active
	_secondary_label = action_label
	if active:
		_cancel_drag()
	_refresh_label()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_inside_tree() or not is_visible_in_tree() or not _has_utility:
		return
	if get_tree().paused or Main.is_paused:
		return
	if Main.hud != null and Main.hud.is_full_map_open():
		return
	if is_instance_valid(Main.control) and "is_transitioning" in Main.control and bool(Main.control.get("is_transitioning")):
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		_handle_pointer_press(touch.index, touch.pressed, touch.position)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		_handle_pointer_drag(drag.index, drag.position)
	elif event is InputEventMouseButton:
		if not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_handle_pointer_press(0, mb.pressed, mb.position)
	elif event is InputEventMouseMotion:
		if not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			_handle_pointer_drag(0, mm.position)


func _handle_pointer_press(pointer_index: int, pressed: bool, pointer_pos: Vector2) -> void:
	if pressed:
		if _touch_index == -1 and _is_point_inside(pointer_pos):
			if _is_secondary_mode:
				_touch_index = pointer_index
				signal_secondary_pressed.emit()
				get_viewport().set_input_as_handled()
				queue_redraw()
			elif _can_start_aim():
				_touch_index = pointer_index
				_is_dragging = true
				signal_aim_started.emit()
				_update_drag(pointer_pos)
				get_viewport().set_input_as_handled()
	elif pointer_index == _touch_index:
		var released_vec: Vector2 = _current_vector
		var was_dragging: bool = _is_dragging
		_touch_index = -1
		_is_dragging = false
		_current_vector = Vector2.ZERO
		if was_dragging and not _is_secondary_mode:
			signal_aim_released.emit(released_vec)
		get_viewport().set_input_as_handled()
		queue_redraw()


func _handle_pointer_drag(pointer_index: int, pointer_pos: Vector2) -> void:
	if pointer_index == _touch_index and _is_dragging and not _is_secondary_mode:
		_update_drag(pointer_pos)
		get_viewport().set_input_as_handled()


func _can_start_aim() -> bool:
	return _charges > 0 and _cooldown_remaining <= 0.0


func _cancel_drag() -> void:
	_touch_index = -1
	_is_dragging = false
	_current_vector = Vector2.ZERO


func _to_local_point(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point


func _is_point_inside(point: Vector2) -> bool:
	var local_pos: Vector2 = _to_local_point(point)
	var center: Vector2 = size * 0.5
	var hit_radius: float = base_radius + 4.0
	return local_pos.distance_squared_to(center) <= hit_radius * hit_radius


func _update_drag(touch_pos: Vector2) -> void:
	var local_pos: Vector2 = _to_local_point(touch_pos)
	var center: Vector2 = size * 0.5
	var raw_local: Vector2 = local_pos - center
	var clamped: Vector2 = raw_local.limit_length(clampzone_size)
	_current_vector = clamped / maxf(1.0, clampzone_size)
	signal_aim_updated.emit(_current_vector)
	queue_redraw()


func _refresh_label() -> void:
	if _status_label == null:
		return
	if _is_secondary_mode:
		_status_label.text = _secondary_label if not _secondary_label.is_empty() else "USE"
	elif _cooldown_remaining > 0.0:
		_status_label.text = "%ds" % int(ceilf(_cooldown_remaining))
	elif _charges <= 0:
		var rem: float = maxf(0.0, (1.0 - _refill_progress) * 10.0)
		_status_label.text = "%ds" % int(ceilf(rem))
	elif _max_charges > 1:
		_status_label.text = str(_charges)
	else:
		_status_label.text = ""


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var usable: bool = _can_start_aim()

	if _is_secondary_mode:
		# Secondary action button appearance
		draw_circle(center, base_radius, secondary_bg_color)
		draw_arc(center, base_radius, 0.0, TAU, 32, secondary_ring_color, 2.0, false)
		return

	# Joystick base
	var bg: Color = base_color if usable else Color(base_color.r, base_color.g, base_color.b, 0.32)
	var border: Color = ring_color if usable else Color(0.6, 0.6, 0.6, 0.4)
	draw_circle(center, base_radius, bg)
	draw_arc(center, base_radius, 0.0, TAU, 32, border, 1.5, false)

	# Refill or cooldown progress arc
	if _cooldown_remaining > 0.0 and _cooldown_duration > 0.0:
		var progress: float = 1.0 - clampf(_cooldown_remaining / _cooldown_duration, 0.0, 1.0)
		draw_arc(center, base_radius - 2.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 28, charge_arc_color, 2.0, false)
	elif _charges < _max_charges:
		draw_arc(center, base_radius - 2.0, -PI * 0.5, -PI * 0.5 + TAU * _refill_progress, 28, charge_arc_color, 2.0, false)

	# Utility icon faintly inside joystick tip
	var tip_center: Vector2 = center + _current_vector * clampzone_size
	var cur_tip_color: Color = tip_pressed_color if _is_dragging else tip_color
	if not usable:
		cur_tip_color.a = 0.35
	draw_circle(tip_center, tip_radius, cur_tip_color)
	if _icon_texture != null:
		var icon_size: Vector2 = Vector2(12.0, 12.0)
		var icon_rect: Rect2 = Rect2(tip_center - icon_size * 0.5, icon_size)
		var icon_mod: Color = Color(1.0, 1.0, 1.0, 0.95 if usable else 0.4)
		draw_texture_rect(_icon_texture, icon_rect, false, icon_mod)
