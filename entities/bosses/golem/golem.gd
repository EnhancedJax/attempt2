extends BossBase

const GOLEM_PROFILE_ICON: Texture2D = preload("res://entities/bosses/golem/profile.png")

@export var state_machine : StateMachine
var weapon_node_x : float

func _ready() -> void:
	if display_name.is_empty():
		display_name = "Golem"
	if death_cause_icon == null:
		death_cause_icon = GOLEM_PROFILE_ICON
	super._ready()
	weapon_node = $Chaingun
	if weapon_node is WeaponBase:
		(weapon_node as WeaponBase).weapon_display_name = "Chaingun"
	weapon_node_x = weapon_node.position.x

func _process(delta: float) -> void:
	super._process(delta)
	if weapon_node:
		if state_machine.current_state is GolemLaserState:
			return
		weapon_node.update_sprite_flip(get_aim_position())
		weapon_node.visible = true

		if animatedSprite2D.flip_h: 
			weapon_node.position.x = weapon_node_x * -1
		else:
			weapon_node.position.x = weapon_node_x

func do_die():
	pass

func get_aim_position() -> Vector2: 
	var player = Main.player
	if player:
		return player.global_position
	else:
		return Vector2.ZERO
