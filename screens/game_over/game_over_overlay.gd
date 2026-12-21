class_name GameOverOverlay
extends CanvasLayer

signal signal_replay_requested()
signal signal_main_menu_requested()
signal signal_revive_commit()
signal signal_revive_finished()

enum Phase {
	HIDDEN,
	DEATH_ANIMATING,
	SHOWN,
	REVIVING,
}

const DIGITALIZE_SHADER: Shader = preload("res://screens/game_over/death_digitalize_screen.gdshader")
const REVIVE_SHIMMER_SHADER: Shader = preload("res://screens/game_over/revive_shimmer.gdshader")
const COLOR_PANEL_BG: Color = Color(0.08, 0.07, 0.12, 0.94)
const COLOR_CARD_BG: Color = Color(0.12, 0.11, 0.18, 0.96)
const COLOR_CRIMSON: Color = Color(0.92, 0.28, 0.36, 1.0)
const COLOR_GOLD: Color = Color(0.98, 0.80, 0.30, 1.0)
const COLOR_CYAN: Color = Color(0.34, 0.90, 1.0, 1.0)
const COLOR_EMERALD: Color = Color(0.32, 0.86, 0.56, 1.0)
const COLOR_MUTED: Color = Color(0.56, 0.54, 0.66, 1.0)
const COLOR_BORDER_IDLE: Color = Color(0.26, 0.24, 0.36, 1.0)

@export_group("Stage Nodes")
@export var backdrop: ColorRect
@export var death_stage: Node2D
@export var dropped_props_root: Node2D
@export var corpse_proxy: AnimatedSprite2D
@export var revive_particles: CPUParticles2D

@export_group("UI Layout")
@export var ui_root: Control
@export var content_box: VBoxContainer
@export var corpse_anchor: Control
@export var title_label: Label
@export var cause_panel: PanelContainer
@export var cause_icon: TextureRect
@export var cause_label: Label
@export var stats_grid: GridContainer
@export var time_value_label: Label
@export var coins_value_label: Label
@export var kills_value_label: Label
@export var bullets_value_label: Label
@export var buttons_container: BoxContainer
@export var continue_button: Button
@export var replay_button: Button
@export var main_menu_button: Button

@export_group("SFX")
@export var sfx_digitalize: AudioStreamPlayer
@export var sfx_item_bounce: AudioStreamPlayer
@export var sfx_reveal: AudioStreamPlayer
@export var sfx_confirm: AudioStreamPlayer
@export var sfx_item_recall: AudioStreamPlayer
@export var sfx_revive: AudioStreamPlayer

var phase: Phase = Phase.HIDDEN

var _digitalize_material: ShaderMaterial = null
var _shimmer_material: ShaderMaterial = null
var _shader_time: float = 0.0
var _player_screen_pos: Vector2 = Vector2.ZERO
var _world_ui_scale: Vector2 = Vector2.ONE
var _dropped_props: Array[DeathDroppedProp] = []
var _buttons_locked: bool = false
var _last_bounce_sfx_ms: int = 0
var _last_recall_sfx_ms: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 9
	visible = false

	_setup_materials()
	_setup_revive_particles()
	_style_ui()

	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)
	if replay_button != null:
		replay_button.pressed.connect(_on_replay_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)
	if ui_root != null:
		ui_root.resized.connect(_on_viewport_resized)

	_update_responsive_layout()


func is_active() -> bool:
	return phase != Phase.HIDDEN


func _process(delta: float) -> void:
	if phase == Phase.HIDDEN:
		return
	_shader_time += delta
	if _digitalize_material != null:
		_digitalize_material.set_shader_parameter("sweep_time", _shader_time)
		var vp_size: Vector2 = _get_ui_viewport_size()
		_digitalize_material.set_shader_parameter("viewport_size", vp_size)
	if _shimmer_material != null:
		_shimmer_material.set_shader_parameter("anim_time", _shader_time)


func start_death_sequence(player: Player, stats: RunStats, drop_items: Array[DeathDropItem]) -> void:
	if phase != Phase.HIDDEN:
		return
	phase = Phase.DEATH_ANIMATING
	_buttons_locked = true
	visible = true

	var vp_size: Vector2 = _get_ui_viewport_size()
	_player_screen_pos = Main.world_to_ui_position(player.global_position)
	if _player_screen_pos == Vector2.ZERO:
		_player_screen_pos = vp_size * 0.5
	_world_ui_scale = _compute_world_to_ui_scale(player)

	# Configure backdrop digitalize shader centered on the player's screen position.
	var player_uv: Vector2 = Vector2(
		clampf(_player_screen_pos.x / maxf(1.0, vp_size.x), 0.0, 1.0),
		clampf(_player_screen_pos.y / maxf(1.0, vp_size.y), 0.0, 1.0)
	)
	if backdrop != null:
		backdrop.visible = true
		backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	if _digitalize_material != null:
		_digitalize_material.set_shader_parameter("player_uv", player_uv)
		_digitalize_material.set_shader_parameter("viewport_size", vp_size)
		_digitalize_material.set_shader_parameter("progress", 0.0)

	# Prepare UI contents while keeping UI hidden until corpse lands at center-top.
	_populate_ui(stats)
	_update_responsive_layout()
	if ui_root != null:
		ui_root.visible = true
		ui_root.modulate.a = 0.0
		ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Setup player corpse proxy aligned pixel-for-pixel with the world player.
	_setup_corpse_proxy(player)
	_clear_dropped_props()
	if dropped_props_root != null:
		dropped_props_root.visible = true
		dropped_props_root.modulate.a = 1.0

	# Phase 1: Edge-to-player digitalize to black + player death animation + scattered item drops.
	_play_sfx(sfx_digitalize)
	_spawn_dropped_props(drop_items)
	if corpse_proxy != null:
		corpse_proxy.play(&"death")

	var digi_tween: Tween = create_tween()
	digi_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	digi_tween.tween_property(_digitalize_material, "shader_parameter/progress", 1.0, 0.92).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await digi_tween.finished

	if phase != Phase.DEATH_ANIMATING:
		return

	# Hold briefly so the player sees their fallen body and scattered items on the ground.
	await _wait_unpaused_timer(0.28)
	if phase != Phase.DEATH_ANIMATING:
		return

	# Wait a frame so UI layout containers resolve the exact CorpseAnchor position.
	await get_tree().process_frame
	if phase != Phase.DEATH_ANIMATING:
		return

	# Phase 2: Fade out scattered items while gliding the fallen player body to center-top of the UI.
	var anchor_center: Vector2 = _get_corpse_anchor_center()
	var target_scale: Vector2 = _get_corpse_showcase_scale()

	var glide_tween: Tween = create_tween()
	glide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	glide_tween.set_parallel(true)
	if dropped_props_root != null:
		glide_tween.tween_property(dropped_props_root, "modulate:a", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if corpse_proxy != null:
		glide_tween.tween_property(corpse_proxy, "global_position", anchor_center, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		glide_tween.tween_property(corpse_proxy, "scale", target_scale, 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await glide_tween.finished

	if phase != Phase.DEATH_ANIMATING:
		return

	# Phase 3: Reveal Game Over stats and buttons underneath the fallen player body.
	_play_sfx(sfx_reveal)
	if ui_root != null:
		ui_root.mouse_filter = Control.MOUSE_FILTER_STOP
		var reveal_tween: Tween = create_tween()
		reveal_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		reveal_tween.tween_property(ui_root, "modulate:a", 1.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await reveal_tween.finished

	if phase != Phase.DEATH_ANIMATING:
		return

	phase = Phase.SHOWN
	_buttons_locked = false
	_focus_primary_button()


func _start_revive_sequence() -> void:
	if phase != Phase.SHOWN:
		return
	phase = Phase.REVIVING
	_buttons_locked = true

	# Step 1: Fade out the Game Over UI panel.
	if ui_root != null:
		ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ui_fade: Tween = create_tween()
		ui_fade.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ui_fade.tween_property(ui_root, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await ui_fade.finished
		ui_root.visible = false

	# Step 2: Glide the fallen body back down to its exact arena position and reveal dropped items.
	var return_tween: Tween = create_tween()
	return_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return_tween.set_parallel(true)
	if corpse_proxy != null:
		return_tween.tween_property(corpse_proxy, "global_position", _player_screen_pos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		return_tween.tween_property(corpse_proxy, "scale", _world_ui_scale, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if dropped_props_root != null and not _dropped_props.is_empty():
		return_tween.tween_property(dropped_props_root, "modulate:a", 1.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await return_tween.finished

	# Step 3: Magnetically recall all dropped weapons, utility, and coins back into the player.
	if not _dropped_props.is_empty():
		var stagger: float = 0.035
		var recall_duration: float = 0.30
		for idx: int in range(_dropped_props.size()):
			var prop: DeathDroppedProp = _dropped_props[idx]
			if is_instance_valid(prop):
				prop.start_recall(_player_screen_pos, float(idx) * stagger, recall_duration)
		var total_recall_time: float = float(maxi(0, _dropped_props.size() - 1)) * stagger + recall_duration
		await _wait_unpaused_timer(total_recall_time)
	_clear_dropped_props()

	# Step 4: Radiant Gold + Cyan surge — shimmer sweep + reverse-death lift + particles + reverse digitalize!
	_play_sfx(sfx_revive)
	if revive_particles != null:
		revive_particles.global_position = _player_screen_pos
		revive_particles.restart()
		revive_particles.emitting = true

	if corpse_proxy != null:
		corpse_proxy.material = _shimmer_material
		if _shimmer_material != null:
			_shimmer_material.set_shader_parameter("shimmer_progress", -0.35)
			_shimmer_material.set_shader_parameter("aura_strength", 0.0)
			_shimmer_material.set_shader_parameter("flash_white", 0.0)
		corpse_proxy.play_backwards(&"death")

	var surge_tween: Tween = create_tween()
	surge_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	surge_tween.set_parallel(true)
	if _digitalize_material != null:
		surge_tween.tween_property(_digitalize_material, "shader_parameter/progress", 0.0, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _shimmer_material != null:
		surge_tween.tween_property(_shimmer_material, "shader_parameter/aura_strength", 0.95, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		surge_tween.tween_property(_shimmer_material, "shader_parameter/shimmer_progress", 1.35, 0.64).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		surge_tween.tween_property(_shimmer_material, "shader_parameter/flash_white", 0.72, 0.16).set_delay(0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		surge_tween.tween_property(_shimmer_material, "shader_parameter/flash_white", 0.0, 0.24).set_delay(0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if corpse_proxy != null:
		var lift_pos: Vector2 = _player_screen_pos + Vector2(0.0, -5.0 * _world_ui_scale.y)
		surge_tween.tween_property(corpse_proxy, "global_position", lift_pos, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		surge_tween.tween_property(corpse_proxy, "global_position", _player_screen_pos, 0.22).set_delay(0.26).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await surge_tween.finished

	# Step 5: Commit revive to the live world (unpauses, clears bullets, spawns world shockwave, restores HUD).
	signal_revive_commit.emit()

	# Clean up overlay immediately so the live player + world shockwave take over seamlessly.
	_reset_overlay()
	signal_revive_finished.emit()


func _reset_overlay() -> void:
	phase = Phase.HIDDEN
	_buttons_locked = false
	visible = false
	_clear_dropped_props()
	if backdrop != null:
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if corpse_proxy != null:
		corpse_proxy.stop()
		corpse_proxy.visible = false
		corpse_proxy.material = null
	if ui_root != null:
		ui_root.visible = false
		ui_root.modulate.a = 0.0
	if _digitalize_material != null:
		_digitalize_material.set_shader_parameter("progress", 0.0)


func _setup_materials() -> void:
	_digitalize_material = ShaderMaterial.new()
	_digitalize_material.shader = DIGITALIZE_SHADER
	_digitalize_material.set_shader_parameter("progress", 0.0)
	_digitalize_material.set_shader_parameter("pixel_size", 4.0)
	_digitalize_material.set_shader_parameter("edge_width", 0.14)
	if backdrop != null:
		backdrop.material = _digitalize_material

	_shimmer_material = ShaderMaterial.new()
	_shimmer_material.shader = REVIVE_SHIMMER_SHADER


func _setup_revive_particles() -> void:
	if revive_particles == null:
		return
	revive_particles.one_shot = true
	revive_particles.explosiveness = 0.65
	revive_particles.amount = 36
	revive_particles.lifetime = 0.72
	revive_particles.spread = 180.0
	revive_particles.initial_velocity_min = 38.0
	revive_particles.initial_velocity_max = 115.0
	revive_particles.damping_min = 70.0
	revive_particles.damping_max = 130.0
	revive_particles.gravity = Vector2(0.0, -32.0)
	revive_particles.scale_amount_min = 1.6
	revive_particles.scale_amount_max = 3.4
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.98, 0.90, 1.0), COLOR_GOLD, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.0)])
	revive_particles.color_ramp = grad


func _setup_corpse_proxy(player: Player) -> void:
	if corpse_proxy == null or player == null or player.animatedSprite2D == null:
		return
	corpse_proxy.sprite_frames = player.animatedSprite2D.sprite_frames
	corpse_proxy.flip_h = player.animatedSprite2D.flip_h
	corpse_proxy.global_position = _player_screen_pos
	corpse_proxy.scale = _world_ui_scale
	corpse_proxy.material = null
	corpse_proxy.modulate = Color.WHITE
	corpse_proxy.visible = true


func _spawn_dropped_props(items: Array[DeathDropItem]) -> void:
	if dropped_props_root == null or items.is_empty():
		return
	var total: int = items.size()
	var vp_size: Vector2 = _get_ui_viewport_size()
	var margin: float = 16.0
	var base_radius_x: float = 34.0 * maxf(0.8, _world_ui_scale.x)
	var base_radius_y: float = 24.0 * maxf(0.8, _world_ui_scale.y)
	var start_angle: float = randf_range(0.0, TAU)

	for idx: int in range(total):
		var item: DeathDropItem = items[idx]
		if item == null or item.texture == null:
			continue
		var angle: float = start_angle + (float(idx) / float(total)) * TAU + randf_range(-0.22, 0.22)
		var ring_mult: float = randf_range(0.82, 1.32) if item.is_coin else randf_range(0.75, 1.12)
		var offset: Vector2 = Vector2(cos(angle) * base_radius_x * ring_mult, sin(angle) * base_radius_y * ring_mult)
		var landing: Vector2 = Vector2(
			clampf(_player_screen_pos.x + offset.x, margin, maxf(margin, vp_size.x - margin)),
			clampf(_player_screen_pos.y + offset.y, margin, maxf(margin, vp_size.y - margin))
		)
		var prop: DeathDroppedProp = DeathDroppedProp.new()
		prop.process_mode = Node.PROCESS_MODE_ALWAYS
		dropped_props_root.add_child(prop)
		prop.setup(item, _world_ui_scale, _player_screen_pos, landing)
		prop.signal_bounced.connect(_on_prop_bounced)
		prop.signal_recalled.connect(_on_prop_recalled)
		_dropped_props.append(prop)


func _clear_dropped_props() -> void:
	for prop: DeathDroppedProp in _dropped_props:
		if is_instance_valid(prop):
			prop.queue_free()
	_dropped_props.clear()


func _populate_ui(stats: RunStats) -> void:
	var cause: DeathCause = stats.get_death_cause() if stats != null else DeathCause.create_unknown()
	if cause_label != null:
		cause_label.text = cause.get_display_text()
	if cause_icon != null:
		if cause.icon != null:
			cause_icon.texture = cause.icon
			cause_icon.visible = true
		else:
			cause_icon.texture = null
			cause_icon.visible = false

	if time_value_label != null:
		time_value_label.text = stats.format_time_played() if stats != null else "00:00"
	if coins_value_label != null:
		coins_value_label.text = str(stats.coins_gained if stats != null else 0)
	if kills_value_label != null:
		kills_value_label.text = str(stats.enemies_killed if stats != null else 0)
	if bullets_value_label != null:
		bullets_value_label.text = str(stats.bullets_shot if stats != null else 0)

	var can_cont: bool = stats != null and stats.can_continue() and Main.ad_service.is_continue_ad_available()
	if continue_button != null:
		continue_button.disabled = not can_cont
		if can_cont:
			continue_button.text = "▶ CONTINUE [AD]"
			_apply_button_style(continue_button, Color(0.76, 0.54, 0.14, 1.0), COLOR_GOLD, Color(0.08, 0.06, 0.04, 1.0))
		else:
			continue_button.text = "CONTINUE USED"
			_apply_button_style(continue_button, Color(0.11, 0.10, 0.15, 0.9), COLOR_BORDER_IDLE, COLOR_MUTED)


func _style_ui() -> void:
	if title_label != null:
		title_label.add_theme_color_override("font_color", COLOR_CRIMSON)
	if cause_panel != null:
		cause_panel.add_theme_stylebox_override("panel", _make_style(Color(0.16, 0.08, 0.12, 0.94), COLOR_CRIMSON, 1, 3, 8.0, 3.0))
	if stats_grid != null:
		for child: Node in stats_grid.get_children():
			if child is PanelContainer:
				(child as PanelContainer).add_theme_stylebox_override("panel", _make_style(COLOR_CARD_BG, COLOR_BORDER_IDLE, 1, 3, 6.0, 3.0))

	if replay_button != null:
		_apply_button_style(replay_button, Color(0.12, 0.24, 0.22, 1.0), COLOR_EMERALD, Color(0.90, 0.98, 0.94, 1.0))
	if main_menu_button != null:
		_apply_button_style(main_menu_button, COLOR_CARD_BG, COLOR_BORDER_IDLE, Color(0.84, 0.84, 0.92, 1.0))


func _apply_button_style(btn: Button, bg: Color, border: Color, text_col: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_style(bg, border, 1, 3, 8.0, 4.0))
	btn.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.12), border.lightened(0.22), 1, 3, 8.0, 4.0))
	btn.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.12), border, 1, 3, 8.0, 4.0))
	btn.add_theme_stylebox_override("disabled", _make_style(Color(0.09, 0.08, 0.12, 0.85), Color(0.20, 0.19, 0.27, 0.85), 1, 3, 8.0, 4.0))
	btn.add_theme_stylebox_override("focus", _make_style(bg.lightened(0.1), COLOR_CYAN, 2, 3, 8.0, 4.0))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", COLOR_MUTED)


func _make_style(bg: Color, border: Color, border_w: int = 1, radius: int = 3, pad_x: float = 6.0, pad_y: float = 3.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _update_responsive_layout() -> void:
	var vp_size: Vector2 = _get_ui_viewport_size()
	var is_portrait: bool = vp_size.y > vp_size.x
	if corpse_anchor != null:
		corpse_anchor.custom_minimum_size = Vector2(0.0, 56.0 if is_portrait else 38.0)
	if buttons_container != null:
		buttons_container.vertical = is_portrait
		buttons_container.add_theme_constant_override("separation", 6)
	if content_box != null:
		content_box.add_theme_constant_override("separation", 8 if is_portrait else 4)


func _on_viewport_resized() -> void:
	_update_responsive_layout()
	if phase == Phase.SHOWN and corpse_proxy != null:
		corpse_proxy.global_position = _get_corpse_anchor_center()
		corpse_proxy.scale = _get_corpse_showcase_scale()


func _focus_primary_button() -> void:
	if continue_button != null and continue_button.visible and not continue_button.disabled:
		continue_button.grab_focus()
	elif replay_button != null and replay_button.visible and not replay_button.disabled:
		replay_button.grab_focus()
	elif main_menu_button != null and main_menu_button.visible:
		main_menu_button.grab_focus()


func _get_ui_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		return vp.get_visible_rect().size
	return Vector2(448.0, 238.0)


func _compute_world_to_ui_scale(player: Player) -> Vector2:
	if player == null:
		return Vector2.ONE
	var game_vp: Viewport = player.get_viewport()
	var root_vp: Viewport = get_viewport()
	if game_vp == null or root_vp == null:
		return Vector2.ONE
	var game_size: Vector2 = game_vp.get_visible_rect().size
	var ui_size: Vector2 = root_vp.get_visible_rect().size
	if game_size.x <= 0.0 or game_size.y <= 0.0:
		return Vector2.ONE
	var zoom: Vector2 = Main.camera.zoom if is_instance_valid(Main.camera) else Vector2.ONE
	return Vector2((ui_size.x / game_size.x) * zoom.x, (ui_size.y / game_size.y) * zoom.y)


func _get_corpse_anchor_center() -> Vector2:
	if corpse_anchor != null:
		var rect: Rect2 = corpse_anchor.get_global_rect()
		return rect.position + rect.size * 0.5
	var vp_size: Vector2 = _get_ui_viewport_size()
	return Vector2(vp_size.x * 0.5, 32.0)


func _get_corpse_showcase_scale() -> Vector2:
	var factor: float = 1.35
	return Vector2(maxf(1.0, _world_ui_scale.x * factor), maxf(1.0, _world_ui_scale.y * factor))


func _wait_unpaused_timer(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _play_sfx(player_node: AudioStreamPlayer) -> void:
	if player_node != null and player_node.stream != null:
		player_node.play()


func _on_prop_bounced() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_bounce_sfx_ms < 55:
		return
	_last_bounce_sfx_ms = now_ms
	_play_sfx(sfx_item_bounce)


func _on_prop_recalled() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_recall_sfx_ms < 45:
		return
	_last_recall_sfx_ms = now_ms
	_play_sfx(sfx_item_recall)


func _on_continue_pressed() -> void:
	if _buttons_locked or phase != Phase.SHOWN:
		return
	if not Main.run_stats.can_continue():
		return
	_buttons_locked = true
	_play_sfx(sfx_confirm)
	Main.ad_service.request_continue_ad(_on_continue_ad_resolved)


func _on_continue_ad_resolved(rewarded: bool) -> void:
	if not rewarded:
		_buttons_locked = false
		return
	Main.run_stats.mark_continue_used()
	_start_revive_sequence()


func _on_replay_pressed() -> void:
	if _buttons_locked or phase != Phase.SHOWN:
		return
	_buttons_locked = true
	_play_sfx(sfx_confirm)
	_reset_overlay()
	signal_replay_requested.emit()


func _on_main_menu_pressed() -> void:
	if _buttons_locked or phase != Phase.SHOWN:
		return
	_buttons_locked = true
	_play_sfx(sfx_confirm)
	_reset_overlay()
	signal_main_menu_requested.emit()
