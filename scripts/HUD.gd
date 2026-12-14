extends CanvasLayer

signal start_requested(sparring: bool)
signal pause_requested
signal resume_requested
signal restart_requested(to_menu: bool)

const BG := Color(0.035, 0.065, 0.10, 0.94)
const EDGE := Color(0.19, 0.30, 0.40, 1.0)
const INK := Color(0.88, 0.94, 1.0)
const MUTED := Color(0.60, 0.73, 0.83)
const CYAN := Color(0.22, 0.85, 0.95)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.35, 0.32)
const GREEN := Color(0.34, 0.89, 0.57)

var root: Control
var gameplay: Control
var overlay: ColorRect
var overlay_box: VBoxContainer
var phase_label: Label
var objective: Label
var training: Label
var coins: Label
var time_label: Label
var camera_label: Label
var mode_label: Label
var hp_bar: ProgressBar
var energy_bar: ProgressBar
var enemy_bar: ProgressBar
var hp_text: Label
var energy_text: Label
var enemy_text: Label
var enemy_panel: PanelContainer
var status_text: Label
var status_panel: PanelContainer
var hint_text: Label
var hint_panel: PanelContainer
var cooldown_text: Label
var crosshair: Label
var hit_text: Label
var damage_flash: ColorRect
var status_left: float = 0.0
var hit_left: float = 0.0
var flash_left: float = 0.0
var aim_ready: bool = false
var screen: String = "menu"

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
	show_menu()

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
	# Fixed-size objective card: no container minimum-size propagation or wrapping.
	var left := Panel.new()
	left.name = "ObjectivePanel"
	gameplay.add_child(left)
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left.position = Vector2(20, 18)
	left.size = Vector2(280, 68)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_stylebox_override("panel", _style(BG, EDGE, 10))
	phase_label = _label(left, "01  /  ТРЕНИРОВКА", 14, GOLD)
	phase_label.clip_text = true
	phase_label.position = Vector2(12, 9)
	phase_label.size = Vector2(160, 20)
	training = _label(left, "Груши: 0 / 2", 13, MUTED)
	training.clip_text = true
	training.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	training.position = Vector2(174, 9)
	training.size = Vector2(94, 20)
	objective = _label(left, "Поразите обе груши", 17)
	objective.clip_text = true
	objective.position = Vector2(12, 34)
	objective.size = Vector2(256, 24)
	var right := _vbox(_panel(gameplay, Vector4(1,0,1,0), Vector4(-264,18,-20,130)))
	coins = _label(right, "МОНЕТЫ  0", 24, GOLD)
	mode_label = _label(right, "Режим: тренировка", 15, MUTED)
	time_label = _label(right, "00:00  •  Удары: 0", 16)
	var stats := _vbox(_panel(gameplay, Vector4(0,1,0,1), Vector4(20,-142,324,-20)))
	hp_text = _label(stats, "КОРПУС  100 / 100", 15, INK)
	hp_bar = _bar(stats, RED, 12)
	energy_text = _label(stats, "ЭНЕРГИЯ  100%", 15, INK)
	energy_bar = _bar(stats, CYAN, 12)
	camera_label = _label(stats, "Камера: третье лицо  [C]", 14, MUTED)
	var controls := _vbox(_panel(gameplay, Vector4(1,1,1,1), Vector4(-328,-155,-20,-20)))
	_label(controls, "БОЕВЫЕ ПРИЁМЫ", 15, CYAN)
	_label(controls, "ЛКМ / Space   —   удар   20", 16)
	_label(controls, "ПКМ   —   тяжёлый   35", 16)
	_label(controls, "F   —   ногой   25     Q   —   блок", 15)
	cooldown_text = _label(controls, "Готов к атаке", 14, GREEN)
	enemy_panel = _panel(gameplay, Vector4(0.5,0,0.5,0), Vector4(-194,18,194,88), RED)
	var enemy_v := _vbox(enemy_panel)
	enemy_text = _label(enemy_v, "СОПЕРНИК   100 / 100", 17, RED)
	enemy_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy_bar = _bar(enemy_v, RED, 13)
	enemy_panel.hide()
	status_panel = _panel(gameplay, Vector4(0.5,1,0.5,1), Vector4(-282,-130,282,-78))
	status_text = _label(status_panel, "", 17)
	status_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_panel.hide()
	hint_panel = _panel(gameplay, Vector4(0.5,1,0.5,1), Vector4(-270,-68,270,-20), GOLD)
	hint_text = _label(hint_panel, "", 16, GOLD)
	hint_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_panel.hide()
	crosshair = _label(gameplay, "+", 28, INK)
	crosshair.anchor_left = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -18
	crosshair.offset_right = 18
	crosshair.offset_top = -23
	crosshair.offset_bottom = 23
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hit_text = _label(gameplay, "", 23, GOLD)
	hit_text.anchor_left = 0.5
	hit_text.anchor_right = 0.5
	hit_text.anchor_top = 0.5
	hit_text.anchor_bottom = 0.5
	hit_text.offset_left = -140
	hit_text.offset_right = 140
	hit_text.offset_top = 30
	hit_text.offset_bottom = 65
	hit_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hit_text.hide()
	damage_flash = ColorRect.new()
	gameplay.add_child(damage_flash)
	damage_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	damage_flash.color = Color(1,0.10,0.08,0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE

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

func show_menu() -> void:
	screen = "menu"
	gameplay.hide()
	overlay.show()
	_clear_overlay()
	_center_label("STEEL CLASH", 48, CYAN)
	_center_label("БОЕВАЯ АРЕНА  /  ИСПЫТАНИЕ", 17, GOLD)
	_center_label("Поразите две груши, победите робота и заберите награду.", 18, INK)
	_button("ТРЕНИРОВКА  •  неподвижный противник", func(): start_requested.emit(false), true)
	_button("СПАРРИНГ  •  противник отвечает ударами", func(): start_requested.emit(true))
	_center_label("WASD — движение  ·  мышь — обзор  ·  C — камера\nЛКМ / Space — удар  ·  ПКМ — тяжёлый  ·  F — ногой\nQ — удерживать блок  ·  Esc — пауза  ·  R — заново", 15, MUTED)

func show_play(sparring: bool) -> void:
	screen = "play"
	overlay.hide()
	gameplay.show()
	mode_label.text = "Режим: спарринг" if sparring else "Режим: тренировка"

func show_pause() -> void:
	screen = "pause"
	overlay.show()
	_clear_overlay()
	_center_label("ПАУЗА", 38, CYAN)
	_button("Продолжить", func(): resume_requested.emit(), true)
	_button("Начать заново", func(): restart_requested.emit(false))
	_button("В главное меню", func(): restart_requested.emit(true))

func show_result(won: bool, reward: int, elapsed: float, hits: int, attempts: int, hp: int) -> void:
	screen = "result"
	overlay.show()
	_clear_overlay()
	_center_label("ПОБЕДА" if won else "ПОРАЖЕНИЕ", 42, GREEN if won else RED)
	_center_label("Награда: +%d монет" % reward if won else "Корпус робота разрушен", 24, GOLD)
	var accuracy := roundi(float(hits) * 100.0 / float(maxi(1, attempts)))
	_center_label("Время: %s    •    Попадания: %d / %d\nТочность: %d%%    •    Остаток HP: %d" % [_format_time(elapsed), hits, attempts, accuracy, hp], 18, INK)
	_button("Повторить испытание", func(): restart_requested.emit(false), true)
	_button("В главное меню", func(): restart_requested.emit(true))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if screen == "play": pause_requested.emit()
			elif screen == "pause": resume_requested.emit()
			else: return
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_R and screen != "menu":
			restart_requested.emit(false)
			get_viewport().set_input_as_handled()

func set_objective(step: String, value: String, count: int) -> void:
	phase_label.text = step
	objective.text = value
	training.text = "Груши: %d / 2" % count
	training.visible = step.begins_with("01")

func set_vitals(hp: int, energy: float) -> void:
	hp_bar.value = hp
	hp_text.text = "КОРПУС  %d / 100" % hp
	energy_bar.value = energy
	energy_text.text = "ЭНЕРГИЯ  %d%%" % roundi(energy)

func set_enemy(hp: int, show_bar: bool) -> void:
	enemy_panel.visible = show_bar
	enemy_bar.value = hp
	enemy_text.text = "СОПЕРНИК   %d / 100" % hp

func set_coins(amount: int) -> void:
	coins.text = "МОНЕТЫ  %d" % amount

func set_camera(first: bool) -> void:
	camera_label.text = "Камера: %s  [C]" % ("первое лицо" if first else "третье лицо")

func set_status(value: String, color: Color = INK, duration: float = 2.8) -> void:
	status_text.text = value
	status_text.add_theme_color_override("font_color", color)
	status_panel.show()
	status_left = duration

func set_hint(value: String) -> void:
	hint_text.text = value
	hint_panel.visible = not value.is_empty()

func set_aim(point: Vector2, target_ready: bool) -> void:
	aim_ready = target_ready
	crosshair.anchor_left = 0.0
	crosshair.anchor_right = 0.0
	crosshair.anchor_top = 0.0
	crosshair.anchor_bottom = 0.0
	crosshair.position = point - crosshair.size * 0.5
	if hit_left <= 0.0:
		crosshair.add_theme_color_override("font_color", GREEN if aim_ready else INK)

func show_hit(value: String, color: Color) -> void:
	hit_text.text = value
	hit_text.add_theme_color_override("font_color", color)
	hit_text.show()
	crosshair.add_theme_color_override("font_color", color)
	hit_left = 0.7

func flash_damage() -> void:
	flash_left = 0.3

func tick(elapsed: float, hits: int, cooldown: float, blocking: bool) -> void:
	time_label.text = "%s  •  Попадания: %d" % [_format_time(elapsed), hits]
	cooldown_text.text = "БЛОК АКТИВЕН" if blocking else ("Восстановление: %.1f с" % cooldown if cooldown > 0 else "Готов к атаке")

func _format_time(value: float) -> String:
	var secs := int(value)
	return "%02d:%02d" % [int(float(secs) / 60.0), secs % 60]

func _process(delta: float) -> void:
	if screen != "play": return
	if status_left > 0.0:
		status_left -= delta
		if status_left <= 0.0: status_panel.hide()
	if hit_left > 0.0:
		hit_left -= delta
		if hit_left <= 0.0:
			hit_text.hide()
			crosshair.add_theme_color_override("font_color", GREEN if aim_ready else INK)
	flash_left = maxf(0.0, flash_left - delta)
	damage_flash.color = Color(1, 0.10, 0.08, flash_left * 0.6)
