class_name InteractionLabel extends Control

@export var animation_player : AnimationPlayer
#@export var shake_animation_player : AnimationPlayer
@export var label : Label
@export var price_group: Container
@export var price_label : Label

var _world_position: Vector2 = Vector2.ZERO

func _ready() -> void:
	Main.register_interaction_label(self)

func _process(_delta: float) -> void:
	if visible:
		global_position = Main.world_to_ui_position(_world_position)

func display(text: String, gp: Vector2, price: int = -1) -> void:
	label.text = text
	_world_position = gp
	global_position = Main.world_to_ui_position(_world_position)
	visible = true
	if price == -1:
		price_group.visible = false
	else:
		price_group.visible = true
		price_label.text = str(price)
	animation_player.play("enter")

func shake() -> void:
	pass
	#shake_animation_player.play("shake")

func remove():
	visible = false
	label.text = ""
