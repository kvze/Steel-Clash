extends Node3D

const GREEN := Color(0.35, 0.92, 0.59)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.37, 0.30)
const CYAN := Color(0.25, 0.85, 1.0)
const RING := Rect2(-4, 2.5, 19, 9)
const PARRY_STUN := 1.05
const SETTINGS_PATH := "user://steel_clash_settings.cfg"
const Player = preload("res://scripts/Player.gd")
const Robot = preload("res://scripts/CombatRobot.gd")
const ImpactEffects = preload("res://scripts/RobotDamageEffects.gd")
const Bag = preload("res://scripts/TrainingBag.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")
const Trial = preload("res://scripts/BattleTrials.gd")

enum Zone { START, TRAINING, LAB, ARENA }
enum Round { READY, WON, LOST }

@onready var player = $Player
@onready var hud = $UI
@onready var menu_camera: Camera3D = $MenuCamera
@onready var enemy: Robot = $Blockout/ArenaZone/EnemyRobot
@onready var bags: Node3D = $Blockout/TrainingZone/Bags
@onready var dummies: Node3D = $Blockout/LabZone/Dummies
@onready var arena_entry: Marker3D = $Blockout/ArenaZone/Entry
@onready var threat_zone: MeshInstance3D = $Blockout/ArenaZone/ThreatZone
@onready var audio: Node = $Audio
@onready var steel_audio: Node = get_node_or_null("/root/SteelAudio")
@onready var world: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var sandbox_environment: Environment = world.environment
var impact_fx := ImpactEffects.new()

var zone := Zone.START
var round_state := Round.READY
var opponent: Opponent
var damage_stats: Dictionary[int, Vector3i] = {}
var default_sensitivity: float
var started := false
var trials: Trial
var in_trials := false
var sandbox_position: Transform3D
var sandbox_pitch := -0.16
var trial_environment: Environment

func _ready() -> void:
	process_physics_priority = 1
	add_child(impact_fx)
	opponent = Opponent.new(enemy, player, threat_zone, RING)
	opponent.attack_started.connect(_on_enemy_attack_started)
	opponent.attack_landed.connect(_resolve_enemy_attack)
	opponent.attack_evaded.connect(func(): hud.set_status("Вы вышли из зоны удара", GREEN))
	player.attack_started.connect(func(kind: String):
		_sound_at("servo", player.global_position + Vector3.UP, -3.0 if kind == "heavy" else -8.0))
	player.attack_started.connect(func(kind: String):
		if not in_trials or trials.boss_engaged:
			_current_opponent().observe_attack(kind))
	player.attack_hit.connect(_on_attack_hit)
	player.attack_missed.connect(_on_attack_missed)
	player.action_denied.connect(func(message: String): hud.set_status(message, GOLD))
	player.vitals_changed.connect(hud.set_vitals)
	player.player_defeated.connect(_on_player_defeated)
	hud.pause_requested.connect(_pause)
	hud.main_menu_requested.connect(_main_menu)
	hud.resume_requested.connect(_resume)
	hud.upgrades_requested.connect(_show_upgrades)
	hud.reset_requested.connect(_reset_training)
	hud.settings_changed.connect(_save_settings)
	hud.opponent_selected.connect(_select_opponent)
	hud.difficulty_selected.connect(_select_difficulty)
	hud.behavior_selected.connect(_select_behavior)
	hud.trials_requested.connect(_enter_trials)
	hud.sandbox_requested.connect(_enter_sandbox)
	hud.trial_restart_requested.connect(_restart_trials)
	hud.loadout_confirmed.connect(_launch_trials)
	sandbox_position = player.global_transform
	trial_environment = sandbox_environment.duplicate()
	trial_environment.ambient_light_color = Color("#96accb")
	trial_environment.ambient_light_energy = 0.24
	trial_environment.fog_density = 0.009
	trial_environment.fog_light_color = Color("#233042")
	default_sensitivity = player.mouse_sensitivity
	_load_settings()
	menu_camera.look_at(Vector3(10, 1.38, 4.7))
	_main_menu()

func _suspend() -> void:
	player.set_active(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _main_menu() -> void:
	_suspend()
	world.environment = sandbox_environment
	sun.show()
	menu_camera.make_current()
	hud.show_main_menu(started)

func _show_upgrades() -> void:
	if in_trials:
		hud.set_status("Выберите навыки на терминале в зоне подготовки", CYAN)
		return
	_suspend()
	hud.show_upgrades(player)

func _pause() -> void:
	_suspend()
	hud.show_pause(opponent.profile_index, opponent.difficulty_index, opponent.active)

func _resume() -> void:
	started = true
	world.environment = trial_environment if in_trials else sandbox_environment
	sun.visible = not in_trials
	if menu_camera.current:
		var camera: Camera3D = player.first_person_camera if player.first_person else player.third_person_camera
		camera.make_current()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.set_active(true)
	hud.show_play()

func _enter_trials() -> void:
	if in_trials:
		_resume()
		return
	sandbox_position = player.global_transform
	sandbox_pitch = player.pitch
	if not is_instance_valid(trials):
		trials = Trial.new(player, hud)
		trials.name = "BattleTrials"
		trials.position = Vector3(110, 0, 0)
		add_child(trials)
		trials.opponent.attack_started.connect(_on_enemy_attack_started)
		trials.opponent.attack_landed.connect(_resolve_enemy_attack)
		trials.opponent.attack_evaded.connect(func(): hud.set_status("Вы вышли из зоны удара", GREEN))
		trials.loadout_requested.connect(func():
			_suspend()
			hud.show_loadout(trials.loadout))
		trials.results_requested.connect(func(result: Dictionary):
			_suspend()
			hud.show_trial_results(result))
	in_trials = true
	trials.show()
	trials.process_mode = Node.PROCESS_MODE_INHERIT
	player.component_damage_enabled = true
	_restart_trials()

func _restart_trials() -> void:
	impact_fx.clear()
	hud.clear_combat_feedback()
	hud.set_interaction("")
	player.active_skills.assign(trials.loadout)
	trials.new_run()
	hud.set_trial_mode(true, player.active_skills)
	trials.refresh_hud()
	_resume()

func _launch_trials(selected: Array[String]) -> void:
	trials.launch(selected)
	hud.set_trial_mode(true, player.active_skills)
	_resume()

func _enter_sandbox() -> void:
	if in_trials:
		in_trials = false
		trials.stop_sounds()
		trials.hide()
		trials.process_mode = Node.PROCESS_MODE_DISABLED
		impact_fx.clear()
		player.component_damage_enabled = false
		player.active_skills.clear()
		player.global_transform = sandbox_position
		player.pitch = sandbox_pitch
		player.camera_rig.rotation.x = sandbox_pitch
		player.restore()
		player.reset_physics_interpolation()
		hud.clear_combat_feedback()
		hud.set_trial_mode(false, player.active_skills)
		zone = _zone_at(player.global_position)
		hud.set_damage_stats(damage_stats.get(zone, Vector3i.ZERO))
		_update_enemy_hud()
	_resume()

func _current_opponent() -> Opponent:
	return trials.opponent if in_trials else opponent

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	hud.sensitivity = clampf(float(config.get_value("game", "sensitivity", 100.0)), 40.0, 240.0)
	hud.volume = clampf(float(config.get_value("game", "volume", 100.0)), 0.0, 100.0)
	hud.camera_shake = bool(config.get_value("game", "camera_shake", true))
	_apply_settings(hud.sensitivity, hud.volume, hud.camera_shake)

func _save_settings(sensitivity: float, volume: float, shake: bool) -> void:
	_apply_settings(sensitivity, volume, shake)
	var config := ConfigFile.new()
	config.set_value("game", "sensitivity", sensitivity)
	config.set_value("game", "volume", volume)
	config.set_value("game", "camera_shake", shake)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Не удалось сохранить настройки Steel Clash (%s)" % error_string(error))

func _apply_settings(sensitivity: float, volume: float, shake: bool) -> void:
	player.mouse_sensitivity = default_sensitivity * sensitivity / 100.0
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_linear(0, maxf(0.001, volume / 100.0))
	player.set_camera_shake(shake)

func _zone_at(at: Vector3) -> Zone:
	if at.z < 0:
		return Zone.TRAINING if at.x < -2 else Zone.LAB
	return Zone.START if at.x < -8 else Zone.ARENA

func _physics_process(delta: float) -> void:
	var current := _zone_at(player.global_position)
	var inside := _inside_ring()
	if not in_trials and zone != current:
		zone = current
		hud.set_damage_stats(damage_stats.get(zone, Vector3i.ZERO))
	var aim: Dictionary = player.get_aim_hit()
	var target: Node3D = aim.get("collider")
	var ready := is_instance_valid(target) and (target != enemy or (inside and round_state == Round.READY))
	if in_trials:
		ready = is_instance_valid(target) and trials.can_hit(target)
	var part_text := ""
	if ready and target is Robot and aim.has("part"):
		var part_id: StringName = aim["part"]
		part_text = "%s  ·  %d / %d" % [target.part_name(part_id), target.part_hp[part_id], target.part_capacity[part_id]]
	hud.set_aim(ready, part_text)
	hud.tick(player.cooldown, player.block_held, player.parry_left > 0.0,
		player.dodge_left > 0.0, player.counter_left > 0.0, player.combo_step)
	hud.set_skills(player.skill_cooldowns, player.armor_left, player.stamina, player.skill_power("recharge"))
	if in_trials:
		trials.tick(delta)
		return
	if round_state == Round.READY:
		opponent.tick(delta)
	_update_enemy_hud()

func _update_enemy_hud() -> void:
	var difficulty: String = Opponent.DIFFICULTIES[opponent.difficulty_index]["name"]
	var mode := "Активный" if opponent.active else "Пассивный"
	hud.set_enemy(enemy.title, enemy.hp, enemy.max_hp, "%s  ·  %s" % [mode, difficulty],
		zone == Zone.ARENA and round_state != Round.LOST)

func _reset_training() -> void:
	impact_fx.clear()
	for bag: Bag in bags.get_children():
		bag.reset()
	for dummy: Robot in dummies.get_children():
		dummy.reset()
	_reset_arena()
	damage_stats.clear()
	hud.clear_combat_feedback()
	player.restore()
	zone = _zone_at(player.global_position)
	hud.set_damage_stats(Vector3i.ZERO)
	_update_enemy_hud()
	hud.set_status("Тренировка сброшена", GREEN)
	if get_tree().paused:
		_resume()

func _reset_arena(profile := -1) -> void:
	if player.global_position.distance_to(enemy.home.origin) < 2.0:
		_move_to_arena_entry()
	round_state = Round.READY
	if profile >= 0:
		opponent.set_profile(profile)
	else:
		opponent.reset()

func _select_opponent(index: int) -> void:
	if opponent.profile_index == index:
		return
	_reset_arena(index)
	damage_stats.erase(Zone.ARENA)
	zone = _zone_at(player.global_position)
	if zone == Zone.ARENA:
		hud.clear_combat_feedback()
		player.restore()
	hud.set_damage_stats(damage_stats.get(zone, Vector3i.ZERO))
	_update_enemy_hud()
	hud.set_status("Спарринг с роботом «%s» готов" % enemy.title, GREEN)

func _select_difficulty(index: int) -> void:
	opponent.difficulty_index = index
	_update_enemy_hud()

func _select_behavior(index: int) -> void:
	opponent.set_active(index == 0)
	_update_enemy_hud()
	hud.set_status("Активный спарринг" if opponent.active else "Пассивная тренировка", CYAN)

func _on_attack_hit(collider: Node3D, point: Vector3, kind: String, damage: int,
		critical: bool, finisher: String, part_id: StringName) -> void:
	var amount: int
	var color := GOLD if critical or kind == "heavy" else CYAN
	var detail := ""
	var guarded := false
	var current_opponent := _current_opponent()
	var fighter := current_opponent.robot
	if in_trials and not trials.can_hit(collider):
		player.clear_combo()
		return
	if not critical and Player.SKILLS.has(kind):
		color = Player.SKILLS[kind]["color"]
	if collider is Bag:
		var direction: Vector3 = -player.global_basis.z
		if kind == "spin_strike":
			var offset: Vector3 = collider.global_position - player.global_position
			direction = Vector3(offset.x, 0.0, offset.z).normalized()
		amount = collider.strike(damage, direction)
	elif collider is Robot and collider.hp > 0:
		if collider == enemy and (round_state != Round.READY or not _inside_ring()):
			player.clear_combo()
			hud.set_status("Войдите в ринг для боя" if round_state == Round.READY else "Esc → Сбросить тренировку", GOLD)
			return
		if collider == fighter:
			match current_opponent.defend_hit(kind):
				Opponent.Defense.DODGE:
					player.clear_combo()
					hud.show_hit("СОПЕРНИК УКЛОНИЛСЯ", Opponent.DODGE_COLOR, false)
					return
				Opponent.Defense.GUARD:
					guarded = true
					player.clear_combo()
					var penetration := 0.65 if kind in ["heavy", "kick", "power_strike", "spin_strike"] else 0.35
					damage = maxi(1, roundi(damage * penetration))
					color = Opponent.GUARD_COLOR
		var offset: Vector3 = point - (player.global_position + Vector3.UP * 1.25)
		offset.y *= 0.42
		var result: Dictionary = collider.strike(damage, part_id, point, offset.normalized(), kind, critical and not guarded)
		if result.is_empty():
			if in_trials and collider == trials.armored:
				hud.show_hit("ЦЕЛЬТЕСЬ В БРОНЮ ИЛИ ПРАВУЮ РУКУ", GOLD, false)
			else:
				_on_attack_missed(kind)
			return
		amount = result["damage"]
		if result["detached"]:
			detail = "%s  ·  ОТРЫВ" % collider.part_name(part_id)
		elif result["critical"]:
			detail = "%s  ·  КРИТ ДЕТАЛИ" % collider.part_name(part_id)
		if result["detached"] or result["critical"]:
			color = GOLD
		if in_trials:
			trials.register_hit(collider, kind, finisher, amount)
		if collider == fighter:
			if fighter.hp == 0 and not in_trials:
				_end_round(Round.WON)
			elif fighter.hp > 0:
				if critical or kind in ["heavy", "kick", "power_strike", "spin_strike"]:
					_stagger_enemy(kind, critical)
				elif fighter.attack_arms() == 0 or (current_opponent.attack_kind == "kick" and not fighter.can_kick()):
					current_opponent.cancel_action()
	else:
		_on_attack_missed(kind)
		return
	if not in_trials:
		var current := _zone_at(player.global_position)
		var stats: Vector3i = damage_stats.get(current, Vector3i.ZERO)
		stats = Vector3i(stats.x + amount, stats.y + 1, maxi(stats.z, amount))
		damage_stats[current] = stats
		hud.set_damage_stats(stats)
	var weighty := critical or kind in ["heavy", "kick", "power_strike", "spin_strike"]
	if collider is Bag:
		var dust: bool = weighty or collider.kind == Bag.Kind.ARMORED
		impact_fx.impact(point, player.global_position.direction_to(point), 20 if weighty else 9, dust, false, weighty)
	if weighty:
		player.camera_impact(0.94 if kind == "power_strike" else (0.78 if critical else 0.62))
	_hit_effect(point, color, "−%d" % amount)
	var value := "−%d" % amount
	if not detail.is_empty():
		value = "%s  ·  %s" % [detail, value]
	elif critical:
		value = "%s  ·  КРИТ  %s" % [finisher, value]
	if guarded:
		value = "БЛОК  ·  %s" % value
	hud.show_hit(value, color)
	_sound_at("crush" if weighty else "contact", point)

func _stagger_enemy(kind: String, critical: bool) -> void:
	var stun := 0.34 if kind == "heavy" else 0.24
	var force := 4.2 if kind == "kick" else (3.4 if kind == "heavy" else 2.4)
	if critical:
		stun = 0.62
		force += 1.0
	if kind == "power_strike":
		stun = maxf(stun, 0.58)
		force += 6.0
	elif kind == "spin_strike":
		stun = maxf(stun, 0.38)
		force += 1.2
	var current_opponent := _current_opponent()
	var away: Vector3 = current_opponent.robot.global_position - player.global_position
	away.y = 0.0
	current_opponent.interrupt(stun, away.normalized() * force)

func _on_attack_missed(_kind: String) -> void:
	hud.show_hit("ПРОМАХ", Color(0.7, 0.78, 0.82), false)

func _inside_ring() -> bool:
	return opponent.player_in_ring()

func _on_enemy_attack_started(title: String, duration: float) -> void:
	_play_sound("Warning")
	_sound_at("servo", _current_opponent().robot.global_position + Vector3.UP, -6.0)
	hud.set_status("%s  ·  Q перед ударом или Alt" % title, RED, duration + 0.12)

func _resolve_enemy_attack(damage: int) -> void:
	var current_opponent := _current_opponent()
	var taken: int = player.receive_damage(damage, current_opponent.last_attack_kind == "kick")
	if in_trials and not trials.boss_engaged:
		return
	if taken > 0:
		var at: Vector3 = player.global_position + Vector3.UP * 1.4
		var forward: Vector3 = -player.global_basis.z
		_sound_at("crush", at)
		impact_fx.impact(at + forward * 0.52, -forward, 17, true, false, taken >= 20)
		player.camera_impact(0.56 if taken < 20 else 0.88)
		hud.flash_damage()
	if not in_trials and round_state != Round.READY:
		return
	match player.last_defense:
		Player.Defense.PARRY:
			current_opponent.interrupt(PARRY_STUN, Vector3.ZERO)
			player.grant_counter(current_opponent.robot, PARRY_STUN)
			if in_trials:
				trials.parries += 1
			var point: Vector3 = player.global_position + Vector3.UP * 1.40
			var forward: Vector3 = -player.global_basis.z
			_sound_at("contact", point + forward)
			impact_fx.impact(point + forward * 0.75, forward, 21, false, false, true)
			player.camera_impact(0.37)
			hud.show_hit("ПАРИРОВАНИЕ", CYAN)
			hud.set_status("Парирование  ·  время для контрудара", CYAN, PARRY_STUN)
		Player.Defense.DODGE:
			hud.show_hit("УКЛОНЕНИЕ", CYAN, false)
			hud.set_status("Удар прошёл мимо", GREEN)
		Player.Defense.BLOCK:
			hud.set_status("Блок  ·  −%d HP" % taken, GOLD)
		_:
			if player.armor_left > 0.0:
				hud.set_status("Усиленная броня  ·  −%d HP" % taken, CYAN)
			else:
				hud.set_status("Получен удар  ·  −%d HP" % taken, RED)

func _move_to_arena_entry() -> void:
	player.global_transform = arena_entry.global_transform
	player.reset_physics_interpolation()

func _on_player_defeated() -> void:
	if in_trials:
		trials.retry_arena()
		return
	_end_round(Round.LOST)
	_move_to_arena_entry()
	player.restore()

func _end_round(result: Round) -> void:
	round_state = result
	opponent.cancel_action()
	if result == Round.WON:
		_play_sound("Victory")
		hud.set_status("Соперник побеждён  ·  Esc → Сбросить тренировку", GREEN, 4)
	else:
		hud.set_status("Корпус восстановлен у входа  ·  Esc → Сбросить тренировку", RED, 4)


func _hit_effect(point: Vector3, color: Color, value: String) -> void:
	var fx := Node3D.new()
	impact_fx.add_child(fx)
	fx.global_position = point
	var label := Label3D.new()
	label.text = value
	label.font_size = 48
	label.pixel_size = 0.0039
	label.outline_size = 6
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.position = player.global_basis.x * 0.22 + Vector3.UP * 0.24
	fx.add_child(label)
	var tween := fx.create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 0.86, 0.57).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	tween.finished.connect(fx.queue_free)

func _sound_at(cue: String, at: Vector3, level_db := 0.0) -> void:
	if steel_audio:
		steel_audio.play_at(cue, at, level_db)

func _play_sound(which: String) -> void:
	var s := audio.get_node_or_null(which) as AudioStreamPlayer
	if s: s.play()
