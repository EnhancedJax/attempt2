extends Control

# Track active button per finger index so slide-group drags work without stealing.
static var active_buttons: Dictionary = {}
var _slid_just_now: bool = false

@export var action: String
@export var slide_group: String

var _touch_index: int = -1


func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)


func _exit_tree() -> void:
	release_touch()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED:
		release_touch()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		release_touch()


func release_touch() -> void:
	_prune_stale_active_buttons()
	if _touch_index != -1:
		var idx: int = _touch_index
		_touch_index = -1
		if active_buttons.get(idx) == self:
			active_buttons.erase(idx)
		_on_button_released()
	else:
		var keys_to_erase: Array[Variant] = []
		for k: Variant in active_buttons.keys():
			if active_buttons[k] == self:
				keys_to_erase.append(k)
		for k: Variant in keys_to_erase:
			active_buttons.erase(k)
	_slid_just_now = false


static func release_all_active_buttons() -> void:
	var keys: Array[Variant] = active_buttons.keys()
	for k: Variant in keys:
		var btn: Variant = active_buttons.get(k)
		if is_instance_valid(btn) and btn.has_method("release_touch"):
			btn.call("release_touch")
		else:
			active_buttons.erase(k)


static func _prune_stale_active_buttons() -> void:
	var stale_keys: Array[Variant] = []
	for k: Variant in active_buttons.keys():
		var btn: Variant = active_buttons[k]
		if not is_instance_valid(btn) or not (btn is Node) or not (btn as Node).is_inside_tree():
			stale_keys.append(k)
	for k: Variant in stale_keys:
		active_buttons.erase(k)


func _can_accept_input() -> bool:
	if not is_inside_tree() or not is_visible_in_tree():
		return false
	if get_tree().paused or Main.is_paused:
		return false
	if Main.hud != null and Main.hud.is_full_map_open():
		return false
	if is_instance_valid(Main.control) and "is_transitioning" in Main.control and bool(Main.control.get("is_transitioning")):
		return false
	return true


func _input(event: InputEvent) -> void:
	if not _can_accept_input():
		if _touch_index != -1:
			release_touch()
		return

	_prune_stale_active_buttons()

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


func _handle_pointer_press(pointer_index: int, pressed: bool, pointer_pos: Vector2) -> void:
	if pressed:
		if _is_point_inside_button_area(pointer_pos) and _touch_index == -1 and not active_buttons.has(pointer_index):
			_touch_index = pointer_index
			active_buttons[pointer_index] = self
			_on_button_pressed()
			get_viewport().set_input_as_handled()
	elif pointer_index == _touch_index:
		_touch_index = -1
		_on_button_released()
		if active_buttons.get(pointer_index) == self:
			active_buttons.erase(pointer_index)
		_slid_just_now = false
		get_viewport().set_input_as_handled()


func _handle_pointer_drag(pointer_index: int, pointer_pos: Vector2) -> void:
	if slide_group.is_empty():
		return
	if active_buttons.has(pointer_index) and active_buttons[pointer_index] != self:
		var origin_btn: Variant = active_buttons[pointer_index]
		if is_instance_valid(origin_btn) and slide_group == origin_btn.slide_group:
			if _is_point_inside_button_area(pointer_pos):
				if not _slid_just_now:
					Input.action_press(action)
					Input.action_release(action)
					_slid_just_now = true
			else:
				_slid_just_now = false


func _is_point_inside_button_area(point: Vector2) -> bool:
	var local_pos: Vector2 = get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, size).has_point(local_pos)


func _on_button_pressed() -> void:
	if not action.is_empty():
		Input.action_press(action)


func _on_button_released() -> void:
	if not action.is_empty() and Input.is_action_pressed(action):
		Input.action_release(action)
