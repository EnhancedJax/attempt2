class_name GameStartScreen extends Control

enum ArsenalTab {
	WEAPONS,
	UTILITIES
}

class ArsenalCardRef:
	var button: Button
	var is_weapon: bool
	var item_id: int
	var rarity: int
	var finds: int
	var unlocked: bool
	var status_label: Label

	func _init(p_button: Button, p_is_weapon: bool, p_item_id: int, p_rarity: int, p_finds: int, p_unlocked: bool, p_status_label: Label) -> void:
		button = p_button
		is_weapon = p_is_weapon
		item_id = p_item_id
		rarity = p_rarity
		finds = p_finds
		unlocked = p_unlocked
		status_label = p_status_label

const COLOR_BG: Color = Color(0.06, 0.05, 0.09, 1.0)
const COLOR_PANEL: Color = Color(0.11, 0.10, 0.16, 0.96)
const COLOR_CARD: Color = Color(0.15, 0.14, 0.22, 1.0)
const COLOR_CARD_LOCKED: Color = Color(0.09, 0.08, 0.13, 0.95)
const COLOR_GOLD: Color = Color(0.95, 0.78, 0.28, 1.0)
const COLOR_EMERALD: Color = Color(0.32, 0.86, 0.56, 1.0)
const COLOR_CYAN: Color = Color(0.36, 0.84, 0.96, 1.0)
const COLOR_MUTED: Color = Color(0.62, 0.60, 0.72, 1.0)
const COLOR_BORDER_IDLE: Color = Color(0.26, 0.24, 0.36, 1.0)
const BUILD_INFO_PATH: String = "res://tables/build_info.json"

@export_group("Header")
@export var unlock_summary_label: Label
@export var build_info_label: Label
@export var settings_button: Button
@export var start_run_button: Button

@export_group("Loadout Slots")
@export var slot1_button: Button
@export var slot1_icon: TextureRect
@export var slot1_name: Label
@export var slot2_button: Button
@export var slot2_icon: TextureRect
@export var slot2_name: Label
@export var util_slot_button: Button
@export var util_slot_icon: TextureRect
@export var util_slot_name: Label

@export_group("Inspector")
@export var inspector_icon: TextureRect
@export var inspector_name: Label
@export var inspector_rarity: Label
@export var inspector_desc: Label
@export var inspector_progress_box: HBoxContainer
@export var inspector_progress_label: Label
@export var equip_primary_button: Button
@export var equip_secondary_button: Button
@export var locked_hint_label: Label

@export_group("Arsenal Browser")
@export var main_split: BoxContainer
@export var left_column: Control
@export var weapons_tab_button: Button
@export var utilities_tab_button: Button
@export var item_grid: GridContainer

var _active_tab: ArsenalTab = ArsenalTab.WEAPONS
var _selected_is_weapon: bool = true
var _selected_item_id: int = 0
var _ember_time: float = 0.0
var _card_refs: Array[ArsenalCardRef] = []


func _ready() -> void:
	_style_buttons()
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if start_run_button != null:
		start_run_button.pressed.connect(_on_start_run_pressed)
	if weapons_tab_button != null:
		weapons_tab_button.pressed.connect(_on_weapons_tab_pressed)
	if utilities_tab_button != null:
		utilities_tab_button.pressed.connect(_on_utilities_tab_pressed)
	if equip_primary_button != null:
		equip_primary_button.pressed.connect(_on_equip_primary_pressed)
	if equip_secondary_button != null:
		equip_secondary_button.pressed.connect(_on_equip_secondary_pressed)
	if slot1_button != null:
		slot1_button.pressed.connect(_on_slot1_clicked)
	if slot2_button != null:
		slot2_button.pressed.connect(_on_slot2_clicked)
	if util_slot_button != null:
		util_slot_button.pressed.connect(_on_util_slot_clicked)

	resized.connect(_update_responsive_layout)
	_selected_is_weapon = true
	_selected_item_id = Lookup.arsenal.selected_weapon_slot_1
	if _selected_item_id < 0:
		var all_ids: Array[int] = Lookup.get_all_ally_weapon_ids()
		_selected_item_id = all_ids[0] if not all_ids.is_empty() else 0

	_update_responsive_layout()
	_refresh_all()
	_update_build_info()


func _update_build_info() -> void:
	if build_info_label == null:
		return
	if not OS.is_debug_build():
		build_info_label.visible = false
		return

	var build_number: String = "dev"
	var build_time: String = ""
	if FileAccess.file_exists(BUILD_INFO_PATH):
		var file: FileAccess = FileAccess.open(BUILD_INFO_PATH, FileAccess.READ)
		if file != null:
			var content: String = file.get_as_text()
			var json: JSON = JSON.new()
			if json.parse(content) == OK and json.data is Dictionary:
				var data: Variant = json.data
				var raw_number: Variant = data.get("build_number", "dev")
				var raw_time: Variant = data.get("build_time", "")
				build_number = str(raw_number)
				build_time = str(raw_time)

	if build_time.is_empty():
		build_info_label.text = "BUILD #%s" % [build_number]
	else:
		build_info_label.text = "BUILD #%s  %s" % [build_number, build_time]
	build_info_label.visible = true


func _process(delta: float) -> void:
	_ember_time += delta
	queue_redraw()


func _draw() -> void:
	# Subtle atmospheric dungeon backdrop with warm torchlight vignette and drifting embers
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, COLOR_BG)
	draw_rect(Rect2(0.0, 0.0, size.x, 2.0), Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0.45))
	for i: int in range(14):
		var seed_f: float = float(i) * 1.73
		var px: float = fmod(sin(seed_f * 3.1) * 0.5 + 0.5 + _ember_time * (0.012 + fmod(seed_f, 0.01)), 1.0) * size.x
		var py: float = fmod(1.0 - fmod(cos(seed_f * 2.3) * 0.5 + 0.5 + _ember_time * (0.03 + fmod(seed_f, 0.02)), 1.0), 1.0) * size.y
		var pulse: float = 0.22 + 0.25 * sin(_ember_time * 3.2 + seed_f * 5.0)
		var col: Color = Color(1.0, 0.62, 0.22, pulse) if i % 2 == 0 else Color(0.55, 0.42, 0.95, pulse * 0.85)
		draw_rect(Rect2(px, py, 2.0, 2.0), col)


func _update_responsive_layout() -> void:
	if main_split == null:
		return
	var is_portrait: bool = size.y > size.x
	main_split.vertical = is_portrait
	if left_column != null:
		if is_portrait:
			left_column.custom_minimum_size = Vector2(0.0, 146.0)
			left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			left_column.custom_minimum_size = Vector2(156.0, 0.0)
			left_column.size_flags_horizontal = Control.SIZE_FILL
	if item_grid != null:
		item_grid.columns = 3 if not is_portrait else 3


func _style_buttons() -> void:
	if start_run_button != null:
		var start_normal: StyleBoxFlat = _make_style(Color(0.76, 0.52, 0.14, 1.0), COLOR_GOLD, 1, 3)
		var start_hover: StyleBoxFlat = _make_style(Color(0.88, 0.62, 0.18, 1.0), Color(1.0, 0.92, 0.58, 1.0), 1, 3)
		var start_press: StyleBoxFlat = _make_style(Color(0.58, 0.38, 0.10, 1.0), COLOR_GOLD, 1, 3)
		start_run_button.add_theme_stylebox_override("normal", start_normal)
		start_run_button.add_theme_stylebox_override("hover", start_hover)
		start_run_button.add_theme_stylebox_override("pressed", start_press)
		start_run_button.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04, 1.0))
		start_run_button.add_theme_color_override("font_hover_color", Color(0.08, 0.06, 0.04, 1.0))

	if settings_button != null:
		_apply_neutral_button_style(settings_button)


func _apply_neutral_button_style(btn: Button, accent: Color = COLOR_BORDER_IDLE, fill: Color = COLOR_CARD) -> void:
	var st_n: StyleBoxFlat = _make_style(fill, accent, 1, 3)
	var st_h: StyleBoxFlat = _make_style(fill.lightened(0.1), accent.lightened(0.25), 1, 3)
	var st_p: StyleBoxFlat = _make_style(fill.darkened(0.1), accent, 1, 3)
	btn.add_theme_stylebox_override("normal", st_n)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_p)


func _make_style(bg: Color, border: Color, border_w: int = 1, radius: int = 3) -> StyleBoxFlat:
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
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb


func _refresh_all() -> void:
	_refresh_header()
	_refresh_loadout_slots()
	_refresh_tabs()
	_rebuild_grid()
	_refresh_inspector()


func _refresh_header() -> void:
	var w_unlocked: int = Lookup.arsenal.get_unlocked_weapon_count()
	var w_total: int = Lookup.arsenal.weapon_entries.size()
	var u_unlocked: int = Lookup.arsenal.get_unlocked_utility_count()
	var u_total: int = Lookup.arsenal.utility_entries.size()
	if unlock_summary_label != null:
		unlock_summary_label.text = "UNLOCKED %d / %d  (FIND 5x TO UNLOCK)" % [w_unlocked + u_unlocked, w_total + u_total]
	if weapons_tab_button != null:
		weapons_tab_button.text = "WEAPONS (%d/%d)" % [w_unlocked, w_total]
	if utilities_tab_button != null:
		utilities_tab_button.text = "UTILITIES (%d/%d)" % [u_unlocked, u_total]


func _refresh_tabs() -> void:
	if weapons_tab_button != null:
		var w_active: bool = _active_tab == ArsenalTab.WEAPONS
		_apply_neutral_button_style(
			weapons_tab_button,
			COLOR_GOLD if w_active else COLOR_BORDER_IDLE,
			Color(0.22, 0.18, 0.28, 1.0) if w_active else COLOR_PANEL
		)
		weapons_tab_button.add_theme_color_override("font_color", COLOR_GOLD if w_active else COLOR_MUTED)
	if utilities_tab_button != null:
		var u_active: bool = _active_tab == ArsenalTab.UTILITIES
		_apply_neutral_button_style(
			utilities_tab_button,
			COLOR_CYAN if u_active else COLOR_BORDER_IDLE,
			Color(0.14, 0.20, 0.28, 1.0) if u_active else COLOR_PANEL
		)
		utilities_tab_button.add_theme_color_override("font_color", COLOR_CYAN if u_active else COLOR_MUTED)


func _refresh_loadout_slots() -> void:
	var s1_id: int = Lookup.arsenal.selected_weapon_slot_1
	var s2_id: int = Lookup.arsenal.selected_weapon_slot_2
	var u_id: int = Lookup.arsenal.selected_utility_id

	if s1_id >= 0:
		var w1: Lookup.WeaponType = Lookup.get_weapon(s1_id)
		if slot1_icon != null:
			slot1_icon.texture = Lookup.get_weapon_texture(s1_id, w1)
		if slot1_name != null:
			slot1_name.text = _short_name(w1.name if w1 != null else "NONE")
	else:
		if slot1_icon != null:
			slot1_icon.texture = null
		if slot1_name != null:
			slot1_name.text = "NONE"

	if s2_id >= 0:
		var w2: Lookup.WeaponType = Lookup.get_weapon(s2_id)
		if slot2_icon != null:
			slot2_icon.texture = Lookup.get_weapon_texture(s2_id, w2)
		if slot2_name != null:
			slot2_name.text = _short_name(w2.name if w2 != null else "EMPTY")
	else:
		if slot2_icon != null:
			slot2_icon.texture = null
		if slot2_name != null:
			slot2_name.text = "EMPTY"

	if u_id >= 0:
		var ut: Lookup.UtilityType = Lookup.get_utility(u_id)
		if util_slot_icon != null:
			util_slot_icon.texture = Lookup.get_utility_texture(u_id, ut)
		if util_slot_name != null:
			util_slot_name.text = _short_name(ut.name if ut != null else "EMPTY")
	else:
		if util_slot_icon != null:
			util_slot_icon.texture = null
		if util_slot_name != null:
			util_slot_name.text = "EMPTY"


func _rebuild_grid() -> void:
	if item_grid == null:
		return
	_card_refs.clear()
	var existing_children: Array[Node] = item_grid.get_children()
	for child: Node in existing_children:
		item_grid.remove_child(child)
		child.queue_free()

	if _active_tab == ArsenalTab.WEAPONS:
		var ids: Array[int] = Lookup.get_all_ally_weapon_ids()
		for wid: int in ids:
			var weapon: Lookup.WeaponType = Lookup.get_weapon(wid)
			if weapon == null:
				continue
			var card: Button = _create_item_card(
				true,
				wid,
				weapon.name,
				Lookup.get_weapon_texture(wid, weapon),
				weapon.rarity,
				Lookup.arsenal.get_weapon_finds(wid),
				Lookup.arsenal.is_weapon_unlocked(wid)
			)
			item_grid.add_child(card)
	else:
		var ids: Array[int] = Lookup.get_droppable_utilities()
		ids.sort()
		for uid: int in ids:
			var utility: Lookup.UtilityType = Lookup.get_utility(uid)
			if utility == null:
				continue
			var card: Button = _create_item_card(
				false,
				uid,
				utility.name,
				Lookup.get_utility_texture(uid, utility),
				utility.rarity,
				Lookup.arsenal.get_utility_finds(uid),
				Lookup.arsenal.is_utility_unlocked(uid)
			)
			item_grid.add_child(card)
	_refresh_card_visuals()


func _refresh_card_visuals() -> void:
	for card_ref: ArsenalCardRef in _card_refs:
		if not is_instance_valid(card_ref.button):
			continue
		var is_selected: bool = (_selected_is_weapon == card_ref.is_weapon and _selected_item_id == card_ref.item_id)
		var equipped_tag: String = _get_equipped_tag(card_ref.is_weapon, card_ref.item_id)

		var border_col: Color = _get_rarity_color(card_ref.rarity) if card_ref.unlocked else Color(0.20, 0.19, 0.28, 1.0)
		if not equipped_tag.is_empty():
			border_col = COLOR_EMERALD
		if is_selected:
			border_col = COLOR_GOLD

		var bg_col: Color = COLOR_CARD if card_ref.unlocked else COLOR_CARD_LOCKED
		if is_selected:
			bg_col = bg_col.lightened(0.08)
		_apply_neutral_button_style(card_ref.button, border_col, bg_col)

		if is_instance_valid(card_ref.status_label):
			if not equipped_tag.is_empty():
				card_ref.status_label.text = equipped_tag
				card_ref.status_label.add_theme_color_override("font_color", COLOR_EMERALD)
			elif card_ref.unlocked:
				card_ref.status_label.text = "UNLOCKED"
				card_ref.status_label.add_theme_color_override("font_color", COLOR_GOLD)
			else:
				card_ref.status_label.text = "%d / %d" % [mini(card_ref.finds, ArsenalProgress.UNLOCK_FINDS_REQUIRED), ArsenalProgress.UNLOCK_FINDS_REQUIRED]
				card_ref.status_label.add_theme_color_override("font_color", Color(0.86, 0.62, 0.36, 0.95) if card_ref.finds > 0 else Color(0.45, 0.44, 0.56, 0.9))


func _create_item_card(is_weapon: bool, item_id: int, item_name: String, tex: Texture2D, rarity: int, finds: int, unlocked: bool) -> Button:
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(76.0, 48.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 1)
	btn.add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(top_row)

	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(22.0, 22.0)
	icon_rect.texture = tex
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		icon_rect.modulate = Color(0.18, 0.18, 0.24, 0.85)
	top_row.add_child(icon_rect)

	var name_lbl: Label = Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 6)
	name_lbl.text = item_name if (unlocked or finds > 0) else "???"
	name_lbl.add_theme_color_override("font_color", Color.WHITE if unlocked else COLOR_MUTED)
	vbox.add_child(name_lbl)

	var status_lbl: Label = Label.new()
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 5)
	vbox.add_child(status_lbl)

	_card_refs.append(ArsenalCardRef.new(btn, is_weapon, item_id, rarity, finds, unlocked, status_lbl))
	btn.pressed.connect(_on_card_selected.bind(is_weapon, item_id))
	return btn


func _refresh_inspector() -> void:
	var item_name: String = ""
	var item_desc: String = ""
	var rarity: int = 0
	var tex: Texture2D = null
	var finds: int = 0
	var unlocked: bool = false

	if _selected_is_weapon:
		var w: Lookup.WeaponType = Lookup.get_weapon(_selected_item_id)
		if w != null:
			item_name = w.name
			item_desc = w.player_tooltip
			rarity = w.rarity
			tex = Lookup.get_weapon_texture(_selected_item_id, w)
			finds = Lookup.arsenal.get_weapon_finds(_selected_item_id)
			unlocked = Lookup.arsenal.is_weapon_unlocked(_selected_item_id)
	else:
		var u: Lookup.UtilityType = Lookup.get_utility(_selected_item_id)
		if u != null:
			item_name = u.name
			item_desc = u.player_tooltip
			rarity = u.rarity
			tex = Lookup.get_utility_texture(_selected_item_id, u)
			finds = Lookup.arsenal.get_utility_finds(_selected_item_id)
			unlocked = Lookup.arsenal.is_utility_unlocked(_selected_item_id)

	if inspector_icon != null:
		inspector_icon.texture = tex
		inspector_icon.modulate = Color.WHITE if unlocked else Color(0.18, 0.18, 0.25, 0.85)
	if inspector_name != null:
		inspector_name.text = item_name if (unlocked or finds > 0) else "???"
		inspector_name.add_theme_color_override("font_color", Color.WHITE if unlocked else COLOR_MUTED)
	if inspector_rarity != null:
		inspector_rarity.text = _get_rarity_name(rarity)
		inspector_rarity.add_theme_color_override("font_color", _get_rarity_color(rarity))
	if inspector_desc != null:
		inspector_desc.text = item_desc if (unlocked or finds > 0) else "Find this item in dungeon runs to reveal & unlock it."

	_rebuild_progress_pips(finds, unlocked)

	if inspector_progress_label != null:
		if unlocked:
			inspector_progress_label.text = "UNLOCKED"
			inspector_progress_label.add_theme_color_override("font_color", COLOR_GOLD)
		else:
			inspector_progress_label.text = "%d / %d FINDS" % [mini(finds, ArsenalProgress.UNLOCK_FINDS_REQUIRED), ArsenalProgress.UNLOCK_FINDS_REQUIRED]
			inspector_progress_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.42, 1.0))

	if not unlocked:
		if equip_primary_button != null:
			equip_primary_button.visible = false
		if equip_secondary_button != null:
			equip_secondary_button.visible = false
		if locked_hint_label != null:
			var remaining: int = maxi(1, ArsenalProgress.UNLOCK_FINDS_REQUIRED - finds)
			locked_hint_label.text = "Find %d more in dungeon to unlock" % [remaining]
			locked_hint_label.visible = true
		return

	if locked_hint_label != null:
		locked_hint_label.visible = false

	if _selected_is_weapon:
		var in_slot1: bool = Lookup.arsenal.selected_weapon_slot_1 == _selected_item_id
		var in_slot2: bool = Lookup.arsenal.selected_weapon_slot_2 == _selected_item_id
		if equip_primary_button != null:
			equip_primary_button.visible = true
			equip_primary_button.disabled = in_slot1
			equip_primary_button.text = "IN SLOT 1" if in_slot1 else "EQUIP SLOT 1"
			_apply_neutral_button_style(equip_primary_button, COLOR_EMERALD if in_slot1 else COLOR_GOLD)
		if equip_secondary_button != null:
			equip_secondary_button.visible = true
			equip_secondary_button.disabled = in_slot1
			equip_secondary_button.text = "CLEAR SLOT 2" if in_slot2 else "EQUIP SLOT 2"
			_apply_neutral_button_style(equip_secondary_button, COLOR_EMERALD if in_slot2 else COLOR_CYAN)
	else:
		var is_util_eq: bool = Lookup.arsenal.selected_utility_id == _selected_item_id
		if equip_primary_button != null:
			equip_primary_button.visible = true
			equip_primary_button.disabled = is_util_eq
			equip_primary_button.text = "EQUIPPED" if is_util_eq else "EQUIP UTILITY"
			_apply_neutral_button_style(equip_primary_button, COLOR_EMERALD if is_util_eq else COLOR_CYAN)
		if equip_secondary_button != null:
			equip_secondary_button.visible = false


func _rebuild_progress_pips(finds: int, unlocked: bool) -> void:
	if inspector_progress_box == null:
		return
	for child: Node in inspector_progress_box.get_children():
		child.queue_free()
	var filled: int = ArsenalProgress.UNLOCK_FINDS_REQUIRED if unlocked else clampi(finds, 0, ArsenalProgress.UNLOCK_FINDS_REQUIRED)
	for i: int in range(ArsenalProgress.UNLOCK_FINDS_REQUIRED):
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = Vector2(12.0, 5.0)
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i < filled:
			pip.color = COLOR_GOLD if unlocked else COLOR_EMERALD
		else:
			pip.color = Color(0.22, 0.20, 0.30, 1.0)
		inspector_progress_box.add_child(pip)


func _get_equipped_tag(is_weapon: bool, item_id: int) -> String:
	if is_weapon:
		if Lookup.arsenal.selected_weapon_slot_1 == item_id:
			return "SLOT 1"
		if Lookup.arsenal.selected_weapon_slot_2 == item_id:
			return "SLOT 2"
	else:
		if Lookup.arsenal.selected_utility_id == item_id:
			return "EQUIPPED"
	return ""


func _get_rarity_name(rarity: int) -> String:
	match rarity:
		0: return "COMMON"
		1: return "UNCOMMON"
		2: return "RARE"
		_: return "EPIC"


func _get_rarity_color(rarity: int) -> Color:
	match rarity:
		0: return Color(0.75, 0.78, 0.85, 1.0)
		1: return Color(0.38, 0.86, 0.56, 1.0)
		2: return Color(0.38, 0.72, 1.0, 1.0)
		_: return Color(0.95, 0.68, 0.28, 1.0)


func _short_name(full_name: String) -> String:
	if full_name.length() <= 9:
		return full_name
	return full_name.substr(0, 8) + "."


func _on_card_selected(is_weapon: bool, item_id: int) -> void:
	_selected_is_weapon = is_weapon
	_selected_item_id = item_id
	_refresh_card_visuals()
	_refresh_inspector()


func _on_weapons_tab_pressed() -> void:
	_active_tab = ArsenalTab.WEAPONS
	if not _selected_is_weapon:
		_selected_is_weapon = true
		_selected_item_id = maxi(0, Lookup.arsenal.selected_weapon_slot_1)
	_refresh_all()


func _on_utilities_tab_pressed() -> void:
	_active_tab = ArsenalTab.UTILITIES
	if _selected_is_weapon:
		_selected_is_weapon = false
		_selected_item_id = maxi(0, Lookup.arsenal.selected_utility_id)
	_refresh_all()


func _on_equip_primary_pressed() -> void:
	if _selected_is_weapon:
		Lookup.arsenal.set_weapon_slot(0, _selected_item_id)
	else:
		Lookup.arsenal.set_utility_slot(_selected_item_id)
	_refresh_header()
	_refresh_loadout_slots()
	_refresh_card_visuals()
	_refresh_inspector()


func _on_equip_secondary_pressed() -> void:
	if not _selected_is_weapon:
		return
	if Lookup.arsenal.selected_weapon_slot_2 == _selected_item_id:
		Lookup.arsenal.set_weapon_slot(1, -1)
	else:
		Lookup.arsenal.set_weapon_slot(1, _selected_item_id)
	_refresh_header()
	_refresh_loadout_slots()
	_refresh_card_visuals()
	_refresh_inspector()


func _on_slot1_clicked() -> void:
	if Lookup.arsenal.selected_weapon_slot_1 >= 0:
		_active_tab = ArsenalTab.WEAPONS
		_selected_is_weapon = true
		_selected_item_id = Lookup.arsenal.selected_weapon_slot_1
		_refresh_all()


func _on_slot2_clicked() -> void:
	if Lookup.arsenal.selected_weapon_slot_2 >= 0:
		_active_tab = ArsenalTab.WEAPONS
		_selected_is_weapon = true
		_selected_item_id = Lookup.arsenal.selected_weapon_slot_2
		_refresh_all()


func _on_util_slot_clicked() -> void:
	if Lookup.arsenal.selected_utility_id >= 0:
		_active_tab = ArsenalTab.UTILITIES
		_selected_is_weapon = false
		_selected_item_id = Lookup.arsenal.selected_utility_id
		_refresh_all()


func _on_settings_pressed() -> void:
	Router.navigate("settings")


func _on_start_run_pressed() -> void:
	Router.navigate("/game")
