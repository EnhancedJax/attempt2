extends Node2D

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var animation_player2: AnimationPlayer = $AnimationPlayer2
@export var sprite : Sprite2D
@export var crosshair_texture : CompressedTexture2D
@export var crosshair_texture2 : CompressedTexture2D
var self_aim_setting : ggsSetting = preload("res://game_settings/self_aim.tres")
var smoothing_speed = 15.0  # Adjust this value to control smoothing speed
var current_position = Vector2.ZERO
var player_is_dead : bool = false
var _secondary_crosshair: Sprite2D = null
var _secondary_pos: Vector2 = Vector2.ZERO
var _secondary_spin: float = 0.0

func _ready() -> void:
	current_position = global_position
	Main.signal_player_landed_hit.connect(_on_player_landed_hit)
	Main.player.signal_player_death.connect(_on_player_death)
	GGS.setting_applied.connect(_on_setting_updated)
	_update_crosshair_mode(GGS.get_value_state(self_aim_setting))
	_setup_secondary_crosshair()


func _setup_secondary_crosshair() -> void:
	_secondary_crosshair = Sprite2D.new()
	_secondary_crosshair.name = "SecondaryCrosshair"
	_secondary_crosshair.top_level = true
	_secondary_crosshair.texture = crosshair_texture
	_secondary_crosshair.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_secondary_crosshair.modulate = Color(1.0, 0.84, 0.32, 0.95)
	_secondary_crosshair.scale = Vector2(0.85, 0.85)
	_secondary_crosshair.visible = false
	add_child(_secondary_crosshair)

func _on_setting_updated(setting: ggsSetting, value: Variant):
	if setting == self_aim_setting:
		_update_crosshair_mode(value)

func _update_crosshair_mode(is_self_aim: bool) -> void:
	if is_self_aim:
		self.visible = true
		animation_player.play("active")
		sprite.texture = crosshair_texture2
	else:
		self.visible = false
		sprite.texture = crosshair_texture

func _process(delta: float) -> void:
	if not is_instance_valid(Main.player):
		return
	if GGS.get_value_state(self_aim_setting):
		global_position = Main.player.get_aim_position()
	else:
		var target = Main.player_autoaim_target
		var previous_target = Main.player_autoaim_previous_target

		if target != null and previous_target != target:
			animation_player2.play("RESET")
			animation_player.play("active")

		if target:
			self.visible = true
			current_position = current_position.lerp(target.global_position, smoothing_speed * delta)
			self.global_position = current_position
		else:
			if self.visible and animation_player2.current_animation != "exit":
				animation_player2.play("exit")
			current_position = Main.player.global_position

	_update_secondary_crosshair(delta)


func _update_secondary_crosshair(delta: float) -> void:
	if _secondary_crosshair == null:
		return
	if player_is_dead or not is_instance_valid(Main.player) or Main.player.weapon_node == null:
		_secondary_crosshair.visible = false
		return
	var sec_target: Node2D = null
	if Main.player.weapon_node.has_method("get_secondary_aim_target"):
		sec_target = Main.player.weapon_node.call("get_secondary_aim_target") as Node2D
	if sec_target != null and is_instance_valid(sec_target):
		if not _secondary_crosshair.visible:
			_secondary_pos = sec_target.global_position
		else:
			_secondary_pos = _secondary_pos.lerp(sec_target.global_position, smoothing_speed * delta)
		_secondary_spin += delta * 2.4
		_secondary_crosshair.global_position = _secondary_pos
		_secondary_crosshair.rotation = _secondary_spin
		_secondary_crosshair.visible = true
	else:
		_secondary_crosshair.visible = false
		


func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	if anim_name == "exit":
		if player_is_dead:
			self.visible = false
			self.process_mode = Node.PROCESS_MODE_DISABLED
		else:
			self.visible = false
			animation_player.play("RESET")
			animation_player2.play("RESET")

func _on_player_landed_hit():
	animation_player2.play("RESET")
	animation_player2.play("hit")

func _on_player_death():
	player_is_dead = true
	animation_player2.play("exit")
