extends CanvasLayer

signal pause_requested
signal resume_requested
signal reset_requested
signal opponent_selected(index: int)
signal difficulty_selected(index: int)
signal behavior_selected(index: int)

const BG := Color(0.035, 0.065, 0.10, 0.94)
const EDGE := Color(0.19, 0.30, 0.40, 1.0)
const INK := Color(0.88, 0.94, 1.0)
const MUTED := Color(0.60, 0.73, 0.83)
const CYAN := Color(0.22, 0.85, 0.95)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.35, 0.32)
const GREEN := Color(0.34, 0.89, 0.57)
const Player = preload("res://scripts/Player.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")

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
var phase_label: Label
var objective: Label
var camera_label: Label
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
	var location := _vbox(_panel(gameplay, Vector4.ZERO, Vector4(20,18,366,99)))
	phase_label = _label(location, "СТАРТОВАЯ ЗОНА", 15, CYAN)
	objective = _label(location, "", 17)
	var stats := _vbox(_panel(gameplay, Vector4(0,1,0,1), Vector4(20,-142,324,-20)))
	hp_text = _label(stats, "КОРПУС  100 / 100", 15, INK)
	hp_bar = _bar(stats, RED, 12)
	energy_text = _label(stats, "ЭНЕРГИЯ  100%", 15, INK)
	energy_bar = _bar(stats, CYAN, 12)
	camera_label = _label(stats, "Камера: третье лицо  [C]", 14, MUTED)
	var controls := _vbox(_panel(gameplay, Vector4(1,1,1,1), Vector4(-382,-186,-20,-20)))
	_label(controls, "R — СБРОС ЗОНЫ  ·  ESC — ПАУЗА", 14, CYAN)
	_label(controls, "ЛКМ — удар   ·   ПКМ — тяжёлый   ·   F — ногой", 14)
	_label(controls, "Q — блок / парирование   ·   Alt — уклонение", 14)
	_label(controls, "Пробел — прыжок", 14)
	_label(controls, "Комбо   ЛКМ → F   ·   ЛКМ × 2 → ЛКМ / ПКМ", 14, GOLD)
	cooldown_text = _label(controls, "Готов к атаке", 14, GREEN)
	_build_skills()
	enemy_panel = _panel(gameplay, Vector4(0.5,0,0.5,0), Vector4(-194,18,194,104), RED)
	var enemy_v := _vbox(enemy_panel)
	enemy_text = _label(enemy_v, "СОПЕРНИК   100 / 100", 17, RED)
	enemy_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_bar = _bar(enemy_v, RED, 13)
	enemy_settings = _label(enemy_v, "", 14, MUTED)
	enemy_settings.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_panel.hide()
	status_panel = _panel(gameplay, Vector4(0.5,1,0.5,1), Vector4(-282,-154,282,-102))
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
		_label(title, "[%s]" % data["key"], 15, accent)
		_label(title, data["name"], 15)
		skill_labels[kind] = _label(box, "Готов", 13, MUTED)
		skill_bars[kind] = _bar(box, accent, 4)
	set_skills({}, 0.0, 100.0)

func set_skills(timers: Dictionary, armor_left: float, stamina: float) -> void:
	for kind: String in Player.SKILLS:
		var data: Dictionary = Player.SKILLS[kind]
		var timer: float = timers.get(kind, 0.0)
		var label: Label = skill_labels[kind]
		var bar: ProgressBar = skill_bars[kind]
		var value: String
		var shade := MUTED
		if kind == "reinforce" and armor_left > 0.0:
			value = "Активна  %.1f с" % armor_left
			shade = data["color"]
			bar.value = armor_left / float(data["duration"]) * 100.0
		else:
			bar.value = 100.0 * (1.0 - timer / float(data["cooldown"]))
			if timer > 0.0:
				value = "%.1f с" % (ceilf(timer * 10.0) / 10.0)
			elif stamina < float(data["cost"]):
				value = "Нужно %d эн." % data["cost"]
				shade = GOLD
			elif kind == "recharge":
				value = "Полная энергия" if stamina >= 100.0 else "+%d эн.  ·  готов" % data["energy"]
			else:
				value = "%d эн.  ·  готов" % data["cost"]
		if label.text != value:
			label.text = value
			label.add_theme_color_override("font_color", shade)

func _build_overlay() -> void:
	overlay = ColorRect.new()
	root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.015,0.028,0.045,0.80)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 530
	card.add_theme_stylebox_override("panel", _style(BG, CYAN, 16))
	center.add_child(card)
	overlay_box = _vbox(card, 12)

func _clear_overlay() -> void:
	for child in overlay_box.get_children():
		overlay_box.remove_child(child)
		child.queue_free()

func _center_label(value: String, size: int, color: Color) -> void:
	var l := _label(overlay_box, value, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _button(value: String, action: Callable, accent: bool = false) -> void:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size.y = 48
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style(Color(0.08,0.23,0.29) if accent else Color(0.08,0.13,0.20), CYAN if accent else EDGE, 8))
	b.add_theme_stylebox_override("hover", _style(Color(0.12,0.32,0.39), CYAN, 8))
	b.add_theme_stylebox_override("pressed", _style(Color(0.09,0.18,0.25), CYAN, 8))
	b.pressed.connect(action)
	overlay_box.add_child(b)

func show_play() -> void:
	screen = "play"
	overlay.hide()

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

func show_pause(arena: bool, profile: int, difficulty: int, active: bool) -> void:
	screen = "pause"
	overlay.show()
	_clear_overlay()
	_center_label("ПАУЗА", 38, CYAN)
	_button("Продолжить", func(): resume_requested.emit(), true)
	_button("Сбросить текущую зону", func(): reset_requested.emit())
	if arena:
		var choices := _vbox(overlay_box, 7)
		_label(choices, "СПАРРИНГ", 15, CYAN)
		var robots := Opponent.PROFILES.map(func(data: Dictionary): return data["name"])
		var levels := Opponent.DIFFICULTIES.map(func(data: Dictionary): return data["name"])
		_sparring_choice(choices, "Соперник", robots, profile, func(index: int): opponent_selected.emit(index))
		_sparring_choice(choices, "Поведение", ["Активное", "Пассивное"], 0 if active else 1,
			func(index: int): behavior_selected.emit(index))
		_sparring_choice(choices, "Сложность", levels, difficulty, func(index: int): difficulty_selected.emit(index))
		_label(choices, "Выбор другого робота начинает новый бой", 14, MUTED)
	_center_label("WASD — движение  ·  мышь — обзор  ·  C — камера\nЛКМ / ПКМ — удары  ·  F — ногой\nQ — защита  ·  Alt — уклонение  ·  Пробел — прыжок\n1 — Таран  ·  2 — Шквал  ·  3 — Разворот\n4 — Броня  ·  5 — Подзарядка", 16, MUTED)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if screen == "play":
				pause_requested.emit()
			else:
				resume_requested.emit()
		KEY_R:
			reset_requested.emit()
		_:
			return
	get_viewport().set_input_as_handled()

func set_zone(title: String, prompt: String, color: Color) -> void:
	phase_label.text = title
	phase_label.add_theme_color_override("font_color", color)
	objective.text = prompt

func set_vitals(hp: int, energy: float) -> void:
	hp_bar.value = hp
	hp_text.text = "КОРПУС  %d / 100" % hp
	energy_bar.value = energy
	energy_text.text = "ЭНЕРГИЯ  %d%%" % roundi(energy)

func set_enemy(title: String, hp: int, max_hp: int, settings: String, show_bar: bool) -> void:
	enemy_panel.visible = show_bar
	enemy_bar.max_value = max_hp
	enemy_bar.value = hp
	enemy_text.text = "%s   %d / %d" % [title.to_upper(), hp, max_hp]
	enemy_settings.text = settings

func set_camera(first: bool) -> void:
	camera_label.text = "Камера: %s  [C]" % ("первое лицо" if first else "третье лицо")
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
