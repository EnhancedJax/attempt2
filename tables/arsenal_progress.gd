class_name ArsenalProgress extends RefCounted

const SAVE_PATH: String = "user://arsenal_save.json"
const UNLOCK_FINDS_REQUIRED: int = 5

const STARTER_WEAPON_IDS: Array[int] = [0, 3]
const STARTER_UTILITY_IDS: Array[int] = [4]

class ArsenalEntry:
	var item_id: int = -1
	var find_count: int = 0
	var is_starter: bool = false

	func _init(p_id: int, p_finds: int = 0, p_starter: bool = false) -> void:
		item_id = p_id
		find_count = p_finds
		is_starter = p_starter

	func is_unlocked() -> bool:
		return is_starter or find_count >= UNLOCK_FINDS_REQUIRED


class FindRecordResult:
	var new_count: int = 0
	var was_already_unlocked: bool = false
	var just_unlocked: bool = false


var weapon_entries: Array[ArsenalEntry] = []
var utility_entries: Array[ArsenalEntry] = []

var selected_weapon_slot_1: int = 0
var selected_weapon_slot_2: int = 3
var selected_utility_id: int = 4


func initialize(weapon_ids: Array[int], utility_ids: Array[int]) -> void:
	weapon_entries.clear()
	utility_entries.clear()

	for wid: int in weapon_ids:
		var starter: bool = STARTER_WEAPON_IDS.has(wid)
		var init_finds: int = UNLOCK_FINDS_REQUIRED if starter else 0
		weapon_entries.append(ArsenalEntry.new(wid, init_finds, starter))

	for uid: int in utility_ids:
		var starter: bool = STARTER_UTILITY_IDS.has(uid)
		var init_finds: int = UNLOCK_FINDS_REQUIRED if starter else 0
		utility_entries.append(ArsenalEntry.new(uid, init_finds, starter))

	load_from_disk()
	_validate_loadout()


func get_weapon_entry(weapon_id: int) -> ArsenalEntry:
	for entry: ArsenalEntry in weapon_entries:
		if entry.item_id == weapon_id:
			return entry
	return null


func get_utility_entry(utility_id: int) -> ArsenalEntry:
	for entry: ArsenalEntry in utility_entries:
		if entry.item_id == utility_id:
			return entry
	return null


func get_weapon_finds(weapon_id: int) -> int:
	var entry: ArsenalEntry = get_weapon_entry(weapon_id)
	return entry.find_count if entry != null else 0


func get_utility_finds(utility_id: int) -> int:
	var entry: ArsenalEntry = get_utility_entry(utility_id)
	return entry.find_count if entry != null else 0


func is_weapon_unlocked(weapon_id: int) -> bool:
	var entry: ArsenalEntry = get_weapon_entry(weapon_id)
	return entry != null and entry.is_unlocked()


func is_utility_unlocked(utility_id: int) -> bool:
	var entry: ArsenalEntry = get_utility_entry(utility_id)
	return entry != null and entry.is_unlocked()


func record_weapon_find(weapon_id: int) -> FindRecordResult:
	var result: FindRecordResult = FindRecordResult.new()
	var entry: ArsenalEntry = get_weapon_entry(weapon_id)
	if entry == null:
		return result
	result.was_already_unlocked = entry.is_unlocked()
	entry.find_count += 1
	result.new_count = entry.find_count
	result.just_unlocked = (not result.was_already_unlocked) and entry.is_unlocked()
	save_to_disk()
	return result


func record_utility_find(utility_id: int) -> FindRecordResult:
	var result: FindRecordResult = FindRecordResult.new()
	var entry: ArsenalEntry = get_utility_entry(utility_id)
	if entry == null:
		return result
	result.was_already_unlocked = entry.is_unlocked()
	entry.find_count += 1
	result.new_count = entry.find_count
	result.just_unlocked = (not result.was_already_unlocked) and entry.is_unlocked()
	save_to_disk()
	return result


func set_weapon_slot(slot_index: int, weapon_id: int) -> bool:
	if weapon_id == -1:
		if slot_index == 1:
			selected_weapon_slot_2 = -1
			save_to_disk()
			return true
		return false

	if not is_weapon_unlocked(weapon_id):
		return false

	if slot_index == 0:
		selected_weapon_slot_1 = weapon_id
		if selected_weapon_slot_2 == weapon_id:
			selected_weapon_slot_2 = -1
	else:
		if weapon_id == selected_weapon_slot_1:
			return false
		selected_weapon_slot_2 = weapon_id

	save_to_disk()
	return true


func set_utility_slot(utility_id: int) -> bool:
	if utility_id == -1:
		selected_utility_id = -1
		save_to_disk()
		return true
	if not is_utility_unlocked(utility_id):
		return false
	selected_utility_id = utility_id
	save_to_disk()
	return true


func get_loadout_weapons() -> Array[int]:
	_validate_loadout()
	var list: Array[int] = []
	if selected_weapon_slot_1 >= 0:
		list.append(selected_weapon_slot_1)
	if selected_weapon_slot_2 >= 0 and selected_weapon_slot_2 != selected_weapon_slot_1:
		list.append(selected_weapon_slot_2)
	if list.is_empty():
		list.append(0)
	return list


func get_loadout_utility() -> int:
	_validate_loadout()
	return selected_utility_id


func get_unlocked_weapon_count() -> int:
	var count: int = 0
	for entry: ArsenalEntry in weapon_entries:
		if entry.is_unlocked():
			count += 1
	return count


func get_unlocked_utility_count() -> int:
	var count: int = 0
	for entry: ArsenalEntry in utility_entries:
		if entry.is_unlocked():
			count += 1
	return count


func _validate_loadout() -> void:
	if not is_weapon_unlocked(selected_weapon_slot_1):
		selected_weapon_slot_1 = -1
		for entry: ArsenalEntry in weapon_entries:
			if entry.is_unlocked():
				selected_weapon_slot_1 = entry.item_id
				break
	if selected_weapon_slot_2 >= 0:
		if not is_weapon_unlocked(selected_weapon_slot_2) or selected_weapon_slot_2 == selected_weapon_slot_1:
			selected_weapon_slot_2 = -1
	if selected_utility_id >= 0 and not is_utility_unlocked(selected_utility_id):
		selected_utility_id = -1
		for entry: ArsenalEntry in utility_entries:
			if entry.is_unlocked():
				selected_utility_id = entry.item_id
				break


func save_to_disk() -> void:
	var weapons_json_parts: PackedStringArray = PackedStringArray()
	for entry: ArsenalEntry in weapon_entries:
		weapons_json_parts.append("\"%d\": %d" % [entry.item_id, entry.find_count])

	var utilities_json_parts: PackedStringArray = PackedStringArray()
	for entry: ArsenalEntry in utility_entries:
		utilities_json_parts.append("\"%d\": %d" % [entry.item_id, entry.find_count])

	var json_text: String = "{\n"
	json_text += "  \"weapons_found\": { %s },\n" % [", ".join(weapons_json_parts)]
	json_text += "  \"utilities_found\": { %s },\n" % [", ".join(utilities_json_parts)]
	json_text += "  \"selected_weapon_slot_1\": %d,\n" % [selected_weapon_slot_1]
	json_text += "  \"selected_weapon_slot_2\": %d,\n" % [selected_weapon_slot_2]
	json_text += "  \"selected_utility_id\": %d\n" % [selected_utility_id]
	json_text += "}\n"

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(json_text)
		file.close()


func load_from_disk() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed == null or not (parsed is Dictionary):
		return

	if parsed.has("weapons_found") and parsed["weapons_found"] is Dictionary:
		for key_str: Variant in parsed["weapons_found"]:
			var wid: int = int(key_str)
			var saved_count: int = int(parsed["weapons_found"][key_str])
			var entry: ArsenalEntry = get_weapon_entry(wid)
			if entry != null:
				entry.find_count = maxi(entry.find_count, saved_count)

	if parsed.has("utilities_found") and parsed["utilities_found"] is Dictionary:
		for key_str: Variant in parsed["utilities_found"]:
			var uid: int = int(key_str)
			var saved_count: int = int(parsed["utilities_found"][key_str])
			var entry: ArsenalEntry = get_utility_entry(uid)
			if entry != null:
				entry.find_count = maxi(entry.find_count, saved_count)

	if parsed.has("selected_weapon_slot_1"):
		selected_weapon_slot_1 = int(parsed["selected_weapon_slot_1"])
	if parsed.has("selected_weapon_slot_2"):
		selected_weapon_slot_2 = int(parsed["selected_weapon_slot_2"])
	if parsed.has("selected_utility_id"):
		selected_utility_id = int(parsed["selected_utility_id"])
