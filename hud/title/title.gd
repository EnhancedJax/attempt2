extends Control

@export var row: HBoxContainer
@export var label: Label
@export var background: TextureRect

func set_text(value: String) -> void:
	label.text = value

func _ready() -> void:
	get_viewport().size_changed.connect(_fit_title)
	row.minimum_size_changed.connect(_fit_title)
	_fit_title()

func _fit_title() -> void:
	row.reset_size()
	row.position = -row.size / 2.0
	background.size.x = row.size.x + 32.0
	background.position.x = -background.size.x / 2.0
	scale = Vector2.ONE * minf(1.0, (get_viewport_rect().size.x - 12.0) / background.size.x)

func _on_animation_player_animation_finished(_anim_name: StringName) -> void:
	queue_free()
