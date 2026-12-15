extends Node3D

const GREEN := Color(0.35, 0.92, 0.59)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.37, 0.30)
const CYAN := Color(0.25, 0.85, 1.0)
const RING := Rect2(-4, 2.5, 19, 9)
const PARRY_STUN := 1.05
const Player = preload("res://scripts/Player.gd")
const Robot = preload("res://scripts/CombatRobot.gd")
const ImpactEffects = preload("res://scripts/RobotDamageEffects.gd")
const Bag = preload("res://scripts/TrainingBag.gd")
const Opponent = preload("res://scripts/ArenaOpponent.gd")

enum Zone { START, TRAINING, LAB, ARENA }
enum Round { READY, WON, LOST }

@onready var player = $Player
@onready var hud = $UI
@onready var enemy: Robot = $Blockout/ArenaZone/EnemyRobot
@onready var bags: Node3D = $Blockout/TrainingZone/Bags
@onready var dummies: Node3D = $Blockout/LabZone/Dummies
@onready var arena_entry: Marker3D = $Blockout/ArenaZone/Entry
@onready var threat_zone: MeshInstance3D = $Blockout/ArenaZone/ThreatZone
@onready var audio: Node = $Audio
@onready var steel_audio: Node = get_node_or_null("/root/SteelAudio")
var impact_fx := ImpactEffects.new()

var zone := Zone.START
var round_state := Round.READY
var in_ring := false
var opponent: Opponent

func _ready() -> void:
	process_physics_priority = 1
	add_child(impact_fx)
	opponent = Opponent.new(enemy, player, threat_zone, RING)
	opponent.attack_started.connect(_on_enemy_attack_started)
	opponent.attack_landed.connect(_resolve_enemy_attack)
	opponent.attack_evaded.connect(func(): hud.set_status("Вы вышли из зоны удара", GREEN))
	player.attack_started.connect(func(kind: String):
		_sound_at("servo", player.global_position + Vector3.UP, -3.0 if kind == "heavy" else -8.0))
	player.attack_started.connect(opponent.observe_attack)
	player.attack_hit.connect(_on_attack_hit)
	player.attack_missed.connect(_on_attack_missed)
	player.action_denied.connect(func(message: String): hud.set_status(message, GOLD))
	player.vitals_changed.connect(hud.set_vitals)
	player.camera_changed.connect(hud.set_camera)
	player.player_defeated.connect(_on_player_defeated)
	hud.pause_requested.connect(_pause)
	hud.resume_requested.connect(_resume)
	hud.reset_requested.connect(_reset_zone)
	hud.opponent_selected.connect(_select_opponent)
	hud.difficulty_selected.connect(_select_difficulty)
	hud.behavior_selected.connect(_select_behavior)
	hud.set_camera(player.first_person)
	_show_zone()
	_resume()

func _pause() -> void:
	player.set_active(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_pause(_zone_at(player.global_position) == Zone.ARENA, opponent.profile_index,
		opponent.difficulty_index, opponent.active)

func _resume() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.set_active(true)
	hud.show_play()

func _zone_at(at: Vector3) -> Zone:
	if at.z < 0:
		return Zone.TRAINING if at.x < -2 else Zone.LAB
	return Zone.START if at.x < -8 else Zone.ARENA

func _physics_process(delta: float) -> void:
	var current := _zone_at(player.global_position)
	var inside := _inside_ring()
	if zone != current or inside != in_ring:
		zone = current
		in_ring = inside
		_show_zone()
	var aim: Dictionary = player.get_aim_hit()
	var target: Node3D = aim.get("collider")
	var ready := is_instance_valid(target) and (target != enemy or (inside and round_state == Round.READY))
	var part_text := ""
	if ready and target is Robot and aim.has("part"):
		var part_id: StringName = aim["part"]
		part_text = "%s  ·  %d / %d" % [target.part_name(part_id), target.part_hp[part_id], target.part_capacity[part_id]]
	hud.set_aim(ready, part_text)
	hud.tick(player.cooldown, player.block_held, player.parry_left > 0.0,
		player.dodge_left > 0.0, player.counter_left > 0.0, player.combo_step)
	hud.set_skills(player.skill_cooldowns, player.armor_left, player.stamina)
	if round_state == Round.READY:
		opponent.tick(delta)
	_update_enemy_hud()

func _update_enemy_hud() -> void:
	var difficulty: String = Opponent.DIFFICULTIES[opponent.difficulty_index]["name"]
	var mode := "Активный" if opponent.active else "Пассивный"
	hud.set_enemy(enemy.title, enemy.hp, enemy.max_hp, "%s  ·  %s  ·  Esc — настройки" % [mode, difficulty],
		zone == Zone.ARENA and round_state != Round.LOST)

func _show_zone() -> void:
	match zone:
		Zone.START:
			hud.set_zone("СТАРТОВАЯ ЗОНА", "Север → груши   ·   Восток → арена", CYAN)
		Zone.TRAINING:
			hud.set_zone("ТРЕНИРОВКА", "Три груши с разной отдачей", CYAN)
		Zone.LAB:
			hud.set_zone("ИСПЫТАНИЕ РАЗРУШЕНИЙ", "Цельтесь в детали  ·  R — восстановить", GOLD)
		Zone.ARENA:
			match round_state:
				Round.READY:
					var prompt := "Войдите в ринг для спарринга"
					if _inside_ring():
						prompt = "Q — защита  ·  Alt — уклонение" if opponent.active else "Мишень для отработки ударов"
					hud.set_zone("БОЕВАЯ АРЕНА", prompt, RED)
				Round.WON: hud.set_zone("БОЕВАЯ АРЕНА", "Победа  ·  R — новый бой", GREEN)
				Round.LOST: hud.set_zone("БОЕВАЯ АРЕНА", "Поражение  ·  R — реванш", RED)

func _reset_zone() -> void:
	impact_fx.clear()
	zone = _zone_at(player.global_position)
	match zone:
		Zone.TRAINING:
			for bag in bags.get_children():
				bag.reset()
			hud.set_status("Груши восстановлены", GREEN)
		Zone.LAB:
			for dummy in dummies.get_children():
				dummy.reset()
			hud.set_status("Роботы восстановлены", GREEN)
		Zone.ARENA:
			_reset_arena()
			hud.set_status("Новый бой готов", GREEN)
		_:
			hud.set_status("Корпус и энергия восстановлены", GREEN)
	player.restore()
	_show_zone()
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
	player.restore()
	_show_zone()
	_update_enemy_hud()
	hud.set_status("Спарринг с роботом «%s» готов" % enemy.title, GREEN)

func _select_difficulty(index: int) -> void:
	opponent.difficulty_index = index
	_update_enemy_hud()

func _select_behavior(index: int) -> void:
	opponent.set_active(index == 0)
	_show_zone()
	_update_enemy_hud()
	hud.set_status("Активный спарринг" if opponent.active else "Пассивная тренировка", CYAN)

func _on_attack_hit(collider: Node3D, point: Vector3, kind: String, damage: int,
		critical: bool, finisher: String, part_id: StringName) -> void:
	var amount: int
	var color := GOLD if critical or kind == "heavy" else CYAN
	var detail := ""
	var guarded := false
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
			hud.set_status("Войдите в ринг для боя" if round_state == Round.READY else "R — начать новый бой", GOLD)
			return
		if collider == enemy:
			match opponent.defend_hit(kind):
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
			_on_attack_missed(kind)
			return
		amount = result["damage"]
		if result["detached"]:
			detail = "%s  ·  ОТРЫВ" % collider.part_name(part_id)
		elif result["critical"]:
			detail = "%s  ·  КРИТ ДЕТАЛИ" % collider.part_name(part_id)
		if result["detached"] or result["critical"]:
			color = GOLD
		if collider == enemy:
			if enemy.hp == 0:
				_end_round(Round.WON)
			elif critical or kind in ["heavy", "kick", "power_strike", "spin_strike"]:
				_stagger_enemy(kind, critical)
			elif enemy.attack_arms() == 0 or (opponent.attack_kind == "kick" and not enemy.can_kick()):
				opponent.cancel_action()
	else:
		_on_attack_missed(kind)
		return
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
	var away: Vector3 = enemy.global_position - player.global_position
	away.y = 0.0
	opponent.interrupt(stun, away.normalized() * force)

func _on_attack_missed(_kind: String) -> void:
	hud.show_hit("ПРОМАХ", Color(0.7, 0.78, 0.82), false)

func _inside_ring() -> bool:
	return opponent.player_in_ring()

func _on_enemy_attack_started(title: String, duration: float) -> void:
	_play_sound("Warning")
	_sound_at("servo", enemy.global_position + Vector3.UP, -6.0)
	hud.set_status("%s  ·  Q перед ударом или Alt" % title, RED, duration + 0.12)

func _resolve_enemy_attack(damage: int) -> void:
	var taken: int = player.receive_damage(damage)
	if taken > 0:
		var at: Vector3 = player.global_position + Vector3.UP * 1.4
		var forward: Vector3 = -player.global_basis.z
		_sound_at("crush", at)
		impact_fx.impact(at + forward * 0.52, -forward, 17, true, false, taken >= 20)
		player.camera_impact(0.56 if taken < 20 else 0.88)
		hud.flash_damage()
	if round_state != Round.READY:
		return
	match player.last_defense:
		Player.Defense.PARRY:
			opponent.interrupt(PARRY_STUN, Vector3.ZERO)
			player.grant_counter(enemy, PARRY_STUN)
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
	_end_round(Round.LOST)
	_move_to_arena_entry()
	player.restore()

func _end_round(result: Round) -> void:
	round_state = result
	opponent.cancel_action()
	_show_zone()
	if result == Round.WON:
		_play_sound("Victory")
		hud.set_status("Соперник побеждён  ·  R — повторить бой", GREEN, 4)
	else:
		hud.set_status("Корпус восстановлен у входа  ·  R — реванш", RED, 4)


func _hit_effect(point: Vector3, color: Color, value: String) -> void:
	var fx := Node3D.new()
	add_child(fx)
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
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 0.86, 0.57).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	tween.finished.connect(fx.queue_free)

func _sound_at(cue: String, at: Vector3, level_db := 0.0) -> void:
	if steel_audio:
		steel_audio.play_at(cue, at, level_db)

func _play_sound(which: String) -> void:
	var s := audio.get_node_or_null(which) as AudioStreamPlayer
	if s: s.play()
