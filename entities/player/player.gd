class_name Player extends EntityBase

const COIN_DROP_TEXTURE: Texture2D = preload("res://scenes/coin/Coin.png")
const REVIVE_SHIMMER_SHADER: Shader = preload("res://screens/game_over/revive_shimmer.gdshader")

# Inventory: each element is the weapon ID. If the same ID appears twice, the player owns two separate instances.
var weapons : Array[int] = [0]
var equipped_weapon_index : int = 0
var max_weapons_count : int = 2

@export_group("Utility")
@export var initial_utility_id: int = 4
var equipped_utility_id: int = -1
var utility_node: UtilityBase = null

var is_holding_down_fire : bool = false
var is_just_pressed_fire : bool = false
var _can_hold_down_fire : bool = true

@onready var label : Label = $Label
@onready var label_timeout : Timer = $LabelTimeout
@onready var invincibility_timer: Timer = $InvincibilityTimer
@onready var reload_progress_bar: ProgressBar = $ReloadIndicator/ProgressBar
@onready var shield_timer : Timer = $ShieldTimer
@onready var aim_arrow: UtilityAimArrow = $UtilityAimArrow
@onready var grapple_slide_state: PlayerGrappleSlide = $StateMachine/GrappleSlide
@onready var _body_collider: CollisionShape2D = $CollisionShape2D
var self_aim_setting : ggsSetting = preload("res://game_settings/self_aim.tres")

var _is_impulse_phasing: bool = false
var _impulse_phase_timer: float = 0.0
var _impulse_phase_elapsed: float = 0.0
var _impulse_last_safe_pos: Vector2 = Vector2.ZERO
var _impulse_has_safe_pos: bool = false
var _impulse_phase_travel_dir: Vector2 = Vector2.ZERO
var _is_slide_dodging: bool = false
var _is_grapple_dodging: bool = false
var _grapple_dodge_grace_timer: float = 0.0

# Changed: cache for weapon nodes as an array wherein each slot corresponds to an inventory slot.
var weapon_nodes: Array[WeaponBase] = []

# Reference to the currently active weapon node.
var reload_duration: float = 0
var reload_timer: float = 0
var is_reloading: bool = false

var _last_aiming_at : Vector2 = Vector2.ZERO
var _last_aiming_direction : Vector2 = Vector2.ZERO
var is_shield_active : bool = true
var last_hit_death_cause: DeathCause = null
var _default_invincibility_wait_time: float = 0.6
var _revive_aura_material: ShaderMaterial = null
var _pre_revive_sprite_material: Material = null
var _revive_aura_time: float = 0.0

signal signal_weapon_equipped()
signal signal_player_death()

func _ready():
	super._ready()
	Main.register_player(self)
	# Apply Home Screen Arsenal loadout
	var selected_weapons: Array[int] = Lookup.get_selected_loadout_weapons()
	if not selected_weapons.is_empty():
		weapons = selected_weapons
	equipped_weapon_index = 0
	if equipped_weapon_index < weapons.size():
		equip_weapon(weapons[equipped_weapon_index])

	var selected_utility: int = Lookup.get_selected_loadout_utility()
	var start_util_id: int = selected_utility if selected_utility >= 0 else initial_utility_id
	if start_util_id >= 0:
		var init_util: Lookup.UtilityType = Lookup.get_utility(start_util_id)
		if init_util != null and init_util.scene != null:
			equip_utility(start_util_id)
	
	_default_invincibility_wait_time = invincibility_timer.wait_time
	invincibility_timer.timeout.connect(_on_invincibility_timeout)
	label.visible = false
	label_timeout.timeout.connect(handle_label_timeout)
	shield_timer.timeout.connect(handle_shield_timeout)
	reload_progress_bar.visible = false
	
	Main.signal_debug_mode_changed.connect(self._on_debug_mode_changed)
	Main.signal_r_hud.connect(_sync_utility_ui)
	_health.signal_health_healed.connect(_on_health_healed)
	_on_debug_mode_changed()

func _on_debug_mode_changed() -> void:
	if _is_impulse_phasing:
		return
	if Main.IS_DEBUG_MODE:
		self.set_collision_mask_value(1, false)
	else:
		self.set_collision_mask_value(1, true)

func _physics_process(delta: float) -> void:
	if _grapple_dodge_grace_timer > 0.0:
		_grapple_dodge_grace_timer = maxf(0.0, _grapple_dodge_grace_timer - delta)
		if _grapple_dodge_grace_timer <= 0.0:
			_sync_bullet_dodge_mask()
	if _is_impulse_phasing:
		if impulse_velocity.length_squared() > 4.0:
			_impulse_phase_travel_dir = impulse_velocity.normalized()
		var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		if _is_valid_landing_position(space_state, global_position):
			_impulse_last_safe_pos = global_position
			_impulse_has_safe_pos = true
		elif not _is_within_playable_bounds(global_position):
			_clamp_back_in_bounds()
		_impulse_phase_timer -= delta
		_impulse_phase_elapsed += delta
		var speed_too_low: bool = _impulse_phase_elapsed > 0.14 and impulse_velocity.length() < 28.0
		if _impulse_phase_timer <= 0.0 or speed_too_low:
			_end_impulse_phase()
	elif not is_dead:
		var dm: DungeonManager = Main.dungeon_manager
		if dm == null or dm.is_world_point_on_playable_floor(global_position):
			_impulse_last_safe_pos = global_position
			_impulse_has_safe_pos = true

func _process(delta: float) -> void:
	if is_dead:
		return
	if _revive_aura_material != null:
		_revive_aura_time += delta
		_revive_aura_material.set_shader_parameter("anim_time", _revive_aura_time)
	super._process(delta)
	if weapon_node:
		_handle_weapon_update(delta)
	
	_handle_fire_input()
	if GGS.get_value_state(self_aim_setting):
		_handle_self_aim_fire_input()
	_handle_weapon_switch()
	_handle_reload_input()

func _handle_weapon_update(delta: float) -> void:
	var aim_pos = get_aim_position()
	weapon_node.update_sprite_flip(aim_pos)
	
	if is_reloading:
		_update_reload_progress(delta)

func _update_reload_progress(delta: float) -> void:
	reload_timer += delta
	var progress = (reload_timer / reload_duration) * 100
	reload_progress_bar.value = progress
	
	if reload_timer >= reload_duration:
		is_reloading = false
		reload_progress_bar.value = 0
		reload_progress_bar.visible = false
		weapon_node.call_finish_reload()

func _handle_fire_input() -> void:
	if Input.is_action_just_pressed("fire"):
		if Main.interactions.size() > 0:
			Main.call_topmost_interaction()
			_can_hold_down_fire = false
		else:
			is_just_pressed_fire = true
	elif Input.is_action_just_released("fire"):
		is_just_pressed_fire = false
		_can_hold_down_fire = true
	
	is_holding_down_fire = Input.is_action_pressed("fire") and _can_hold_down_fire

func _handle_self_aim_fire_input() -> void:
	var aim_vec = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if aim_vec != Vector2.ZERO:
		is_holding_down_fire = _can_hold_down_fire

func _handle_weapon_switch() -> void:
	if Input.is_action_just_pressed("switch_weapon") and weapons.size() > 1:
		var next_weapon = (equipped_weapon_index + 1) % weapons.size()
		equipped_weapon_index = next_weapon
		equip_weapon(weapons[equipped_weapon_index])

func _handle_reload_input() -> void:
	if Input.is_action_just_pressed("reload") and weapon_node and weapon_node.can_start_reload():
		weapon_node.call_reload()

func get_aim_position() -> Vector2:
	# Self-aim mode: aim based on aim_* actions, 64px from the player.
	if GGS.get_value_state(self_aim_setting):
		var aim_vec = Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
		if aim_vec != Vector2.ZERO:
			_last_aiming_direction = aim_vec.normalized() * 64
		return self.global_position + _last_aiming_direction
	
	if Main.player_autoaim_target:
		_last_aiming_at = Main.player_autoaim_target.global_position
	else:
		var input_vector = Input.get_vector("left", "right", "up", "down")
		if input_vector != Vector2.ZERO:
			_last_aiming_at = input_vector.normalized() * 1000 + self.global_position
	
	#if is_reloading:
		## During reload, project last aiming at to horizontal line
		#var direction = (_last_aiming_at - self.global_position)
		#return self.global_position + Vector2(direction.x, 0).normalized() * 1000
	
	return _last_aiming_at

func _on_weapon_did_use(kickback_vector: Vector2):
	super._on_weapon_did_use(kickback_vector)
	_update_ui_ammo()

func _on_weapon_reloading(duration: float):
	is_reloading = true
	reload_duration = duration
	reload_timer = 0
	reload_progress_bar.visible = true
	reload_progress_bar.value = 0
	label.visible = false
	label_timeout.stop()

func _on_weapon_did_reload():
	_update_ui_ammo()
	label.visible = true
	label_timeout.start()

func _on_hitbox_hit(attack: AttackBase):
	if is_dead or is_invincible:
		return
	
	# Apply knockback force
	apply_force(attack.knockback_vector)
	
	Main.camera.apply_shake(15)

	# Handle shield mechanic
	if is_shield_active:
		$CPUParticles2D.emitting = true
		is_shield_active = false
		shield_timer.start()
		Main.update_shield_ui(false)
		#animationPlayer.play("take_attack")
		SoundManager.play('player', 'shield_crack')
	else:
		last_hit_death_cause = attack.death_cause.duplicate_cause() if attack.death_cause != null else null
		shield_timer.start()
		_health.take_damage(attack.damage)

	# Start brief invincibility
	if not is_dead:
		is_invincible = true
		invincibility_timer.wait_time = _default_invincibility_wait_time
		invincibility_timer.start()
	

func _on_health_deducted(health: int, max_health: int):
	super._on_health_deducted(health, max_health)
	Main.update_health_ui()

func _on_health_healed(health: int, max_health: int):
	Main.update_health_ui()

# Overrides base class implementation
# This function now uses the equipped_weapon_index to cache/reuse a weapon node.
func equip_weapon(weapon_id: int) -> Lookup.WeaponType:
	if is_reloading and weapon_node:
		weapon_node.call_stop_reload()
		is_reloading = false
		reload_progress_bar.visible = false
		reload_progress_bar.value = 0
	
	var weapon = Lookup.get_weapon(weapon_id, is_ally)
	
	# If a previous weapon is equipped, disable its node.
	if weapon_node:
		weapon_node.visible = false
	
	# Use the node found in the corresponding inventory slot if it exists.
	if equipped_weapon_index < weapon_nodes.size() and weapon_nodes[equipped_weapon_index] != null:
		weapon_node = weapon_nodes[equipped_weapon_index]
		weapon_node.visible = true
	else:
		# Instantiate weapon node and save it in the same index as the inventory slot.
		weapon_node = weapon.scene.instantiate()
		weapon_node.signal_weapon_did_use.connect(_on_weapon_did_use)
		weapon_node.signal_weapon_reloading.connect(_on_weapon_reloading)
		weapon_node.signal_weapon_did_reload.connect(_on_weapon_did_reload)
		weapon_node.position = weaponOrigin.position
		weapon_node.visible = true
		add_child(weapon_node)
		# Save or extend the weapon_nodes array to ensure we store this node per inventory slot.
		if equipped_weapon_index < weapon_nodes.size():
			weapon_nodes[equipped_weapon_index] = weapon_node
		else:
			weapon_nodes.append(weapon_node)
	
	# update UI and label
	weapon_node.ensure_ammo_initialized()
	label.visible = true
	label.text = weapon.name
	label_timeout.start()
	Main.signal_player_equipped_weapon.emit(weapon_node)
	Main.update_equipped_weapon_ui(weapon)
	_update_ui_ammo()
	return weapon

func handle_label_timeout():
	label.visible = false
	label.text = ""
	label_timeout.stop()

func handle_shield_timeout():
	SoundManager.play('player', 'shield_recharge')
	is_shield_active = true
	$ShieldRegenerationParticle2D.emitting = true
	shield_timer.stop()
	Main.update_shield_ui(true)

func do_die() -> void:
	Main.record_player_death_cause(last_hit_death_cause)
	cancel_active_utility()
	clear_bullet_dodge()
	is_reloading = false
	reload_progress_bar.visible = false
	reload_progress_bar.value = 0.0
	is_just_pressed_fire = false
	is_holding_down_fire = false
	shield_timer.stop()
	invincibility_timer.stop()
	is_invincible = false
	_clear_revive_aura()
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", false)
	SoundManager.play('player', 'death')
	signal_player_death.emit()


func collect_death_drop_items() -> Array[DeathDropItem]:
	var items: Array[DeathDropItem] = []
	for weapon_id: int in weapons:
		var tex: Texture2D = Lookup.get_weapon_texture(weapon_id)
		if tex != null:
			items.append(DeathDropItem.new(tex, 1.0, false))

	if equipped_utility_id >= 0:
		var util_tex: Texture2D = Lookup.get_utility_texture(equipped_utility_id)
		if util_tex != null:
			items.append(DeathDropItem.new(util_tex, 0.95, false))

	var coin_burst_count: int = clampi(Main.coins, 0, 10)
	for _i: int in range(coin_burst_count):
		items.append(DeathDropItem.new(COIN_DROP_TEXTURE, 0.9, true, Color(1.0, 0.94, 0.72, 1.0)))

	_append_extra_death_drops(items)
	return items


## Extensible hook for future tokens, passives, or relic drops on death.
func _append_extra_death_drops(_items: Array[DeathDropItem]) -> void:
	pass


func revive(invincibility_duration: float = 2.5) -> void:
	is_dead = false
	last_hit_death_cause = null
	process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	visible = true
	velocity = Vector2.ZERO
	extra_velocity = Vector2.ZERO
	impulse_velocity = Vector2.ZERO
	is_just_pressed_fire = false
	is_holding_down_fire = false
	_can_hold_down_fire = true

	_health.restore_full()
	is_shield_active = true
	shield_timer.stop()
	Main.update_shield_ui(true)
	Main.update_health_ui()

	if animatedSprite2D != null:
		animatedSprite2D.visible = true
		animatedSprite2D.play(&"idle")

	var sm: StateMachine = get_node_or_null("StateMachine") as StateMachine
	if sm != null:
		sm.process_mode = Node.PROCESS_MODE_INHERIT
		if sm.current_state != null:
			sm.on_child_transition(sm.current_state, "Idle")

	if equipped_weapon_index < weapon_nodes.size() and weapon_nodes[equipped_weapon_index] != null:
		weapon_node = weapon_nodes[equipped_weapon_index]
		weapon_node.visible = true
		_update_ui_ammo()
	elif equipped_weapon_index < weapons.size():
		equip_weapon(weapons[equipped_weapon_index])

	if _hurtbox != null:
		_hurtbox.monitoring = true
	_sync_bullet_dodge_mask()

	_apply_revive_aura()
	is_invincible = true
	invincibility_timer.stop()
	invincibility_timer.wait_time = maxf(_default_invincibility_wait_time, invincibility_duration)
	invincibility_timer.start()


func _on_invincibility_timeout() -> void:
	is_invincible = false
	invincibility_timer.wait_time = _default_invincibility_wait_time
	_clear_revive_aura()


func _apply_revive_aura() -> void:
	if animatedSprite2D == null:
		return
	if _revive_aura_material == null:
		_pre_revive_sprite_material = animatedSprite2D.material
	_revive_aura_material = ShaderMaterial.new()
	_revive_aura_material.shader = REVIVE_SHIMMER_SHADER
	_revive_aura_material.set_shader_parameter("shimmer_progress", -0.3)
	_revive_aura_material.set_shader_parameter("aura_strength", 0.72)
	_revive_aura_material.set_shader_parameter("flash_white", 0.35)
	_revive_aura_time = 0.0
	animatedSprite2D.material = _revive_aura_material

	var aura_tween: Tween = create_tween()
	aura_tween.set_parallel(true)
	aura_tween.tween_property(_revive_aura_material, "shader_parameter/shimmer_progress", 1.35, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	aura_tween.tween_property(_revive_aura_material, "shader_parameter/flash_white", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	aura_tween.tween_property(_revive_aura_material, "shader_parameter/aura_strength", 0.25, 0.65).set_delay(0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _clear_revive_aura() -> void:
	if _revive_aura_material != null and animatedSprite2D != null:
		animatedSprite2D.material = _pre_revive_sprite_material
	_revive_aura_material = null
	_pre_revive_sprite_material = null


func set_slide_bullet_dodge(active: bool) -> void:
	_is_slide_dodging = active
	_sync_bullet_dodge_mask()


func set_grapple_bullet_dodge(active: bool, grace_duration: float = 0.0) -> void:
	_is_grapple_dodging = active
	if active:
		_grapple_dodge_grace_timer = 0.0
	elif grace_duration > 0.0:
		_grapple_dodge_grace_timer = maxf(_grapple_dodge_grace_timer, grace_duration)
	else:
		_grapple_dodge_grace_timer = 0.0
	_sync_bullet_dodge_mask()


func clear_bullet_dodge() -> void:
	_is_slide_dodging = false
	_is_grapple_dodging = false
	_grapple_dodge_grace_timer = 0.0
	_sync_bullet_dodge_mask()


func _sync_bullet_dodge_mask() -> void:
	if _hurtbox == null:
		return
	var is_dodging: bool = _is_slide_dodging or _is_grapple_dodging or _grapple_dodge_grace_timer > 0.0
	_hurtbox.set_collision_mask_value(2, not is_dodging)

func pickup_weapon(weapon_id: int) -> int:
	"""
	Picks up a weapon and returns the weapon that was dropped.
	"""
	if weapons.size() == max_weapons_count:
		var dropped_weapon = weapons[equipped_weapon_index]
		weapons.remove_at(equipped_weapon_index)
		# Insert the new weapon in the same slot.
		weapons.insert(equipped_weapon_index, weapon_id)
		# If the dropped weapon held a node, free it.
		if equipped_weapon_index < weapon_nodes.size():
			if weapon_nodes[equipped_weapon_index]:
				weapon_nodes[equipped_weapon_index].queue_free()
				weapon_nodes[equipped_weapon_index] = null
		equip_weapon(weapon_id)
		return dropped_weapon
	else:
		weapons.push_back(weapon_id)
		equipped_weapon_index = weapons.size() - 1
		equip_weapon(weapon_id)
		return -1

func _update_ui_ammo() -> void:
	if weapon_node == null:
		return
	weapon_node.ensure_ammo_initialized()
	Main.update_ammo_ui(weapon_node.mag_count, weapon_node.mag_size, weapon_node.reserve_ammo, weapon_node.max_ammo)


func show_status_label(text_value: String) -> void:
	if label == null or label_timeout == null:
		return
	label.text = text_value
	label.visible = true
	label_timeout.start()


func _ensure_all_weapon_nodes_ready() -> void:
	for idx: int in range(weapons.size()):
		if idx < weapon_nodes.size() and weapon_nodes[idx] != null:
			weapon_nodes[idx].ensure_ammo_initialized()


func can_pickup_ammo() -> bool:
	_ensure_all_weapon_nodes_ready()
	for w: WeaponBase in weapon_nodes:
		if w != null and not w.is_infinite_ammo() and not w.is_ammo_full():
			return true
	return false


func get_lowest_ammo_ratio() -> float:
	_ensure_all_weapon_nodes_ready()
	var lowest: float = 1.0
	for w: WeaponBase in weapon_nodes:
		if w != null and not w.is_infinite_ammo():
			lowest = minf(lowest, w.get_ammo_ratio())
	return lowest


func pickup_ammo(is_full_ammo: bool = false) -> bool:
	_ensure_all_weapon_nodes_ready()
	if not can_pickup_ammo():
		return false

	var active_weapon: WeaponBase = weapon_node as WeaponBase
	var total_added: int = 0

	if is_full_ammo:
		# Classic Gungeon Green Ammo Box: 100% refill for active gun (or fallback to another depleted gun).
		var target_weapon: WeaponBase = null
		if active_weapon != null and not active_weapon.is_infinite_ammo() and not active_weapon.is_ammo_full():
			target_weapon = active_weapon
		else:
			for w: WeaponBase in weapon_nodes:
				if w != null and not w.is_infinite_ammo() and not w.is_ammo_full():
					target_weapon = w
					break
		if target_weapon != null:
			total_added = target_weapon.refill_ammo_full()
		if total_added > 0:
			show_status_label("MAX AMMO!")
	else:
		# Classic Gungeon Spread Ammo Box: 50% refill for active (or most depleted) + 20% for all other guns.
		var primary_target: WeaponBase = null
		if active_weapon != null and not active_weapon.is_infinite_ammo() and not active_weapon.is_ammo_full():
			primary_target = active_weapon
		else:
			var lowest_ratio: float = 2.0
			for w: WeaponBase in weapon_nodes:
				if w != null and not w.is_infinite_ammo() and not w.is_ammo_full():
					var ratio: float = w.get_ammo_ratio()
					if ratio < lowest_ratio:
						lowest_ratio = ratio
						primary_target = w

		for w: WeaponBase in weapon_nodes:
			if w == null or w.is_infinite_ammo() or w.is_ammo_full():
				continue
			if w == primary_target:
				total_added += w.refill_ammo_fraction(0.5)
			else:
				total_added += w.refill_ammo_fraction(0.2)
		if total_added > 0:
			show_status_label("+AMMO")

	if total_added > 0:
		_update_ui_ammo()
		return true
	return false

func pickup_heart(is_full_heart: bool = true) -> void:
	_health.heal(2 if is_full_heart else 1)

# /* ------------ Utilities ----------- */

func equip_utility(utility_id: int) -> Lookup.UtilityType:
	var utility: Lookup.UtilityType = Lookup.get_utility(utility_id)
	if utility == null or utility.scene == null:
		return null

	if utility_node != null:
		utility_node.on_unequip()
		utility_node.queue_free()
		utility_node = null

	equipped_utility_id = utility_id
	utility_node = utility.scene.instantiate() as UtilityBase
	utility_node.visible = false
	utility_node.signal_charges_changed.connect(_on_utility_charges_changed)
	utility_node.signal_secondary_mode_changed.connect(_on_utility_secondary_mode_changed)
	utility_node.signal_cooldown_changed.connect(_on_utility_cooldown_changed)
	add_child(utility_node)
	utility_node.setup(self)

	label.visible = true
	label.text = utility.name
	label_timeout.start()
	Main.update_equipped_utility_ui(utility)
	return utility

func pickup_utility(utility_id: int) -> int:
	var dropped_utility_id: int = equipped_utility_id
	equip_utility(utility_id)
	return dropped_utility_id

func cancel_active_utility() -> void:
	if aim_arrow != null:
		aim_arrow.hide_aim()
	if utility_node != null:
		utility_node.cancel_active()
	if _is_impulse_phasing:
		_end_impulse_phase()

func on_utility_aim_started() -> void:
	if is_dead or utility_node == null:
		return
	utility_node.on_aim_started()

func on_utility_aim_updated(aim_vector: Vector2) -> void:
	if is_dead or utility_node == null:
		if aim_arrow != null:
			aim_arrow.hide_aim()
		return
	utility_node.on_aim_updated(aim_vector)
	if aim_arrow != null:
		if utility_node.can_use():
			aim_arrow.show_aim(aim_vector, utility_node.aim_mode, utility_node.max_throw_distance)
		else:
			aim_arrow.hide_aim()

func on_utility_aim_released(aim_vector: Vector2) -> void:
	if aim_arrow != null:
		aim_arrow.hide_aim()
	if is_dead or utility_node == null:
		return
	utility_node.on_aim_released(aim_vector)

func on_utility_secondary_pressed() -> void:
	if is_dead or utility_node == null:
		return
	utility_node.on_secondary_pressed()

func _sync_utility_ui() -> void:
	if equipped_utility_id >= 0:
		var utility: Lookup.UtilityType = Lookup.get_utility(equipped_utility_id)
		if utility != null:
			Main.update_equipped_utility_ui(utility)
	if utility_node != null:
		Main.update_utility_charges_ui(utility_node.charges, utility_node.max_charges, utility_node.get_refill_progress())
		Main.update_utility_secondary_ui(utility_node.is_secondary_active, utility_node.secondary_action_label)
		Main.update_utility_cooldown_ui(utility_node.cooldown_timer, utility_node.use_cooldown)

func _on_utility_charges_changed(current: int, maximum: int, refill_progress: float) -> void:
	Main.update_utility_charges_ui(current, maximum, refill_progress)

func _on_utility_secondary_mode_changed(is_secondary: bool, action_label: String) -> void:
	Main.update_utility_secondary_ui(is_secondary, action_label)

func _on_utility_cooldown_changed(remaining: float, duration: float) -> void:
	Main.update_utility_cooldown_ui(remaining, duration)

# /* --------- Impulse Phasing -------- */

func start_impulse_phase(duration: float = 0.42) -> void:
	_is_impulse_phasing = true
	_impulse_phase_timer = maxf(_impulse_phase_timer, duration)
	_impulse_phase_elapsed = 0.0
	if impulse_velocity.length_squared() > 4.0:
		_impulse_phase_travel_dir = impulse_velocity.normalized()
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if _is_valid_landing_position(space_state, global_position):
		_impulse_last_safe_pos = global_position
		_impulse_has_safe_pos = true
	# Collide only with layer 5 (Boundary + Doors), phasing through in-room walls (layer 1) & Boxes (layer 4).
	collision_mask = 16
	animatedSprite2D.modulate = Color(0.62, 0.88, 1.0, 0.65)

func _end_impulse_phase() -> void:
	_is_impulse_phasing = false
	_impulse_phase_timer = 0.0
	_impulse_phase_elapsed = 0.0
	_depenetrate_from_in_room_obstacles()
	animatedSprite2D.modulate = Color(1.0, 1.0, 1.0, 1.0)
	collision_mask = 8 if Main.IS_DEBUG_MODE else 9

func _clamp_back_in_bounds() -> void:
	impulse_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	if _impulse_has_safe_pos:
		global_position = _impulse_last_safe_pos
	elif Main.player_room_at != null and is_instance_valid(Main.player_room_at):
		global_position = Main.player_room_at.get_teleport_position()

func _depenetrate_from_in_room_obstacles() -> void:
	if _body_collider == null or _body_collider.shape == null:
		return
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if _is_valid_landing_position(space_state, global_position):
		return

	var origin: Vector2 = global_position
	var origin_in_bounds: bool = _is_within_playable_bounds(origin)
	var travel_dir: Vector2 = _impulse_phase_travel_dir
	var has_travel_dir: bool = travel_dir.length_squared() > 0.01

	const STEP_PX: float = 4.0
	const MAX_RADIUS: float = 128.0
	const ANGLE_STEPS: int = 24
	const FORWARD_BIAS_PX: float = 10.0

	var best_candidate: Vector2 = Vector2.ZERO
	var best_score: float = INF
	var found_radius: float = INF

	var radius: float = STEP_PX
	while radius <= MAX_RADIUS:
		# Once we found a valid spot, only check up to FORWARD_BIAS_PX further to allow forward wall-clearing preference.
		if found_radius < INF and radius > found_radius + FORWARD_BIAS_PX:
			break
		for i: int in range(ANGLE_STEPS):
			var angle: float = (float(i) / float(ANGLE_STEPS)) * TAU
			var dir_vec: Vector2 = Vector2(cos(angle), sin(angle))
			var candidate: Vector2 = origin + dir_vec * radius
			if origin_in_bounds:
				# Never push through outer map boundary or closed doors (layer 5).
				var ray_q: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin, candidate, 16)
				if not space_state.intersect_ray(ray_q).is_empty():
					continue
			if not _is_valid_landing_position(space_state, candidate):
				continue
			var score: float = radius
			if has_travel_dir:
				score -= dir_vec.dot(travel_dir) * FORWARD_BIAS_PX
			if score < best_score:
				best_score = score
				best_candidate = candidate
				if found_radius == INF:
					found_radius = radius
		radius += STEP_PX

	if best_score < INF:
		global_position = best_candidate
		return

	_clamp_back_in_bounds()

func _is_within_playable_bounds(test_pos: Vector2) -> bool:
	var dm: DungeonManager = Main.dungeon_manager
	if dm == null:
		return true
	return dm.is_world_point_in_bounds(test_pos)

func _is_valid_landing_position(space_state: PhysicsDirectSpaceState2D, test_pos: Vector2) -> bool:
	if _is_overlapping_obstacles(space_state, test_pos):
		return false
	var dm: DungeonManager = Main.dungeon_manager
	if dm != null and not dm.is_world_point_on_playable_floor(test_pos):
		return false
	return true

func _is_overlapping_obstacles(space_state: PhysicsDirectSpaceState2D, test_pos: Vector2) -> bool:
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = _body_collider.shape
	query.transform = Transform2D(0.0, test_pos + _body_collider.position)
	query.collision_mask = 1 | 8 | 16
	query.exclude = [get_rid()]
	var hits: Variant = space_state.intersect_shape(query, 1)
	return not hits.is_empty()
