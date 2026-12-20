class_name FullMapOverlay
extends Control

class TouchPoint extends RefCounted:
	var index: int = -1
	var position: Vector2 = Vector2.ZERO

	func _init(p_index: int, p_position: Vector2) -> void:
		index = p_index
		position = p_position

const MIN_ZOOM: float = 0.85
const MAX_ZOOM: float = 4.5
const ZOOM_STEP: float = 1.18
const DRAG_THRESHOLD_PX: float = 6.0
const BEACON_CLICK_RADIUS_PX: float = 18.0
const HEADER_MARGIN_PX: float = 24.0
const FOOTER_MARGIN_PX: float = 20.0
const SIDE_MARGIN_PX: float = 16.0

const UNVISITED_ICON_TYPES: Array[Dungen.RoomType] = [
	Dungen.RoomType.SHOP,
	Dungen.RoomType.ENTRANCE,
	Dungen.RoomType.EXIT,
	Dungen.RoomType.BOSS,
]

@export_group("Assets")
@export var icon_bank: MinimapIconBank

@export_group("UI")
@export var title_label: Label
@export var status_label: Label
@export var close_button: Button

@export_group("Colors")
@export var backdrop_color: Color = Color(0.05, 0.05, 0.09, 0.88)
@export var grid_line_color: Color = Color(0.24, 0.27, 0.45, 0.14)
@export var wall_color: Color = Color(0.76, 0.75, 0.75, 1.0)
@export var corridor_wall_color: Color = Color(0.54, 0.55, 0.64, 0.92)
@export var corridor_floor_color: Color = Color(0.15, 0.16, 0.28, 0.96)
@export var current_floor_color: Color = Color(0.24, 0.27, 0.60, 1.0)
@export var cleared_floor_color: Color = Color(0.18, 0.19, 0.36, 1.0)
@export var hovered_floor_color: Color = Color(0.22, 0.45, 0.60, 1.0)
@export var uncleared_floor_color: Color = Color(0.32, 0.17, 0.24, 1.0)
@export var unvisited_floor_color: Color = Color(0.10, 0.10, 0.16, 0.72)
@export var unvisited_wall_color: Color = Color(0.40, 0.40, 0.48, 0.78)
@export var teleport_color: Color = Color(0.32, 0.94, 1.0, 1.0)
@export var teleport_locked_color: Color = Color(0.92, 0.35, 0.35, 0.88)
@export var player_marker_color: Color = Color(1.0, 0.86, 0.36, 1.0)

var _data: FullMapData = FullMapData.new()
var _current_room_id: int = -1
var _hovered_room_id: int = -1

var _is_toggled_open: bool = false
var _is_tab_held: bool = false
var _is_texture_dirty: bool = true

var _map_image: Image = null
var _map_texture: ImageTexture = null

var _zoom: float = 2.0
var _pan_offset: Vector2 = Vector2.ZERO
var _active_touches: Array[TouchPoint] = []
var _is_dragging: bool = false
var _was_pinching: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_pinch_distance: float = 0.0
var _last_pinch_center: Vector2 = Vector2.ZERO
var _close_touch_index: int = -1

var _pulse_time: float = 0.0
var _combat_warn_flash: float = 0.0

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if close_button != null:
		close_button.pressed.connect(close_map)

func setup_floor(rooms: Array[Dungen.Room], room_scenes: Array[RoomBase], drawer: DungeonCorridorDrawer) -> void:
	_data.build(rooms, room_scenes, drawer)
	_current_room_id = -1
	_hovered_room_id = -1
	_map_image = null
	_map_texture = null
	_is_texture_dirty = true
	close_map()

func clear_floor() -> void:
	_data.clear()
	_current_room_id = -1
	_hovered_room_id = -1
	_map_image = null
	_map_texture = null
	_is_texture_dirty = true
	close_map()

func on_room_entered(room_id: int) -> void:
	_current_room_id = room_id
	_data.mark_room_visited(room_id)
	_is_texture_dirty = true
	if visible:
		_refresh_status_label()
		queue_redraw()

func on_room_cleared() -> void:
	_is_texture_dirty = true
	if visible:
		_refresh_status_label()
		queue_redraw()

func is_open() -> bool:
	return _is_toggled_open or _is_tab_held

func toggle_from_minimap() -> void:
	if not _can_open_map():
		return
	if is_open():
		close_map()
	else:
		_is_toggled_open = true
		_is_tab_held = false
		_sync_visibility(true)

func close_map() -> void:
	var was_open: bool = visible or _is_toggled_open or _is_tab_held
	_is_toggled_open = false
	_is_tab_held = false
	_active_touches.clear()
	_is_dragging = false
	_was_pinching = false
	_last_pinch_distance = 0.0
	_close_touch_index = -1
	_hovered_room_id = -1
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	if was_open:
		_sync_visibility(false)

func _input(event: InputEvent) -> void:
	if event.is_action("toggle_map"):
		if event.is_action_pressed("toggle_map", false):
			if _can_open_map():
				_is_tab_held = true
				_is_toggled_open = false
				_sync_visibility(true)
				get_viewport().set_input_as_handled()
		elif event.is_action_released("toggle_map"):
			if _is_tab_held:
				_is_tab_held = false
				_sync_visibility(is_open())
				get_viewport().set_input_as_handled()
		return

	if not visible:
		return

	if event is InputEventScreenTouch:
		var handled: bool = _handle_screen_touch(event as InputEventScreenTouch)
		if handled:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		var handled: bool = _handle_screen_drag(event as InputEventScreenDrag)
		if handled:
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		var local_pos: Vector2 = _to_local_canvas_pos(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom_at(local_pos, ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom_at(local_pos, 1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# Left-click is handled via emulated InputEventScreenTouch when enabled;
			# consume here so nothing behind the overlay reacts.
			if not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
				var synth_touch: InputEventScreenTouch = InputEventScreenTouch.new()
				synth_touch.index = 0
				synth_touch.position = mb.position
				synth_touch.pressed = mb.pressed
				_handle_screen_touch(synth_touch)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _active_touches.is_empty():
			_update_hover(_to_local_canvas_pos(mm.position))
		elif not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
			var synth_drag: InputEventScreenDrag = InputEventScreenDrag.new()
			synth_drag.index = 0
			synth_drag.position = mm.position
			synth_drag.relative = mm.relative
			_handle_screen_drag(synth_drag)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	if not _can_open_map():
		close_map()
		return
	_pulse_time += delta
	if _combat_warn_flash > 0.0:
		_combat_warn_flash = maxf(0.0, _combat_warn_flash - delta * 2.5)
	if _is_texture_dirty:
		_rebuild_map_texture()
	_refresh_status_label()
	queue_redraw()

func _to_local_canvas_pos(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos

func _is_point_in_control(ctrl: Control, global_canvas_pos: Vector2) -> bool:
	if ctrl == null or not ctrl.is_visible_in_tree():
		return false
	var local_pos: Vector2 = ctrl.get_global_transform_with_canvas().affine_inverse() * global_canvas_pos
	return Rect2(Vector2.ZERO, ctrl.size).has_point(local_pos)

func _find_touch_index(touch_id: int) -> int:
	for i: int in range(_active_touches.size()):
		if _active_touches[i].index == touch_id:
			return i
	return -1

func _handle_screen_touch(event: InputEventScreenTouch) -> bool:
	var local_pos: Vector2 = _to_local_canvas_pos(event.position)
	if event.pressed:
		if _active_touches.is_empty() and _is_point_in_control(close_button, event.position):
			_close_touch_index = event.index
			return true
		var existing: int = _find_touch_index(event.index)
		if existing == -1:
			_active_touches.append(TouchPoint.new(event.index, local_pos))
		else:
			_active_touches[existing].position = local_pos

		if _active_touches.size() == 1:
			_is_dragging = false
			_was_pinching = false
			_press_pos = local_pos
			_update_hover(local_pos)
		elif _active_touches.size() >= 2:
			_was_pinching = true
			_is_dragging = true
			var p0: Vector2 = _active_touches[0].position
			var p1: Vector2 = _active_touches[1].position
			_last_pinch_distance = maxf(1.0, p0.distance_to(p1))
			_last_pinch_center = (p0 + p1) * 0.5
		return true
	else:
		if event.index == _close_touch_index:
			_close_touch_index = -1
			if _is_point_in_control(close_button, event.position):
				close_map()
			return true

		var idx: int = _find_touch_index(event.index)
		if idx == -1:
			# Let pre-existing touches from before the map opened release cleanly on underlying controls.
			return false
		_active_touches.remove_at(idx)

		if _active_touches.is_empty():
			if not _is_dragging and not _was_pinching:
				_handle_map_click(local_pos)
			_is_dragging = false
			_was_pinching = false
			_last_pinch_distance = 0.0
		elif _active_touches.size() == 1:
			_last_pinch_distance = 0.0
		return true

func _handle_screen_drag(event: InputEventScreenDrag) -> bool:
	if event.index == _close_touch_index:
		return true
	var idx: int = _find_touch_index(event.index)
	if idx == -1:
		return false
	var local_pos: Vector2 = _to_local_canvas_pos(event.position)
	var prev_pos: Vector2 = _active_touches[idx].position
	_active_touches[idx].position = local_pos

	if _active_touches.size() == 1:
		if not _is_dragging and local_pos.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
			_is_dragging = true
		if _is_dragging:
			_pan_offset += local_pos - prev_pos
			queue_redraw()
	elif _active_touches.size() >= 2:
		var p0: Vector2 = _active_touches[0].position
		var p1: Vector2 = _active_touches[1].position
		var new_dist: float = maxf(1.0, p0.distance_to(p1))
		var new_center: Vector2 = (p0 + p1) * 0.5
		if _last_pinch_distance > 0.0:
			var factor: float = new_dist / _last_pinch_distance
			_pan_offset += new_center - _last_pinch_center
			_apply_zoom_at(new_center, factor)
		_last_pinch_distance = new_dist
		_last_pinch_center = new_center
	return true

func _draw() -> void:
	if not visible:
		return

	draw_rect(Rect2(Vector2.ZERO, size), backdrop_color, true)
	_draw_blueprint_grid()

	if _data.is_empty():
		return

	if _is_texture_dirty or _map_texture == null:
		_rebuild_map_texture()

	if _map_texture != null:
		var map_top_left: Vector2 = _tile_to_screen(Vector2(_data.grid_origin))
		var map_draw_size: Vector2 = Vector2(_data.grid_size) * _zoom
		draw_texture_rect(_map_texture, Rect2(map_top_left, map_draw_size), false)

	var in_battle: bool = Main.is_in_battle()
	var pulse: float = 0.5 + 0.5 * sin(_pulse_time * 5.0)

	for entry: FullMapData.RoomMapEntry in _data.entries:
		if not entry.is_visited:
			continue
		var screen_center: Vector2 = _tile_to_screen(entry.center_tile)
		var room_icon: Texture2D = _get_room_icon(entry)
		var is_cleared_target: bool = _is_cleared_teleport_target(entry.room_id)
		var is_hovered: bool = entry.room_id == _hovered_room_id

		if room_icon != null:
			var icon_size: Vector2 = Vector2(10.0, 10.0)
			var icon_offset: Vector2 = Vector2(0.0, -5.0) if is_cleared_target else Vector2.ZERO
			draw_texture_rect(
				room_icon,
				Rect2((screen_center + icon_offset - icon_size * 0.5).floor(), icon_size),
				false,
				Color(1.0, 1.0, 1.0, 0.95)
			)

		if is_cleared_target:
			var beacon_pos: Vector2 = screen_center + (Vector2(0.0, 5.0) if room_icon != null else Vector2.ZERO)
			_draw_teleport_beacon(beacon_pos, in_battle, is_hovered, pulse)

	_draw_player_marker(pulse)

func _draw_blueprint_grid() -> void:
	var step: float = maxf(12.0, 8.0 * _zoom)
	var offset_x: float = fposmod(_pan_offset.x, step)
	var offset_y: float = fposmod(_pan_offset.y, step)
	var x: float = offset_x
	while x < size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), grid_line_color, 1.0)
		x += step
	var y: float = offset_y
	while y < size.y:
		draw_line(Vector2(0.0, y), Vector2(size.x, y), grid_line_color, 1.0)
		y += step

func _draw_teleport_beacon(pos: Vector2, in_battle: bool, is_hovered: bool, pulse: float) -> void:
	var color: Color = teleport_locked_color if in_battle else teleport_color
	var r: float = (4.2 if is_hovered and not in_battle else 3.0) + (0.6 * pulse if not in_battle else 0.0)

	if not in_battle:
		var glow_color: Color = Color(color.r, color.g, color.b, 0.25 + 0.18 * pulse)
		draw_circle(pos, r + 2.5, glow_color)

	var diamond: PackedVector2Array = PackedVector2Array([
		pos + Vector2(0.0, -r),
		pos + Vector2(r, 0.0),
		pos + Vector2(0.0, r),
		pos + Vector2(-r, 0.0),
	])
	draw_colored_polygon(diamond, color)
	draw_polyline(
		PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]),
		Color(0.05, 0.08, 0.14, 0.9),
		1.0
	)

	if is_hovered and not in_battle:
		var bracket: float = r + 3.5
		var arm: float = 2.5
		var h_color: Color = Color(1.0, 1.0, 1.0, 0.95)
		draw_line(pos + Vector2(-bracket, -bracket), pos + Vector2(-bracket + arm, -bracket), h_color, 1.0)
		draw_line(pos + Vector2(-bracket, -bracket), pos + Vector2(-bracket, -bracket + arm), h_color, 1.0)
		draw_line(pos + Vector2(bracket, -bracket), pos + Vector2(bracket - arm, -bracket), h_color, 1.0)
		draw_line(pos + Vector2(bracket, -bracket), pos + Vector2(bracket, -bracket + arm), h_color, 1.0)
		draw_line(pos + Vector2(-bracket, bracket), pos + Vector2(-bracket + arm, bracket), h_color, 1.0)
		draw_line(pos + Vector2(-bracket, bracket), pos + Vector2(-bracket, bracket - arm), h_color, 1.0)
		draw_line(pos + Vector2(bracket, bracket), pos + Vector2(bracket - arm, bracket), h_color, 1.0)
		draw_line(pos + Vector2(bracket, bracket), pos + Vector2(bracket, bracket - arm), h_color, 1.0)
	elif in_battle:
		var cross: float = 2.5
		draw_line(pos + Vector2(-cross, -cross), pos + Vector2(cross, cross), Color(0.1, 0.02, 0.02, 0.9), 1.0)
		draw_line(pos + Vector2(cross, -cross), pos + Vector2(-cross, cross), Color(0.1, 0.02, 0.02, 0.9), 1.0)

func _draw_player_marker(pulse: float) -> void:
	if not is_instance_valid(Main.player):
		return
	var player_tile: Vector2 = Main.player.global_position / float(_data.tile_size)
	var pos: Vector2 = _tile_to_screen(player_tile)
	var ring_radius: float = 3.5 + pulse * 3.0
	var ring_color: Color = Color(player_marker_color.r, player_marker_color.g, player_marker_color.b, 0.55 * (1.0 - pulse))
	draw_arc(pos, ring_radius, 0.0, TAU, 16, ring_color, 1.0)
	draw_circle(pos, 2.8, Color(0.06, 0.05, 0.08, 0.95))
	draw_circle(pos, 1.8, player_marker_color)

func _sync_visibility(should_show: bool) -> void:
	visible = should_show
	if should_show:
		if Main.hud != null:
			Main.hud.reset_touch_controls()
		_hovered_room_id = -1
		_combat_warn_flash = 0.0
		_fit_view_to_discovered()
		_rebuild_map_texture()
		_refresh_header_label()
		_refresh_status_label()
		queue_redraw()
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW

func _can_open_map() -> bool:
	if Main.is_paused or _data.is_empty():
		return false
	if not is_instance_valid(Main.player) or Main.player.is_dead:
		return false
	if is_instance_valid(Main.control) and "is_transitioning" in Main.control and bool(Main.control.get("is_transitioning")):
		return false
	return true

func _is_cleared_teleport_target(room_id: int) -> bool:
	if room_id < 0 or room_id >= _data.entries.size():
		return false
	if room_id == _current_room_id:
		return false
	var entry: FullMapData.RoomMapEntry = _data.entries[room_id]
	return entry.is_visited and _data.is_room_cleared(room_id)

func _fit_view_to_discovered() -> void:
	if _data.is_empty():
		return
	var bounds: Rect2 = _data.get_discovered_bounds()
	var usable_w: float = maxf(64.0, size.x - SIDE_MARGIN_PX * 2.0)
	var usable_h: float = maxf(64.0, size.y - HEADER_MARGIN_PX - FOOTER_MARGIN_PX)
	var pad_tiles: float = 8.0
	var fit_x: float = usable_w / maxf(1.0, bounds.size.x + pad_tiles)
	var fit_y: float = usable_h / maxf(1.0, bounds.size.y + pad_tiles)
	_zoom = clampf(minf(fit_x, fit_y), MIN_ZOOM, 3.0)

	var bounds_center: Vector2 = bounds.position + bounds.size * 0.5
	var view_center: Vector2 = Vector2(
		size.x * 0.5,
		HEADER_MARGIN_PX + usable_h * 0.5
	)
	_pan_offset = view_center - bounds_center * _zoom

func _apply_zoom_at(screen_pos: Vector2, factor: float) -> void:
	var tile_under_cursor: Vector2 = _screen_to_tile(screen_pos)
	var next_zoom: float = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(next_zoom, _zoom):
		return
	_zoom = next_zoom
	_pan_offset = screen_pos - tile_under_cursor * _zoom
	queue_redraw()

func _tile_to_screen(tile_pos: Vector2) -> Vector2:
	return tile_pos * _zoom + _pan_offset

func _screen_to_tile(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _pan_offset) / _zoom

func _pick_room_at_screen_pos(screen_pos: Vector2) -> int:
	var tile_f: Vector2 = _screen_to_tile(screen_pos)
	var tile_i: Vector2i = Vector2i(floori(tile_f.x), floori(tile_f.y))
	var exact_room: int = _data.get_room_at_tile(tile_i)
	if exact_room >= 0 and _data.entries[exact_room].is_visited:
		return exact_room

	# Forgiving hit radius around teleport beacons so small rooms are easy to click/tap.
	var best_room: int = -1
	var best_dist_sq: float = BEACON_CLICK_RADIUS_PX * BEACON_CLICK_RADIUS_PX
	for entry: FullMapData.RoomMapEntry in _data.entries:
		if not _is_cleared_teleport_target(entry.room_id):
			continue
		var center_screen: Vector2 = _tile_to_screen(entry.center_tile)
		var dist_sq: float = center_screen.distance_squared_to(screen_pos)
		if dist_sq <= best_dist_sq:
			best_dist_sq = dist_sq
			best_room = entry.room_id
	return best_room

func _update_hover(screen_pos: Vector2) -> void:
	var hit_room: int = _pick_room_at_screen_pos(screen_pos)
	if hit_room != _hovered_room_id:
		_hovered_room_id = hit_room
		_is_texture_dirty = true
		queue_redraw()

	if _is_cleared_teleport_target(_hovered_room_id) and not Main.is_in_battle():
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW

func _handle_map_click(screen_pos: Vector2) -> void:
	var hit_room: int = _pick_room_at_screen_pos(screen_pos)
	if not _is_cleared_teleport_target(hit_room):
		return
	if Main.is_in_battle():
		_combat_warn_flash = 1.0
		_refresh_status_label()
		queue_redraw()
		return
	close_map()
	Main.request_teleport_to_room(hit_room)

func _rebuild_map_texture() -> void:
	_is_texture_dirty = false
	if _data.is_empty():
		return

	if _map_image == null or _map_image.get_width() != _data.grid_size.x or _map_image.get_height() != _data.grid_size.y:
		_map_image = Image.create(_data.grid_size.x, _data.grid_size.y, false, Image.FORMAT_RGBA8)
	_map_image.fill(Color(0.0, 0.0, 0.0, 0.0))

	# 1. Draw visible corridors first so room walls/floors layer cleanly on top.
	for corridor: FullMapData.CorridorMapEntry in _data.corridors:
		if not _data.should_draw_corridor(corridor):
			continue
		var a_visited: bool = _data.entries[corridor.room_a_id].is_visited
		var b_visited: bool = _data.entries[corridor.room_b_id].is_visited
		if a_visited and b_visited:
			for cell: Vector2i in corridor.wall_cells:
				_set_map_pixel(cell, corridor_wall_color)
			for cell: Vector2i in corridor.floor_cells:
				_set_map_pixel(cell, corridor_floor_color)
		else:
			var door_explored: Vector2 = corridor.door_a_tile if a_visited else corridor.door_b_tile
			var door_unexplored: Vector2 = corridor.door_b_tile if a_visited else corridor.door_a_tile
			for cell: Vector2i in corridor.wall_cells:
				var fade: float = _compute_corridor_fade(cell, door_explored, door_unexplored)
				if fade > 0.01:
					_set_map_pixel(cell, Color(corridor_wall_color.r, corridor_wall_color.g, corridor_wall_color.b, corridor_wall_color.a * fade))
			for cell: Vector2i in corridor.floor_cells:
				var fade: float = _compute_corridor_fade(cell, door_explored, door_unexplored)
				if fade > 0.01:
					_set_map_pixel(cell, Color(corridor_floor_color.r, corridor_floor_color.g, corridor_floor_color.b, corridor_floor_color.a * fade))

	# 2. Draw visited (explored) rooms only; unexplored rooms stay hidden.
	var in_battle: bool = Main.is_in_battle()
	for entry: FullMapData.RoomMapEntry in _data.entries:
		if not entry.is_visited:
			continue
		var r_floor_color: Color = _get_room_floor_color(entry, in_battle)
		for cell: Vector2i in entry.wall_cells:
			_set_map_pixel(cell, wall_color)
		for cell: Vector2i in entry.floor_cells:
			_set_map_pixel(cell, r_floor_color)

	if _map_texture == null or _map_texture.get_width() != _data.grid_size.x or _map_texture.get_height() != _data.grid_size.y:
		_map_texture = ImageTexture.create_from_image(_map_image)
	else:
		_map_texture.update(_map_image)

func _compute_corridor_fade(cell: Vector2i, door_explored: Vector2, door_unexplored: Vector2) -> float:
	var cell_pos: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var d_exp: float = absf(cell_pos.x - door_explored.x) + absf(cell_pos.y - door_explored.y)
	var d_unexp: float = absf(cell_pos.x - door_unexplored.x) + absf(cell_pos.y - door_unexplored.y)
	var t: float = d_exp / maxf(1.0, d_exp + d_unexp)
	return clampf(1.0 - smoothstep(0.15, 0.90, t), 0.0, 1.0)

func _set_map_pixel(global_tile: Vector2i, color: Color) -> void:
	var lx: int = global_tile.x - _data.grid_origin.x
	var ly: int = global_tile.y - _data.grid_origin.y
	if lx < 0 or ly < 0 or lx >= _data.grid_size.x or ly >= _data.grid_size.y:
		return
	_map_image.set_pixel(lx, ly, color)

func _get_room_floor_color(entry: FullMapData.RoomMapEntry, in_battle: bool) -> Color:
	if not entry.is_visited:
		return unvisited_floor_color
	if entry.room_id == _current_room_id:
		return current_floor_color
	if _data.is_room_cleared(entry.room_id):
		if entry.room_id == _hovered_room_id and not in_battle:
			return hovered_floor_color
		return cleared_floor_color
	return uncleared_floor_color

func _get_room_icon(entry: FullMapData.RoomMapEntry) -> Texture2D:
	if icon_bank == null:
		return null
	if not entry.is_visited and not UNVISITED_ICON_TYPES.has(entry.room_type):
		return null
	match entry.room_type:
		Dungen.RoomType.ENEMY:
			return icon_bank.icon_enemy
		Dungen.RoomType.ENTRANCE:
			return icon_bank.icon_beginning
		Dungen.RoomType.EXIT:
			return icon_bank.icon_finish
		Dungen.RoomType.LOOT:
			return icon_bank.icon_loot
		Dungen.RoomType.SHOP:
			return icon_bank.icon_shop
		Dungen.RoomType.BOSS:
			return icon_bank.icon_boss
		Dungen.RoomType.BOSS_PREP:
			return icon_bank.icon_boss_prep
		_:
			return null

func _refresh_header_label() -> void:
	if title_label == null:
		return
	var floor_name: String = "DUNGEON MAP"
	if is_instance_valid(Main.control) and "floors" in Main.control and "floor_index" in Main.control:
		var floors_list: Array = Main.control.get("floors")
		var current_floor_index: int = int(Main.control.get("floor_index"))
		if not floors_list.is_empty():
			var floor_data: DungeonFloor = floors_list[current_floor_index % floors_list.size()]
			if floor_data != null and not floor_data.floor_name.is_empty():
				floor_name = "FLOOR %d - %s" % [current_floor_index + 1, floor_data.floor_name.to_upper()]
	title_label.text = floor_name

func _refresh_status_label() -> void:
	if status_label == null:
		return
	if Main.is_in_battle():
		status_label.text = "IN COMBAT - CANNOT TELEPORT"
		var flash_mix: float = clampf(_combat_warn_flash, 0.0, 1.0)
		status_label.modulate = teleport_locked_color.lerp(Color(1.0, 1.0, 1.0, 1.0), flash_mix)
	else:
		if DisplayServer.is_touchscreen_available():
			status_label.text = "TAP A CLEARED ROOM TO TELEPORT  |  DRAG PAN  |  PINCH ZOOM"
		else:
			status_label.text = "CLICK A CLEARED ROOM TO TELEPORT  |  DRAG PAN  |  SCROLL ZOOM"
		status_label.modulate = Color(0.78, 0.88, 0.96, 0.92)
