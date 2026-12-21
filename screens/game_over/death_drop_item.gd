class_name DeathDropItem
extends RefCounted

var texture: Texture2D = null
var base_scale: float = 1.0
var is_coin: bool = false
var tint: Color = Color.WHITE


func _init(p_texture: Texture2D, p_base_scale: float = 1.0, p_is_coin: bool = false, p_tint: Color = Color.WHITE) -> void:
	texture = p_texture
	base_scale = p_base_scale
	is_coin = p_is_coin
	tint = p_tint
