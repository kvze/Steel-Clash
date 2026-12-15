extends CanvasLayer

signal pause_requested
signal resume_requested
signal reset_requested
signal main_menu_requested
signal upgrades_requested
signal settings_changed(sensitivity: float, volume: float, shake: bool)
signal opponent_selected(index: int)
signal difficulty_selected(index: int)
signal behavior_selected(index: int)
signal trials_requested
signal sandbox_requested
signal trial_restart_requested
signal loadout_confirmed(selected: Array[String])

const BG := Color(0.033, 0.051, 0.067, 0.94)
const EDGE := Color(0.20, 0.29, 0.35)
const INK := Color(0.88, 0.94, 1.0)
const MUTED := Color(0.60, 0.73, 0.83)
const CYAN := Color(0.22, 0.85, 0.95)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.35, 0.32)
const GREEN := Color(0.34, 0.89, 0.57)
const Player = preload("res://scripts/Player.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")

class MenuIcon extends Control:
	const STROKE := Color("#a6e3f0")
	var symbol: String

	func _init(value: String) -> void:
		symbol = value
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(18, 18)

	func _draw() -> void:
		draw_set_transform((size - Vector2(18, 18)) * 0.5)
		match symbol:
			"play":
				_path([Vector2(5, 2), Vector2(15, 9), Vector2(5, 16), Vector2(5, 2)])
			"reset":
				draw_arc(Vector2(9, 9), 6, -2.35, 2.95, 22, STROKE, 1.5, true)
				_path([Vector2(2, 3), Vector2(2, 9), Vector2(7, 9)])
			"robot":
				draw_rect(Rect2(2, 5, 14, 11), STROKE, false, 1.5)
				_path([Vector2(9, 5), Vector2(9, 1)])
				draw_circle(Vector2(6, 10), 1.15, STROKE, true, -1.0, true)
				draw_circle(Vector2(12, 10), 1.15, STROKE, true, -1.0, true)
			"settings":
				for index in range(3):
					var y := 4 + index * 5
					_path([Vector2(2, y), Vector2(16, y)])
					draw_circle(Vector2(5 if index == 1 else 12, y), 2, STROKE, true, -1.0, true)
			"keys":
				draw_rect(Rect2(1, 4, 16, 10), STROKE, false, 1.5)
				for x in [5, 9, 13]:
					draw_circle(Vector2(x, 7.5), 0.8, STROKE, true, -1.0, true)
				_path([Vector2(5, 11), Vector2(13, 11)])
			"skills":
				_path([Vector2(10, 1), Vector2(3, 10), Vector2(8, 10), Vector2(7, 17),
					Vector2(15, 7), Vector2(10, 7), Vector2(10, 1)])
			"home":
				_path([Vector2(1, 8), Vector2(9, 2), Vector2(17, 8)])
				_path([Vector2(4, 7), Vector2(4, 16), Vector2(14, 16), Vector2(14, 7)])
			"exit":
				_path([Vector2(9, 3), Vector2(3, 3), Vector2(3, 15), Vector2(9, 15)])
				_path([Vector2(7, 9), Vector2(16, 9), Vector2(12.5, 5.5)])
				_path([Vector2(16, 9), Vector2(12.5, 12.5)])
			"back":
				_path([Vector2(15, 9), Vector2(3, 9), Vector2(8, 4)])
				_path([Vector2(3, 9), Vector2(8, 14)])
			"stats":
				_path([Vector2(3, 12), Vector2(3, 16), Vector2(16, 16)])
				_path([Vector2(7, 13), Vector2(7, 9)])
				_path([Vector2(11, 13), Vector2(11, 5)])
				_path([Vector2(15, 13), Vector2(15, 2)])

	func _path(points: PackedVector2Array) -> void:
		draw_polyline(points, STROKE, 1.5, true)

class Reticle extends Control:
	const OUTLINE := Color(0.015, 0.027, 0.04, 0.92)
	var target_ready := false
	var hit_left := 0.0
	var hit_color := Color.WHITE

	func _draw() -> void:
		var color := GREEN if target_ready else INK
		var gap := 9.0 if target_ready else 13.0
		for side in [-1.0, 1.0]:
			var x: float = gap * side
			var bracket := PackedVector2Array([
				Vector2(x - 4.0 * side, -6.0), Vector2(x, -6.0),
				Vector2(x, 6.0), Vector2(x - 4.0 * side, 6.0),
			])
			draw_polyline(bracket, OUTLINE, 4.2, true)
			draw_polyline(bracket, color, 1.8, true)
		draw_circle(Vector2.ZERO, 2.4, OUTLINE, true, -1.0, true)
		draw_circle(Vector2.ZERO, 1.25, color, true, -1.0, true)
		if hit_left > 0.0:
			for diagonal in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
				draw_line(diagonal * 5.0, diagonal * 9.0, OUTLINE, 4.0, true)
				draw_line(diagonal * 5.0, diagonal * 9.0, hit_color, 2.0, true)

var root: Control
var gameplay: Control
var overlay: ColorRect
var overlay_box: VBoxContainer
var overlay_center: CenterContainer
var overlay_card: PanelContainer
var submenu_parent := "main"
var hp_bar: ProgressBar
var energy_bar: ProgressBar
var enemy_bar: ProgressBar
var hp_text: Label
var energy_text: Label
var enemy_text: Label
var enemy_settings: Label
var enemy_panel: PanelContainer
var status_text: Label
var status_panel: PanelContainer
var cooldown_text: Label
var damage_values: Array[Label] = []
var sensitivity := 100.0
var volume := 100.0
var camera_shake := true
var skill_labels: Dictionary = {}
var skill_bars: Dictionary = {}
var crosshair: Reticle
var aim_part: Label
var hit_text: Label
var damage_flash: ColorRect
var status_left: float = 0.0
var hit_left: float = 0.0
var flash_left: float = 0.0
var screen := "play"
var trials_mode := false
var trial_brief: PanelContainer
var trial_title: Label
var trial_objective: Label
var components_text: Label
var interaction_panel: PanelContainer
var interaction_text: Label
var repair_bar: ProgressBar
var skill_tiles: Dictionary[String, Control] = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay = Control.new()
	root.add_child(gameplay)
	gameplay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gameplay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_gameplay()
	_build_overlay()
	overlay.hide()

func _style(bg: Color, border: Color, radius: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 9.0
	s.content_margin_bottom = 9.0
	return s

func _label(parent: Node, value: String, size: int = 18, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _panel(parent: Control, a: Vector4, offsets: Vector4, border: Color = EDGE) -> PanelContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	p.anchor_left = a.x
	p.anchor_top = a.y
	p.anchor_right = a.z
	p.anchor_bottom = a.w
	p.offset_left = offsets.x
	p.offset_top = offsets.y
	p.offset_right = offsets.z
	p.offset_bottom = offsets.w
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _style(BG, border))
	return p

func _vbox(parent: Node, spacing: int = 5) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", spacing)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v

func _bar(parent: Node, color: Color, height: int = 10) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = 100.0
	b.value = 100.0
	b.custom_minimum_size.y = height
	var back := _style(Color(0.08, 0.13, 0.19), Color(0.12, 0.20, 0.27), 4)
	var fill := _style(color, color, 4)
	for s in [back, fill]:
		s.content_margin_top = 0
		s.content_margin_bottom = 0
		s.content_margin_left = 0
		s.content_margin_right = 0
	b.add_theme_stylebox_override("background", back)
	b.add_theme_stylebox_override("fill", fill)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

func _build_gameplay() -> void:
	var stats := _vbox(_panel(gameplay, Vector4(0,1,0,1), Vector4(24,-164,320,-22)))
	_label(stats, "ВАШ РОБОТ", 13, CYAN)
	hp_text = _label(stats, "HP КОРПУСА  100 / 100", 15, INK)
	hp_bar = _bar(stats, RED, 12)
	energy_text = _label(stats, "ЭНЕРГИЯ  100%", 15, INK)
	energy_bar = _bar(stats, CYAN, 12)
	components_text = _label(stats, "", 13, MUTED)
	components_text.hide()
	cooldown_text = _label(_panel(gameplay, Vector4(0.5,1,0.5,1), Vector4(-235,-135,235,-94)), "", 15, MUTED)
	cooldown_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build_skills()
	_build_damage_readout()
	enemy_panel = _panel(gameplay, Vector4(0.5,0,0.5,0), Vector4(-200,22,200,112), EDGE.lerp(RED, 0.38))
	var enemy_v := _vbox(enemy_panel)
	enemy_text = _label(enemy_v, "СОПЕРНИК   100 / 100", 17, RED)
	enemy_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_bar = _bar(enemy_v, RED, 13)
	enemy_settings = _label(enemy_v, "", 14, MUTED)
	enemy_settings.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_panel.hide()
	status_panel = _panel(gameplay, Vector4(0.5,1,0.5,1), Vector4(-282,-202,282,-150))
	status_text = _label(status_panel, "", 17)
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_panel.hide()
	crosshair = Reticle.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gameplay.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim_part = _label(gameplay, "", 17, INK)
	aim_part.anchor_left = 0.5
	aim_part.anchor_right = 0.5
	aim_part.anchor_top = 0.5
	aim_part.anchor_bottom = 0.5
	aim_part.offset_left = -220
	aim_part.offset_right = 220
	aim_part.offset_top = -41
	aim_part.offset_bottom = -13
	aim_part.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_part.add_theme_color_override("font_outline_color", Color(0.015, 0.027, 0.04, 0.95))
	aim_part.add_theme_constant_override("outline_size", 6)
	aim_part.hide()
	hit_text = _label(gameplay, "", 23, GOLD)
	hit_text.anchor_left = 0.5
	hit_text.anchor_right = 0.5
	hit_text.anchor_top = 0.5
	hit_text.anchor_bottom = 0.5
	hit_text.offset_left = -220
	hit_text.offset_right = 220
	hit_text.offset_top = 30
	hit_text.offset_bottom = 65
	hit_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_text.hide()
	damage_flash = ColorRect.new()
	gameplay.add_child(damage_flash)
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(1,0.10,0.08,0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_trial_hud()

func _build_trial_hud() -> void:
	trial_brief = _panel(gameplay, Vector4.ZERO, Vector4(24,22,436,128), EDGE.lerp(CYAN, 0.22))
	var brief := _vbox(trial_brief, 7)
	trial_title = _label(brief, "", 15, CYAN)
	trial_objective = _label(brief, "", 17)
	trial_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	trial_brief.hide()
	interaction_panel = _panel(gameplay, Vector4(0.5,0.5,0.5,0.5), Vector4(-220,76,220,123))
	var interaction := _vbox(interaction_panel, 7)
	interaction_text = _label(interaction, "", 18)
	interaction_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	repair_bar = _bar(interaction, GREEN, 7)
	interaction_panel.hide()

func set_trial_mode(enabled: bool, active: Array[String]) -> void:
	trials_mode = enabled
	trial_brief.visible = enabled
	components_text.visible = enabled
	interaction_panel.hide()
	for kind in skill_tiles:
		skill_tiles[kind].modulate.a = 1.0 if not enabled or kind in active else 0.33

func set_trial_brief(title: String, objective: String, condition: String) -> void:
	trial_title.text = title
	trial_objective.text = objective
	components_text.text = condition

func set_interaction(prompt: String, progress := -1.0) -> void:
	interaction_panel.visible = not prompt.is_empty()
	interaction_text.text = prompt
	repair_bar.visible = progress >= 0.0
	repair_bar.value = progress * 100.0

func _build_damage_readout() -> void:
	var stats := _vbox(_panel(gameplay, Vector4(1,0,1,0), Vector4(-327,22,-24,120)), 4)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 7)
	stats.add_child(heading)
	heading.add_child(MenuIcon.new("stats"))
	_label(heading, "УРОН В ЗОНЕ", 14, CYAN)
	var metrics := HBoxContainer.new()
	metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(metrics)
	for caption: String in ["Всего", "Попадания", "Макс. удар"]:
		var column := _vbox(metrics, 1)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		damage_values.append(_label(column, "0", 25))
		_label(column, caption, 13, MUTED)

func set_damage_stats(stats: Vector3i) -> void:
	for index in damage_values.size():
		damage_values[index].text = str(stats[index])

func _build_skills() -> void:
	var row := HBoxContainer.new()
	gameplay.add_child(row)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_left = -379
	row.offset_right = 379
	row.offset_top = -89
	row.offset_bottom = -20
	row.add_theme_constant_override("separation", 7)
	for kind: String in Player.SKILLS:
		var data: Dictionary = Player.SKILLS[kind]
		var accent: Color = data["color"]
		var tile := PanelContainer.new()
		skill_tiles[kind] = tile
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := _style(BG, EDGE.lerp(accent, 0.32), 8)
		style.content_margin_top = 6.0
		style.content_margin_bottom = 7.0
		style.content_margin_left = 10.0
		style.content_margin_right = 10.0
		tile.add_theme_stylebox_override("panel", style)
		row.add_child(tile)
		var box := _vbox(tile, 3)
		var title := HBoxContainer.new()
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_constant_override("separation", 8)
		box.add_child(title)
		var key := PanelContainer.new()
		var key_style := _style(accent.darkened(0.82), accent.darkened(0.45), 4)
		key_style.content_margin_left = 6.0
		key_style.content_margin_right = 6.0
		key_style.content_margin_top = 1.0
		key_style.content_margin_bottom = 1.0
		key.add_theme_stylebox_override("panel", key_style)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_child(key)
		_label(key, data["key"], 14, accent)
		_label(title, data["name"], 15)
		skill_labels[kind] = _label(box, "Готов", 13, MUTED)
		skill_bars[kind] = _bar(box, accent, 4)
	set_skills({}, 0.0, 100.0, Player.SKILLS["recharge"]["power"])

func set_skills(timers: Dictionary, armor_left: float, stamina: float, recharge: int) -> void:
	for kind: String in Player.SKILLS:
		var data: Dictionary = Player.SKILLS[kind]
		var timer: float = timers.get(kind, 0.0)
		var label: Label = skill_labels[kind]
		var bar: ProgressBar = skill_bars[kind]
		if skill_tiles[kind].modulate.a < 1.0:
			label.text = "Вне набора"
			label.add_theme_color_override("font_color", MUTED)
			bar.value = 0.0
			continue
		var value: String
		var shade := MUTED
		bar.value = 100.0 * (1.0 - timer / float(data["cooldown"]))
		var remaining := ceilf(timer * 10.0) / 10.0
		if kind == "reinforce" and armor_left > 0.0:
			value = "%.1f с  ·  КД %.1f с" % [armor_left, remaining]
			shade = data["color"]
		else:
			if timer > 0.0:
				value = "%.1f с" % remaining
			elif stamina < float(data["cost"]):
				value = "Нужно %d эн." % data["cost"]
				shade = GOLD
			elif kind == "recharge":
				value = "Полная энергия" if stamina >= 100.0 else "+%d эн.  ·  готов" % recharge
			else:
				value = "%d эн.  ·  готов" % data["cost"]
		if label.text != value:
			label.text = value
			label.add_theme_color_override("font_color", shade)

func _build_overlay() -> void:
	overlay = ColorRect.new()
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.015,0.025,0.033,0.80)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_center = CenterContainer.new()
	overlay.add_child(overlay_center)
	overlay_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_card = PanelContainer.new()
	var frame := _style(Color("#111c25"), EDGE, 14)
	frame.set_content_margin_all(24)
	frame.border_width_top = 3
	frame.border_color = CYAN.darkened(0.38)
	overlay_card.add_theme_stylebox_override("panel", frame)
	overlay_center.add_child(overlay_card)
	overlay_box = _vbox(overlay_card, 12)

func _open_overlay(page: String, width: int = 600) -> void:
	screen = page
	overlay.show()
	_clear_overlay()
	overlay_card.custom_minimum_size.x = width
	overlay_center.anchor_right = 0.54 if page == "main" else 1.0
	overlay.color.a = 0.32 if page == "main" else 0.80

func _clear_overlay() -> void:
	for child in overlay_box.get_children():
		overlay_box.remove_child(child)
		child.queue_free()

func _button(parent: Node, value: String, action: Callable, accent := false, symbol := "") -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size.y = 43
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(Color(0.08,0.23,0.29) if accent else Color(0.08,0.13,0.20), CYAN if accent else EDGE, 8))
	b.add_theme_stylebox_override("hover", _style(Color(0.12,0.32,0.39), CYAN, 8))
	b.add_theme_stylebox_override("pressed", _style(Color(0.09,0.18,0.25), CYAN, 8))
	b.add_theme_stylebox_override("disabled", _style(Color(0.06,0.09,0.12), EDGE.darkened(0.35), 8))
	var focus := _style(Color.TRANSPARENT, CYAN.lightened(0.3), 8)
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", focus)
	if not symbol.is_empty():
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state in ["normal", "hover", "pressed", "disabled"]:
			b.get_theme_stylebox(state).content_margin_left = 40
		var icon := MenuIcon.new(symbol)
		b.add_child(icon)
		icon.anchor_top = 0.5
		icon.anchor_bottom = 0.5
		icon.offset_top = -9
		icon.offset_bottom = 9
		icon.offset_left = 13
		icon.offset_right = 31
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func show_play() -> void:
	screen = "play"
	overlay.hide()
	gameplay.show()

func show_main_menu(started: bool) -> void:
	submenu_parent = "main"
	gameplay.hide()
	_open_overlay("main", 450)
	_label(overlay_box, "STEEL CLASH", 57)
	_label(overlay_box, "Испытательный комплекс роботов", 19, MUTED)
	overlay_box.add_child(HSeparator.new())
	var play := _button(overlay_box, "Боевые испытания", func(): trials_requested.emit(), not started, "play")
	_button(overlay_box, "Тренировочный полигон", func(): sandbox_requested.emit(), false, "robot")
	if started:
		play = _button(overlay_box, "Продолжить", func(): resume_requested.emit(), true, "play")
	_button(overlay_box, "Управление", _show_controls, false, "keys")
	_button(overlay_box, "Настройки", _show_settings, false, "settings")
	_button(overlay_box, "Выход", func(): get_tree().quit(), false, "exit")
	play.grab_focus()

func _sparring_choice(parent: Node, title: String, choices: Array, selected: int, action: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	row.add_theme_constant_override("separation", 14)
	var caption := _label(row, title, 16, MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(214, 36)
	option.add_theme_font_size_override("font_size", 17)
	option.add_theme_stylebox_override("normal", _style(Color(0.08, 0.13, 0.20), EDGE, 8))
	option.add_theme_stylebox_override("hover", _style(Color(0.12, 0.32, 0.39), CYAN, 8))
	option.get_popup().add_theme_font_size_override("font_size", 17)
	option.get_popup().add_theme_stylebox_override("panel", _style(BG, EDGE, 8))
	option.get_popup().add_theme_constant_override("v_separation", 8)
	for choice: String in choices:
		option.add_item(choice)
	option.select(selected)
	option.item_selected.connect(action)
	option.tooltip_text = title
	row.add_child(option)

func show_pause(profile: int, difficulty: int, active: bool) -> void:
	submenu_parent = "pause"
	_open_overlay("pause")
	_label(overlay_box, "Пауза", 36)
	var resume := _button(overlay_box, "Продолжить", func(): resume_requested.emit(), true, "play")
	if trials_mode:
		_button(overlay_box, "Начать испытания заново", func(): trial_restart_requested.emit(), false, "reset")
	else:
		var training_actions := _vbox(overlay_box, 5)
		_button(training_actions, "Сбросить тренировку", func(): reset_requested.emit(), false, "reset")
		_label(training_actions, "Груши, роботы и статистика во всех залах", 14, MUTED)
		var training := HBoxContainer.new()
		training.add_theme_constant_override("separation", 8)
		overlay_box.add_child(training)
		_button(training, "Настроить соперника", _show_sparring.bind(profile, difficulty, active), false, "robot")
		_button(training, "Навыки", func(): upgrades_requested.emit(), false, "skills")
	var preferences := HBoxContainer.new()
	preferences.add_theme_constant_override("separation", 8)
	overlay_box.add_child(preferences)
	_button(preferences, "Управление", _show_controls, false, "keys")
	_button(preferences, "Настройки", _show_settings, false, "settings")
	overlay_box.add_child(HSeparator.new())
	_button(overlay_box, "В главное меню", func(): main_menu_requested.emit(), false, "home")
	resume.grab_focus()

func _show_sparring(profile: int, difficulty: int, active: bool) -> void:
	_open_overlay("sparring", 520)
	_label(overlay_box, "Соперник на арене", 33)
	var robots := Opponent.PROFILES.map(func(data: Dictionary): return data["name"])
	var levels := Opponent.DIFFICULTIES.map(func(data: Dictionary): return data["name"])
	_sparring_choice(overlay_box, "Модель робота", robots, profile, func(index: int): opponent_selected.emit(index))
	_sparring_choice(overlay_box, "Поведение", ["Активное", "Пассивное"], 0 if active else 1,
		func(index: int): behavior_selected.emit(index))
	_sparring_choice(overlay_box, "Сложность", levels, difficulty, func(index: int): difficulty_selected.emit(index))
	_label(overlay_box, "Выбор другой модели начинает новый бой", 14, MUTED)
	_button(overlay_box, "Назад", _back_from_submenu, true, "back").grab_focus()

func _show_controls() -> void:
	_open_overlay("controls")
	_label(overlay_box, "Управление", 33)
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 20)
	keys.add_theme_constant_override("v_separation", 7)
	overlay_box.add_child(keys)
	for binding: Array in [
		["WASD / мышь", "Передвижение и обзор"],
		["Пробел", "Прыжок"],
		["ЛКМ / ПКМ / F", "Обычный, тяжёлый удар и удар ногой"],
		["Q", "Удерживайте для блока, нажмите перед ударом для парирования"],
		["Alt", "Уклонение"],
		["1–5", "Таран, Шквал, Разворот, Броня, Подзарядка"],
		["C", "Первое / третье лицо"],
		["E", "Терминал и контейнер · удерживайте для ремонта"],
		["K", "Прокачка навыков на полигоне"],
		["Esc", "Пауза и настройки"],
	]:
		_label(keys, binding[0], 16, CYAN)
		var description := _label(keys, binding[1], 16)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(overlay_box, "Комбо  ·  ЛКМ → F  или  ЛКМ ×2 → ЛКМ / ПКМ", 15, MUTED)
	_button(overlay_box, "Назад", _back_from_submenu, true, "back").grab_focus()

func show_loadout(selected: Array[String]) -> void:
	_open_overlay("loadout", 666)
	_label(overlay_box, "Панель навыков", 36)
	var count := _label(overlay_box, "", 16, CYAN)
	var choices: Dictionary[String, CheckButton] = {}
	for kind: String in Player.SKILLS:
		var data: Dictionary = Player.SKILLS[kind]
		var option := CheckButton.new()
		option.text = "%s     %s" % [data["key"], data["name"]]
		option.add_theme_font_size_override("font_size", 19)
		option.add_theme_color_override("font_color", data["color"])
		option.set_pressed_no_signal(kind in selected)
		overlay_box.add_child(option)
		_label(overlay_box, "%s  ·  %d эн.  ·  КД %d с" % [
			data["effect"] % data["power"], data["cost"], data["cooldown"]], 15, MUTED)
		choices[kind] = option
	var launch := _button(overlay_box, "Запустить испытание", func():
		var active: Array[String] = []
		for kind in choices:
			if choices[kind].button_pressed:
				active.append(kind)
		loadout_confirmed.emit(active), true, "play")
	var refresh := func(_pressed: bool):
		var total := 0
		for option in choices.values():
			total += int(option.button_pressed)
		for option in choices.values():
			option.disabled = total >= 3 and not option.button_pressed
		launch.disabled = total != 3
		count.text = "Активные навыки  %d / 3" % total
		if total == 3:
			count.text += "  ·  Снимите отметку, чтобы заменить навык"
	for option in choices.values():
		option.toggled.connect(refresh)
	refresh.call(false)
	_button(overlay_box, "Отмена", func(): resume_requested.emit(), false, "back")
	launch.grab_focus()

func show_trial_results(result: Dictionary) -> void:
	_open_overlay("results", 610)
	_label(overlay_box, "Испытания завершены", 38)
	_label(overlay_box, "Оценка %s    ·    +%d монет" % [result["rank"], result["earned"]], 27, GOLD)
	_label(overlay_box, "Всего монет  %d" % result["coins"], 17, MUTED)
	overlay_box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	overlay_box.add_child(grid)
	var seconds := floori(result["elapsed"])
	for row in [
		["Время до победы", "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]],
		["Урон / попадания", "%d / %d" % [result["damage"], result["hits"]]],
		["Самый сильный удар", str(result["max_hit"])],
		["HP после боя", "%d / 100" % result["hp"]],
		["Парирования", str(result["parries"])],
		["Подобранные батареи", str(result["batteries"])],
		["Повторные попытки", str(result["failures"])],
	]:
		var caption := _label(grid, row[0], 17, MUTED)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(grid, row[1], 17)
	_button(overlay_box, "Новое прохождение", func(): trial_restart_requested.emit(), true, "reset").grab_focus()
	_button(overlay_box, "Осмотреть сектор", func(): resume_requested.emit(), false, "back")
	_button(overlay_box, "В главное меню", func(): main_menu_requested.emit(), false, "home")

func show_upgrades(player: Player) -> void:
	submenu_parent = "pause" if screen == "pause" else "play"
	_open_overlay("upgrades", 720)
	_label(overlay_box, "Прокачка навыков", 36)
	_label(overlay_box, "Меняйте уровни свободно и проверяйте их в бою.", 16, MUTED)
	for kind: String in Player.SKILLS:
		_upgrade_row(player, kind)
	var back_caption := "Назад" if submenu_parent == "pause" else "Вернуться к игре"
	_button(overlay_box, back_caption, _back_from_submenu, true, "back").grab_focus()

func _upgrade_row(player: Player, kind: String) -> void:
	var data: Dictionary = Player.SKILLS[kind]
	var accent: Color = data["color"]
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", _style(Color("#172631"), EDGE.lerp(accent, 0.28), 8))
	overlay_box.add_child(tile)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	tile.add_child(row)
	var key := _label(row, data["key"], 18, accent)
	key.custom_minimum_size.x = 22
	var description := _vbox(row, 2)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(description, data["name"], 19)
	var effect := _label(description, "", 15, MUTED)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 7)
	controls.alignment = HBoxContainer.ALIGNMENT_CENTER
	row.add_child(controls)
	var minus := _button(controls, "−", func(): player.change_skill_level(kind, -1))
	minus.name = "Decrease_" + kind
	minus.accessibility_name = "Понизить уровень: " + data["name"]
	var rank := _label(controls, "", 15)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.custom_minimum_size.x = 73
	var plus := _button(controls, "+", func(): player.change_skill_level(kind, 1))
	plus.name = "Increase_" + kind
	plus.accessibility_name = "Повысить уровень: " + data["name"]
	minus.custom_minimum_size.x = 40
	plus.custom_minimum_size.x = 40
	var refresh := func():
		var level := player.skill_level(kind)
		var power := player.skill_power(kind)
		rank.text = "Ур. %d / %d" % [level, Player.MAX_SKILL_LEVEL]
		minus.disabled = level <= 1
		plus.disabled = level >= Player.MAX_SKILL_LEVEL
		effect.text = (data["effect"] % power) + "  ·  КД %d с" % data["cooldown"]
	minus.pressed.connect(refresh)
	plus.pressed.connect(refresh)
	refresh.call()

func _back_from_submenu() -> void:
	match submenu_parent:
		"main": main_menu_requested.emit()
		"pause": pause_requested.emit()
		"play": resume_requested.emit()

func _show_settings() -> void:
	_open_overlay("settings")
	_label(overlay_box, "Настройки", 36)
	var mouse_slider := _slider("Чувствительность мыши", 40.0, 240.0, sensitivity, func(value: float):
		sensitivity = value
		settings_changed.emit(sensitivity, volume, camera_shake))
	_slider("Общая громкость", 0.0, 100.0, volume, func(value: float):
		volume = value
		settings_changed.emit(sensitivity, volume, camera_shake))
	var shake := CheckButton.new()
	shake.text = "Встряска камеры от ударов"
	shake.add_theme_font_size_override("font_size", 17)
	shake.custom_minimum_size.y = 40
	shake.button_pressed = camera_shake
	shake.toggled.connect(func(value: bool):
		camera_shake = value
		settings_changed.emit(sensitivity, volume, camera_shake))
	overlay_box.add_child(shake)
	_button(overlay_box, "Назад", _back_from_submenu, true, "back")
	mouse_slider.grab_focus()

func _slider(title: String, minimum: float, maximum: float, value: float, action: Callable) -> HSlider:
	var group := _vbox(overlay_box, 8)
	var row := HBoxContainer.new()
	group.add_child(row)
	var caption := _label(row, title, 17)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var readout := _label(row, "%d%%" % value, 17, CYAN)
	var slider := HSlider.new()
	slider.accessibility_name = title
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 1.0
	slider.value = value
	slider.custom_minimum_size.y = 22
	var track := _style(Color("#081219"), EDGE, 4)
	track.set_content_margin_all(3.0)
	slider.add_theme_stylebox_override("slider", track)
	var fill := _style(CYAN.darkened(0.35), CYAN.darkened(0.3), 4)
	fill.set_content_margin_all(3.0)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.value_changed.connect(func(new_value: float):
		readout.text = "%d%%" % new_value
		action.call(new_value))
	group.add_child(slider)
	return slider

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			match screen:
				"play": pause_requested.emit()
				"pause", "loadout", "results": resume_requested.emit()
				"settings", "controls", "sparring", "upgrades": _back_from_submenu()
		KEY_K:
			if screen == "play":
				upgrades_requested.emit()
			elif screen == "upgrades":
				_back_from_submenu()
		_:
			return
	get_viewport().set_input_as_handled()

func set_vitals(hp: int, energy: float) -> void:
	hp_bar.value = hp
	hp_text.text = "HP КОРПУСА  %d / 100" % hp
	energy_bar.value = energy
	energy_text.text = "ЭНЕРГИЯ  %d%%" % roundi(energy)

func set_enemy(title: String, hp: int, max_hp: int, settings: String, show_bar: bool) -> void:
	enemy_panel.visible = show_bar
	enemy_bar.max_value = max_hp
	enemy_bar.value = hp
	enemy_text.text = "%s   %d / %d" % [title.to_upper(), hp, max_hp]
	enemy_settings.text = settings

func clear_combat_feedback() -> void:
	hit_left = 0.0
	hit_text.hide()
	crosshair.hit_left = 0.0
	crosshair.queue_redraw()
	flash_left = 0.0
	damage_flash.color.a = 0.0
	set_aim(false)

func set_status(value: String, color: Color = INK, duration: float = 2.8) -> void:
	status_text.text = value
	status_text.add_theme_color_override("font_color", color)
	status_panel.show()
	status_left = duration

func set_aim(target_ready: bool, part_text := "") -> void:
	if crosshair.target_ready != target_ready:
		crosshair.target_ready = target_ready
		crosshair.queue_redraw()
	if aim_part.text != part_text:
		aim_part.text = part_text
		aim_part.visible = not part_text.is_empty()

func show_hit(value: String, color: Color, confirmed := true) -> void:
	hit_text.text = value
	hit_text.add_theme_color_override("font_color", color)
	hit_text.show()
	if confirmed:
		crosshair.hit_left = 0.16
		crosshair.hit_color = color
		crosshair.queue_redraw()
	hit_left = 0.7

func flash_damage() -> void:
	flash_left = 0.3

func tick(cooldown: float, blocking: bool, parrying: bool, dodging: bool,
		counter: bool, combo_step: int) -> void:
	if dodging:
		cooldown_text.text = "Уклонение"
	elif parrying:
		cooldown_text.text = "Окно парирования"
	elif counter:
		cooldown_text.text = "Контрудар  ·  отпустите Q и атакуйте"
	elif blocking:
		cooldown_text.text = "Блок активен"
	elif combo_step == 1:
		cooldown_text.text = "Продолжите серию  ·  ЛКМ или F"
	elif combo_step == 2:
		cooldown_text.text = "Финал серии  ·  ЛКМ или ПКМ"
	else:
		cooldown_text.text = "Восстановление: %.1f с" % cooldown if cooldown > 0.0 else "Готов к атаке"

func _process(delta: float) -> void:
	if screen != "play": return
	if status_left > 0.0:
		status_left -= delta
		if status_left <= 0.0: status_panel.hide()
	if hit_left > 0.0:
		hit_left -= delta
		if hit_left <= 0.0:
			hit_text.hide()
	if crosshair.hit_left > 0.0:
		crosshair.hit_left -= delta
		if crosshair.hit_left <= 0.0:
			crosshair.queue_redraw()
	flash_left = maxf(0.0, flash_left - delta)
	damage_flash.color = Color(1, 0.10, 0.08, flash_left * 0.6)
