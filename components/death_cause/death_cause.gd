class_name DeathCause
extends Resource

enum Category {
	UNKNOWN,
	BULLET,
	LASER,
	CONTACT,
	EXPLOSION,
	HAZARD,
}

@export var source_name: String = ""
@export var attack_name: String = ""
@export var category: Category = Category.UNKNOWN
@export var icon: Texture2D = null
## Optional override sentence. When empty, get_display_text() formats source_name + attack_name + category.
@export var custom_message: String = ""


static func create(
	p_source_name: String,
	p_attack_name: String = "",
	p_category: Category = Category.UNKNOWN,
	p_icon: Texture2D = null,
	p_custom_message: String = ""
) -> DeathCause:
	var cause: DeathCause = DeathCause.new()
	cause.source_name = p_source_name
	cause.attack_name = p_attack_name
	cause.category = p_category
	cause.icon = p_icon
	cause.custom_message = p_custom_message
	return cause


static func create_unknown() -> DeathCause:
	return create("Unknown", "", Category.UNKNOWN, null, "Eliminated in the Datacenter")


func duplicate_cause() -> DeathCause:
	return create(source_name, attack_name, category, icon, custom_message)


func get_display_text() -> String:
	if not custom_message.strip_edges().is_empty():
		return custom_message.strip_edges()

	var clean_source: String = source_name.strip_edges()
	var clean_attack: String = attack_name.strip_edges()

	if clean_source.is_empty() and clean_attack.is_empty():
		return "Eliminated in the Datacenter"

	var verb: String = _get_category_verb()
	if not clean_source.is_empty() and not clean_attack.is_empty():
		return "%s %s (%s)" % [verb, clean_source, clean_attack]
	if not clean_source.is_empty():
		return "%s %s" % [verb, clean_source]
	return "%s %s" % [verb, clean_attack]


func _get_category_verb() -> String:
	match category:
		Category.BULLET:
			return "Shot down by"
		Category.LASER:
			return "Vaporized by"
		Category.CONTACT:
			return "Crushed by"
		Category.EXPLOSION:
			return "Blasted by"
		Category.HAZARD:
			return "Terminated by"
		_:
			return "Eliminated by"
