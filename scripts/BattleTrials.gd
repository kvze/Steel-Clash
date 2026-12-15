extends Node3D

signal loadout_requested
signal results_requested(result: Dictionary)

const Facility = preload("res://scripts/TrialFacility.gd")
const Player = preload("res://scripts/Player.gd")
const HUD = preload("res://scripts/HUD.gd")
const Robot = preload("res://scripts/CombatRobot.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")
const ROBOT_SCENE = preload("res://scenes/CombatRobot.tscn")
const BATTERY_SOUND = preload("res://audio/coin.wav")
const GATE_SOUND = preload("res://audio/gate.wav")
const VICTORY_SOUND = preload("res://audio/victory.wav")
const COINS_PATH := "user://steel_clash_rewards.cfg"
const REPAIR_SECONDS := 2.0
const DEFAULT_SKILLS: Array[String] = ["power_strike", "reinforce", "recharge"]
const ARMOR_PARTS: Array[StringName] = [&"ChestPlate", &"RightArm"]

enum Stage { PREPARATION, TECHNIQUE, DESTRUCTION, RECOVERY, ARENA, REWARD, FINISHED }

var facility := Facility.new()
var player: Player
var hud: HUD
var technique: Robot
var armored: Robot
var boss: Robot
var opponent: Opponent
var stage := Stage.PREPARATION
var boss_engaged := false
var elapsed := 0.0
var repair_time := 0.0
var failures := 0
var parries := 0
var battery_count := 0
var coins := 0
var rewards_path := COINS_PATH
var stats := Vector3i.ZERO
var room_stats: Dictionary[int, Vector3i] = {}
var loadout: Array[String] = DEFAULT_SKILLS.duplicate()
var run_result: Dictionary = {}
var sounds: Dictionary[AudioStream, AudioStreamPlayer] = {}

func _init(contender: Player, interface: HUD) -> void:
	player = contender
	hud = interface

func _ready() -> void:
	add_child(facility)
	technique = _make_robot("Тренировочный робот", 110, Color("#287995"), 1, -2.2)
	armored = _make_robot("Бронированный робот", 180, Color("#687789"), 2, -2.6)
	armored.structural_training = true
	armored.training_parts.assign(ARMOR_PARTS)
	boss = _make_robot("Титан", 180, Color("#ae563a"), 4, -2.45)
	var warning := MeshInstance3D.new()
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red.albedo_color = Color(1.0, 0.13, 0.035, 0.48)
	warning.material_override = red
	warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(warning)
	var ring := Rect2(global_position.x - 9.55, global_position.z + facility.center(4) - 8.8, 19.1, 17.6)
	opponent = Opponent.new(boss, player, warning, ring)
	opponent.set_profile(2)
	boss.configure("Титан", 180, Color("#ae563a"))
	_reset_boss()
	var config := ConfigFile.new()
	if config.load(rewards_path) == OK:
		coins = maxi(0, int(config.get_value("rewards", "coins", 0)))
	for stream: AudioStream in [BATTERY_SOUND, GATE_SOUND, VICTORY_SOUND]:
		var sound := AudioStreamPlayer.new()
		sound.stream = stream
		sound.volume_db = -9.0
		sound.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(sound)
		sounds[stream] = sound

func _make_robot(title: String, health: int, color: Color, room: int, depth: float) -> Robot:
	var robot := ROBOT_SCENE.instantiate() as Robot
	robot.title = title
	robot.max_hp = health
	robot.armor_color = color
	robot.show_idle_label = false
	robot.position = Vector3(0, 0.02, facility.center(room) + depth)
	robot.rotation.y = PI
	add_child(robot)
	return robot

func _reset_boss() -> void:
	boss_engaged = false
	opponent.difficulty_index = 2
	opponent.reset()

func new_run() -> void:
	stop_sounds()
	stage = Stage.PREPARATION
	elapsed = 0.0
	repair_time = 0.0
	failures = 0
	parries = 0
	battery_count = 0
	stats = Vector3i.ZERO
	room_stats.clear()
	run_result.clear()
	facility.reset_props()
	technique.reset()
	armored.reset()
	_reset_boss()
	_spawn(0, 4.65)

func _spawn(room: int, offset: float) -> void:
	player.global_transform = Transform3D(Basis.IDENTITY, to_global(Vector3(0, 0.02, facility.center(room) + offset)))
	player.pitch = -0.10
	player.camera_rig.rotation.x = player.pitch
	player.restore()
	player.reset_physics_interpolation()

func launch(selected: Array[String]) -> void:
	if stage != Stage.PREPARATION or selected.size() != 3:
		return
	loadout.assign(selected)
	player.active_skills.assign(loadout)
	_advance(Stage.TECHNIQUE, "Терминал активирован. Сектор 02 открыт")

func room_at_player() -> int:
	return clampi(floori((9.0 - to_local(player.global_position).z) / Facility.ROOM_LENGTH), 0, 5)

func can_hit(target: Node3D) -> bool:
	match stage:
		Stage.TECHNIQUE:
			return target == technique
		Stage.DESTRUCTION:
			return target == armored
		Stage.ARENA:
			return target == boss and boss_engaged and opponent.player_in_ring()
		_:
			return false

func register_hit(target: Robot, kind: String, finisher: String, amount: int) -> void:
	stats = _with_hit(stats, amount)
	var room := room_at_player()
	room_stats[room] = _with_hit(room_stats.get(room, Vector3i.ZERO), amount)
	match stage:
		Stage.TECHNIQUE:
			if kind in ["power_strike", "rapid_strikes", "spin_strike"] or (
					not finisher.is_empty() and finisher != "Контрудар"):
				_advance(Stage.DESTRUCTION, "Техника подтверждена. Сектор 03 открыт")
			elif technique.hp == 0:
				technique.reset.call_deferred()
		Stage.DESTRUCTION:
			if ARMOR_PARTS.all(func(part: StringName) -> bool: return armored.part_hp[part] == 0):
				player.calibration_feedback()
				player.camera_impact(0.7)
				hud.flash_damage()
				_advance(Stage.RECOVERY, "Разряд стенда повредил корпус. Сектор 04 открыт")
		Stage.ARENA:
			if target == boss and boss.hp == 0:
				opponent.cancel_action()
				_advance(Stage.REWARD, "Титан повержен. Контейнер доступен")
				_play(VICTORY_SOUND)

func _with_hit(previous: Vector3i, amount: int) -> Vector3i:
	return Vector3i(previous.x + amount, previous.y + 1, maxi(previous.z, amount))

func _advance(next: Stage, feedback: String) -> void:
	facility.gates[int(next) - 1].set_open(true)
	stage = next
	hud.set_status(feedback, HUD.GREEN, 3.6)
	if next != Stage.REWARD:
		_play(GATE_SOUND)

func retry_arena() -> void:
	failures += 1
	_reset_boss()
	stage = Stage.RECOVERY
	facility.gates[3].set_open(false)
	_spawn(3, 3.65)
	hud.set_status("Поражение. Пройдите ремонт для повторного боя", HUD.RED, 4.0)

func tick(delta: float) -> void:
	if stage > Stage.PREPARATION and stage < Stage.REWARD:
		elapsed += delta
	if stage == Stage.ARENA:
		if not boss_engaged and to_local(player.global_position).z < facility.center(4) + 6.35:
			boss_engaged = true
			facility.gates[3].set_open(false)
			_play(GATE_SOUND)
		if boss_engaged:
			opponent.tick(delta)
	var prompt := ""
	var repair_progress := -1.0
	if stage == Stage.PREPARATION and _near(facility.terminal, 2.55):
		prompt = "[E]  Открыть панель навыков"
		if Input.is_action_just_pressed("interact"):
			loadout_requested.emit()
	elif stage in [Stage.RECOVERY, Stage.ARENA] and not boss_engaged and _near(facility.station, 1.78):
		if stage == Stage.RECOVERY or player.hp < 100 or player.chest_condition < 100 or player.drive_condition < 100:
			prompt = "[E]  Удерживайте для ремонта"
			if Input.is_action_pressed("interact"):
				repair_time += delta
			else:
				repair_time = 0.0
			repair_progress = clampf(repair_time / REPAIR_SECONDS, 0.0, 1.0)
			if repair_time >= REPAIR_SECONDS:
				player.restore()
				if stage == Stage.RECOVERY:
					_advance(Stage.ARENA, "Корпус и приводы восстановлены. Арена открыта")
				repair_progress = -1.0
				prompt = ""
	elif stage == Stage.REWARD and _near(facility.reward, 2.55):
		prompt = "[E]  Открыть контейнер"
		if Input.is_action_just_pressed("interact") and _claim_reward():
			prompt = ""
	elif stage == Stage.FINISHED and _near(facility.reward, 2.55):
		prompt = "[E]  Показать результаты"
		if Input.is_action_just_pressed("interact"):
			results_requested.emit(run_result)
	if repair_progress < 0.0:
		repair_time = 0.0
	facility.set_repair_glow(maxf(0.0, repair_progress))
	if stage in [Stage.TECHNIQUE, Stage.DESTRUCTION, Stage.RECOVERY, Stage.ARENA]:
		_collect_battery()
	hud.set_interaction(prompt, repair_progress)
	refresh_hud()

func refresh_hud() -> void:
	var room := room_at_player()
	var objective: String
	match stage:
		Stage.PREPARATION:
			objective = "Подойдите к терминалу. Выберите три навыка и запустите испытание."
		Stage.TECHNIQUE:
			objective = "Завершите комбо (ЛКМ → F) или попадите атакующим навыком (1–3)."
		Stage.DESTRUCTION:
			var plate := "✓" if armored.part_hp[&"ChestPlate"] == 0 else "◇"
			var arm := "✓" if armored.part_hp[&"RightArm"] == 0 else "◇"
			objective = "Сбейте указанные детали.\n%s Нагрудная броня\n%s Правая рука (слева, если встать напротив)" % [plate, arm]
		Stage.RECOVERY:
			objective = "Встаньте на ремонтную платформу и удерживайте E."
		Stage.ARENA:
			objective = "Одолейте Титана. Парируйте на Q или уклоняйтесь на Alt от красных секторов."
		Stage.REWARD:
			objective = "Заберите монеты в контейнере за ареной."
		_:
			objective = "Награда получена."
	var next_room := mini(stage, Stage.REWARD)
	if room < next_room:
		objective = "Следующий сектор %02d. %s" % [next_room + 1, objective]
	hud.set_trial_brief("%02d / 06     %s" % [room + 1, Facility.ROOM_NAMES[room]], objective,
		"НАГРУДНИК %d%%   ·   ПРИВОДЫ %d%%" % [player.chest_condition, player.drive_condition])
	hud.set_damage_stats(room_stats.get(room, Vector3i.ZERO))
	if room == Stage.TECHNIQUE and stage == Stage.TECHNIQUE:
		hud.set_enemy(technique.title, technique.hp, technique.max_hp, "МИШЕНЬ ДЛЯ КОМБО И НАВЫКОВ", true)
	else:
		hud.set_enemy(boss.title, boss.hp, boss.max_hp, "ФИНАЛЬНЫЙ СОПЕРНИК",
			room == Stage.ARENA and stage in [Stage.ARENA, Stage.REWARD])

func _near(node: Node3D, radius: float) -> bool:
	var offset := player.global_position - node.global_position
	return absf(offset.y) < 1.2 and Vector2(offset.x, offset.z).length_squared() <= radius * radius

func _collect_battery() -> void:
	for battery in facility.batteries:
		if battery.visible and player.stamina <= 99.0 and _near(battery, 0.95):
			var restored := mini(45, roundi(100.0 - player.stamina))
			player.restore_energy(45)
			battery.hide()
			battery_count += 1
			hud.set_status("Батарея  ·  +%d энергии" % restored, HUD.CYAN)
			_play(BATTERY_SOUND)

func _claim_reward() -> bool:
	var rank := "C"
	var earned := 100
	if failures == 0:
		rank = "A"
		earned = 150
		if elapsed <= 120.0 and player.hp >= 50:
			rank = "S"
			earned = 200
	elif failures == 1:
		rank = "B"
		earned = 125
	var config := ConfigFile.new()
	config.set_value("rewards", "coins", coins + earned)
	if config.save(rewards_path) != OK:
		hud.set_status("Не удалось сохранить монеты. Попробуйте открыть контейнер снова.", HUD.RED, 4.0)
		return false
	coins += earned
	stage = Stage.FINISHED
	facility.open_reward()
	_play(BATTERY_SOUND)
	run_result = {"rank": rank, "earned": earned, "coins": coins, "elapsed": elapsed,
		"damage": stats.x, "hits": stats.y, "max_hit": stats.z, "failures": failures,
		"parries": parries, "batteries": battery_count, "hp": player.hp}
	results_requested.emit(run_result)
	return true

func _play(stream: AudioStream) -> void:
	sounds[stream].play()

func stop_sounds() -> void:
	for sound in sounds.values():
		sound.stop()
