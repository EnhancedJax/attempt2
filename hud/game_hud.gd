class_name HUD extends Control


@export var minimap_generator : Control
@export var heart_container: HBoxContainer
@export var heart : Control
@export var weapon_texture: TextureRect
@export var utility_static_icon: TextureRect
@export var utility_joystick: UtilityJoystick
@export var coin_label: Label
@export var ammo_indicator : Label 
@export var ammo_indicator_bar : ProgressBar
@export var fps_label : Label
@export var action_texture : TextureRect
@export var boss_bar : Control
@export var boss_bar_progress : TextureProgressBar
@export var action_button : PanelContainer
@export var aim_stick : TouchJoystick
@export var display_margin : MarginContainer
@export var control_margin : MarginContainer
@export var stick_size : Vector2
@export var full_map: FullMapOverlay
@export var minimap_toggle_button: Button
const heart_full_texture = preload('res://hud/heart_full_color.tres')
const heart_half_texture = preload('res://hud/heart_half_color.tres')
const heart_empty_texture = preload('res://hud/heart_empty_color.tres')
const heart_full_shield_texture = preload('res://hud/heart_full_shield.tres')
const heart_half_shield_texture = preload('res://hud/heart_half_shield.tres')
const heart_empty_shield_texture = preload('res://hud/heart_empty_shield.tres')
var action_shoot_texture = preload("res://hud/shoot.png")
var action_interact_texture = preload("res://hud/interact.png")
const title = preload("res://hud/title/title.tscn")
var self_aim_setting : ggsSetting = preload("res://game_settings/self_aim.tres")
var display_margin_setting : ggsSetting = preload("res://game_settings/display_margin.tres")
var controls_margin_setting : ggsSetting = preload("res://game_settings/controls_margin.tres")

var current_max: int = 0  # store previous max health
var shield_active: bool = true  # track shield state

var _cache_player_max_health: int = 0
var _cache_player_health: int = 0

var _has_interactions : bool = false
var _minimap_touch_index: int = -1
var _ammo_reserve_label: Label = null

func _ready() -> void:
	Main.register_hud(self)
	Main.signal_interaction_changed.connect(_on_interaction_changed)
	Main.signal_player_room_cleared.connect(_on_player_room_cleared)
	Main.signal_player_room_changed.connect(_on_player_room_changed)
	GGS.setting_applied.connect(_on_setting_updated)
	if minimap_toggle_button != null:
		minimap_toggle_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if utility_joystick != null:
		utility_joystick.signal_aim_started.connect(_on_utility_aim_started)
		utility_joystick.signal_aim_updated.connect(_on_utility_aim_updated)
		utility_joystick.signal_aim_released.connect(_on_utility_aim_released)
		utility_joystick.signal_secondary_pressed.connect(_on_utility_secondary_pressed)
	_setup_ammo_reserve_label()
	_update_initial_settings()


func _setup_ammo_reserve_label() -> void:
	if ammo_indicator == null or _ammo_reserve_label != null:
		return
	var parent_node: Node = ammo_indicator.get_parent()
	if parent_node == null:
		return
	_ammo_reserve_label = Label.new()
	_ammo_reserve_label.name = "AmmoReserveLabel"
	_ammo_reserve_label.z_index = 1001
	_ammo_reserve_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_reserve_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_ammo_reserve_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ammo_reserve_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_ammo_reserve_label.add_theme_font_size_override("font_size", 7)
	_ammo_reserve_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_ammo_reserve_label.add_theme_constant_override("outline_size", 2)
	parent_node.add_child(_ammo_reserve_label)
	_ammo_reserve_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ammo_reserve_label.offset_left = -48.0
	_ammo_reserve_label.offset_right = 48.0
	_ammo_reserve_label.offset_top = -22.0
	_ammo_reserve_label.offset_bottom = -11.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		reset_touch_controls()


func reset_touch_controls() -> void:
	_minimap_touch_index = -1
	if utility_joystick != null:
		utility_joystick.cancel_interaction()
	if action_button != null and action_button.has_method("release_touch"):
		action_button.call("release_touch")
	var btn_script: Script = load("res://hud/button.gd") as Script
	if btn_script != null:
		btn_script.call("release_all_active_buttons")
	if aim_stick != null and aim_stick.has_method("_reset"):
		aim_stick.call("_reset")
	var left_stick: Node = get_node_or_null("ControlMargin/LeftJoystickPositioner/Virtual Joystick")
	if left_stick != null and left_stick.has_method("_reset"):
		left_stick.call("_reset")


func _input(event: InputEvent) -> void:
	if get_tree().paused or Main.is_paused or not is_visible_in_tree():
		return
	if minimap_toggle_button == null or full_map == null or full_map.is_open():
		return
	if is_instance_valid(Main.control) and "is_transitioning" in Main.control and bool(Main.control.get("is_transitioning")):
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		_handle_minimap_pointer(touch.index, touch.pressed, touch.position)
	elif event is InputEventMouseButton:
		if not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_handle_minimap_pointer(0, mb.pressed, mb.position)


func _handle_minimap_pointer(pointer_index: int, pressed: bool, pointer_pos: Vector2) -> void:
	var local_pos: Vector2 = minimap_toggle_button.get_global_transform_with_canvas().affine_inverse() * pointer_pos
	var inside: bool = Rect2(Vector2.ZERO, minimap_toggle_button.size).has_point(local_pos)
	if pressed:
		if inside and _minimap_touch_index == -1:
			_minimap_touch_index = pointer_index
			get_viewport().set_input_as_handled()
	elif pointer_index == _minimap_touch_index:
		_minimap_touch_index = -1
		if inside:
			_on_minimap_toggle_pressed()
		get_viewport().set_input_as_handled()

func _update_initial_settings():
	_update_margins(display_margin, GGS.get_value_state(display_margin_setting))
	_update_margins(control_margin, GGS.get_value_state(controls_margin_setting))
	_update_aim_stick(GGS.get_value_state(self_aim_setting))

func _on_setting_updated(setting: ggsSetting, value: Variant):
	if setting == self_aim_setting:
		_update_aim_stick(value)
	elif setting == display_margin_setting:
		_update_margins(display_margin, value)
	elif setting == controls_margin_setting:
		_update_margins(control_margin, value)

func _process(_delta: float) -> void:
	fps_label.text = "FPS: %d" % Engine.get_frames_per_second()

func _on_interaction_changed(i: Interaction):
	if i == null:
		action_texture.texture = action_shoot_texture
		_has_interactions = false
	else:
		action_texture.texture = action_interact_texture
		_has_interactions = true
	_update_aim_stick(GGS.get_value_state(self_aim_setting))

func _update_margins(container: MarginContainer, size: int):
	container.add_theme_constant_override("margin_top", size)
	container.add_theme_constant_override("margin_left", size)
	container.add_theme_constant_override("margin_bottom", size)
	container.add_theme_constant_override("margin_right", size)

func _update_aim_stick(is_self_aim: bool):
	if _has_interactions:
		action_button.visible = true
		action_button.process_mode = Node.PROCESS_MODE_INHERIT
		_display_aim_stick(false)
	else:
		var show_action: bool = not is_self_aim
		action_button.visible = show_action
		action_button.process_mode = Node.PROCESS_MODE_INHERIT if show_action else Node.PROCESS_MODE_DISABLED
		if not show_action and action_button.has_method("release_touch"):
			action_button.call("release_touch")
		_display_aim_stick(is_self_aim)

func _display_aim_stick(display: bool):
	if display:
		aim_stick.visible = true
		aim_stick.process_mode = Node.PROCESS_MODE_INHERIT
		aim_stick.size = stick_size
	else:
		if aim_stick.has_method("_reset"):
			aim_stick.call("_reset")
		aim_stick.visible = false
		aim_stick.process_mode = Node.PROCESS_MODE_DISABLED
		aim_stick.size = Vector2.ZERO

func register_boss(boss: BossBase):
	print('Registrating boss:', boss)
	boss_bar.visible = true
	boss.signal_boss_health_deducted.connect(_on_boss_health_deducted)
	boss.signal_boss_health_depleted.connect(_on_boss_health_depleted)

func deregister_boss(boss: BossBase):
	print('Deregistrating boss:', boss)
	boss_bar.visible = false
	boss.signal_boss_health_deducted.disconnect(_on_boss_health_deducted)
	boss.signal_boss_health_depleted.disconnect(_on_boss_health_depleted)

func _on_boss_health_deducted(value:int,max:int):
	boss_bar_progress.max_value = max
	boss_bar_progress.value = value

func _on_boss_health_depleted():
	pass
	
func update_health(value: int = 1, max: int = 1):
	if _cache_player_health and _cache_player_health > value:
		$AnimationPlayer.play("hit")
	_cache_player_health = value
	_cache_player_max_health = max
	if value <= 1:
		$HealthWarn.visible = true
	else:
		$HealthWarn.visible = false
	# Update hearts if max changed
	if max != current_max:
		var hearts_needed = int(ceil(max / 2.0))
		var current_hearts = heart_container.get_child_count()
		# Add new hearts if fewer than needed
		while current_hearts < hearts_needed:
			var new_heart = heart.duplicate()
			heart_container.add_child(new_heart)
			current_hearts += 1
		# Remove hearts if more than needed
		while current_hearts > hearts_needed:
			heart_container.get_child(current_hearts - 1).queue_free()
			current_hearts -= 1
		current_max = max
	
	# Update each heart's appearance based on current value
	for i in range(heart_container.get_child_count()):
		var hp_in_heart = clamp(value - (i * 2), 0, 2)
		var heart_node = heart_container.get_child(i)
		var icon = heart_node.get_child(0)
		if shield_active:
			if hp_in_heart == 2:
				icon.texture = heart_full_shield_texture
			elif hp_in_heart == 1:
				icon.texture = heart_half_shield_texture
			else:
				icon.texture = heart_empty_shield_texture
		else:
			if hp_in_heart == 2:
				icon.texture = heart_full_texture
			elif hp_in_heart == 1:
				icon.texture = heart_half_texture
			else:
				icon.texture = heart_empty_texture

func update_equipped_weapon(weapon: Lookup.WeaponType):
	weapon_texture.texture = Lookup.get_weapon_texture(-1, weapon)

func update_equipped_utility(utility: Lookup.UtilityType) -> void:
	var tex: Texture2D = Lookup.get_utility_texture(-1, utility) if utility != null else null
	if utility_static_icon != null:
		utility_static_icon.texture = tex
		utility_static_icon.visible = tex != null
	if utility_joystick != null:
		utility_joystick.set_utility_equipped(utility != null, tex)

func update_utility_charges(current: int, maximum: int, refill_progress: float) -> void:
	if utility_joystick != null:
		utility_joystick.set_charges(current, maximum, refill_progress)

func update_utility_secondary(is_secondary: bool, action_label: String) -> void:
	if utility_joystick != null:
		utility_joystick.set_secondary_mode(is_secondary, action_label)

func update_utility_cooldown(remaining: float, duration: float) -> void:
	if utility_joystick != null:
		utility_joystick.set_cooldown(remaining, duration)

func _on_utility_aim_started() -> void:
	if Main.player != null:
		Main.player.on_utility_aim_started()

func _on_utility_aim_updated(aim_vector: Vector2) -> void:
	if Main.player != null:
		Main.player.on_utility_aim_updated(aim_vector)

func _on_utility_aim_released(aim_vector: Vector2) -> void:
	if Main.player != null:
		Main.player.on_utility_aim_released(aim_vector)

func _on_utility_secondary_pressed() -> void:
	if Main.player != null:
		Main.player.on_utility_secondary_pressed()

func show_title(str: String):
	var scene = title.instantiate()
	scene.set_text(str)
	add_child(scene)

func update_coins(amount: int):
	coin_label.text = 'Coins: ' + str(amount)

func update_shield(is_active: bool):
	shield_active = is_active
	update_health(_cache_player_health, _cache_player_max_health)

func update_ammo(count: int, max_mag: int, reserve: int = -1, max_ammo: int = -1) -> void:
	var safe_max: int = maxi(1, max_mag)
	ammo_indicator_bar.max_value = safe_max
	ammo_indicator_bar.value = clampi(count, 0, safe_max)
	ammo_indicator.text = "/".repeat(mini(safe_max, 30))
	ammo_indicator_bar.size = ammo_indicator.get_minimum_size()
	ammo_indicator_bar.position.x = (ammo_indicator.size.x - ammo_indicator_bar.size.x) / 2.0

	if _ammo_reserve_label != null:
		if max_ammo <= 0 or reserve < 0:
			_ammo_reserve_label.text = "%d / INF" % [maxi(0, count)]
			_ammo_reserve_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.92))
		else:
			var total_left: int = maxi(0, count) + maxi(0, reserve)
			if total_left <= 0:
				_ammo_reserve_label.text = "EMPTY (0/%d)" % [max_ammo]
				_ammo_reserve_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.3, 1.0))
			else:
				_ammo_reserve_label.text = "%d / %d" % [maxi(0, count), maxi(0, reserve)]
				var ratio: float = float(total_left) / float(maxi(1, max_ammo))
				if ratio <= 0.25:
					_ammo_reserve_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.28, 1.0))
				else:
					_ammo_reserve_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 0.95))

func draw_minimap(n):
	minimap_generator.draw_minimap(n)

func update_minimap(id):
	minimap_generator.update_minimap(id)
	if full_map != null:
		full_map.on_room_entered(id)

func setup_full_map(rooms: Array[Dungen.Room], room_scenes: Array[RoomBase], drawer: DungeonCorridorDrawer) -> void:
	if full_map != null:
		full_map.setup_floor(rooms, room_scenes, drawer)

func clear_full_map() -> void:
	if full_map != null:
		full_map.clear_floor()

func is_full_map_open() -> bool:
	return full_map != null and full_map.is_open()

func close_full_map() -> void:
	if full_map != null:
		full_map.close_map()

func _on_minimap_toggle_pressed() -> void:
	if full_map != null:
		full_map.toggle_from_minimap()

func _on_player_room_cleared():
	$AnimationPlayer.play_backwards("room_enter")
	if full_map != null:
		full_map.on_room_cleared()

func _on_player_room_changed(r: RoomBase):
	if r.room_state != 2 and not r.is_peaceful_room:
		$AnimationPlayer.play("room_enter")

func _on_button_pressed() -> void:
	pass # Replace with function body.
