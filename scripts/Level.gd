extends Node3D

const REWARD := 100
const GREEN := Color(0.35, 0.92, 0.59)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.37, 0.30)
const CYAN := Color(0.25, 0.85, 1.0)

@onready var player = $Player
@onready var hud = $UI
@onready var training_gate: AnimatableBody3D = $Blockout/TrainingZone/TrainingGate
@onready var final_gate: AnimatableBody3D = $Blockout/ArenaZone/FinalGate
@onready var enemy: StaticBody3D = $Blockout/ArenaZone/EnemyRobot
@onready var enemy_torso: MeshInstance3D = $Blockout/ArenaZone/EnemyRobot/Torso
@onready var enemy_left_arm: MeshInstance3D = $Blockout/ArenaZone/EnemyRobot/LeftArm
@onready var enemy_right_arm: MeshInstance3D = $Blockout/ArenaZone/EnemyRobot/RightArm
@onready var enemy_label: Label3D = $Blockout/ArenaZone/EnemyRobot/EnemyLabel
@onready var reward_pad: CSGBox3D = $Blockout/FinalZone/RewardPad
@onready var reward_coin: Node3D = $Blockout/FinalZone/RewardCoin
@onready var final_trigger: Area3D = $Blockout/FinalZone/FinalTrigger
@onready var training_sign: Label3D = $Blockout/TrainingZone/GateSign
@onready var final_sign: Label3D = $Blockout/ArenaZone/GateSign
@onready var scoreboard: Label3D = $Blockout/ArenaZone/Scoreboard/ScoreboardLabel
@onready var scoreboard_back: Label3D = $Blockout/ArenaZone/Scoreboard/ScoreboardBack
@onready var audio: Node = $Audio
@onready var threat_zone: MeshInstance3D = $Blockout/ArenaZone/ThreatZone

var targets: Dictionary = {}
var training_open := false
var final_open := false
var enemy_hp: int = 100
var enemy_defeated := false
var reward_claimed := false
var coins: int = 0
var state: String = "menu"
var sparring := false
var elapsed: float = 0.0
var attempts: int = 0
var hits: int = 0
var enemy_cd: float = 1.6
var enemy_windup: float = -1.0
var enemy_rest_material: Material
var enemy_warning_material: StandardMaterial3D
var enemy_hit_material: StandardMaterial3D
var enemy_flash_left: float = 0.0

func _ready() -> void:
	player.attack_hit.connect(_on_attack_hit)
	player.attack_missed.connect(_on_attack_missed)
	player.attack_started.connect(_on_attack_started)
	player.action_denied.connect(_on_denied)
	player.vitals_changed.connect(hud.set_vitals)
	player.camera_changed.connect(hud.set_camera)
	player.player_defeated.connect(_on_player_defeated)
	hud.start_requested.connect(_start)
	hud.pause_requested.connect(_pause)
	hud.resume_requested.connect(_resume)
	hud.restart_requested.connect(_restart)
	final_trigger.body_entered.connect(_on_final_entered)
	reward_pad.hide()
	reward_coin.hide()
	enemy_rest_material = enemy_torso.material_override
	enemy_warning_material = _material(RED, 0.85)
	enemy_hit_material = _material(Color.WHITE, 0.7)
	_update_stage()
	if get_tree().has_meta("steel_retry_mode"):
		var retry: bool = get_tree().get_meta("steel_retry_mode")
		get_tree().remove_meta("steel_retry_mode")
		_start.call_deferred(retry)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _start(use_sparring: bool) -> void:
	if state != "menu": return
	sparring = use_sparring
	state = "play"
	player.set_active(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.show_play(sparring)
	hud.set_status("Начните тренировку: поразите обе синие груши", CYAN, 4.0)
	_update_stage()

func _pause() -> void:
	if state != "play": return
	state = "pause"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_pause()
	get_tree().paused = true

func _resume() -> void:
	if state != "pause": return
	get_tree().paused = false
	state = "play"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.show_play(sparring)

func _restart(to_menu: bool) -> void:
	if state == "reloading": return
	state = "reloading"
	if not to_menu: get_tree().set_meta("steel_retry_mode", sparring)
	get_tree().paused = false
	get_tree().call_deferred("reload_current_scene")

func _physics_process(delta: float) -> void:
	if state != "play": return
	elapsed += delta
	hud.tick(elapsed, hits, player.cooldown, player.block_held)
	var aim: Dictionary = player.get_aim_data()
	hud.set_aim(aim["position"], aim["ready"])
	_update_hint()
	if enemy_flash_left > 0.0:
		enemy_flash_left -= delta
		if enemy_flash_left <= 0.0:
			enemy_torso.material_override = enemy_warning_material if enemy_windup >= 0.0 else enemy_rest_material
	if reward_coin.visible:
		reward_coin.rotate_y(delta * 1.5)
		reward_coin.position.y = 1.2 + sin(elapsed * 2.8) * 0.12
	if sparring and training_open and not enemy_defeated and player.global_position.x > -7.7:
		_update_enemy(delta)

func _update_stage() -> void:
	var count := targets.size()
	training_sign.text = "АРЕНА\n%s" % ("ПРОХОД ОТКРЫТ" if training_open else "ГРУШИ  %d / 2" % count)
	training_sign.modulate = GREEN if training_open else GOLD
	final_sign.text = "ФИНАЛ\n%s" % ("ПРОХОД ОТКРЫТ" if final_open else "HP СОПЕРНИКА  %d" % enemy_hp)
	final_sign.modulate = GREEN if final_open else GOLD
	if not training_open:
		hud.set_objective("01  /  ТРЕНИРОВКА", "Поразите обе груши", count)
		_set_score("STEEL CLASH\nТРЕНИРОВКА  %d / 2" % count)
	elif not enemy_defeated:
		hud.set_objective("02  /  АРЕНА", "Победите противника", count)
		_set_score("STEEL CLASH\nБОЙ  •  HP %d" % enemy_hp)
	else:
		hud.set_objective("03  /  НАГРАДА", "Заберите награду", count)
		_set_score("STEEL CLASH\nПОБЕДА")
	hud.set_enemy(enemy_hp, training_open)
	hud.set_coins(coins)

func _set_score(value: String) -> void:
	scoreboard.text = value
	scoreboard_back.text = value

func _near_gate(gate: AnimatableBody3D) -> bool:
	var d: Vector3 = player.global_position - gate.global_position
	return Vector2(d.x, maxf(0.0, absf(d.z) - 2.0)).length() <= 3.0

func _update_hint() -> void:
	if not training_open and _near_gate(training_gate):
		hud.set_hint("Заперто: поразите обе груши (%d / 2)" % targets.size())
	elif not final_open and _near_gate(final_gate):
		hud.set_hint("Заперто: победите противника (%d HP)" % enemy_hp)
	elif final_open and player.global_position.x > 10.1:
		hud.set_hint("Зайдите на золотую площадку, чтобы получить +100 монет")
	else:
		hud.set_hint("")

func _on_attack_started(_kind: String) -> void:
	if state != "play": return
	attempts += 1
	_play_sound("Swing")

func _on_denied(message: String) -> void:
	if state == "play": hud.set_status(message, GOLD)

func _on_attack_missed(_kind: String) -> void:
	if state != "play": return
	hud.show_hit("ПРОМАХ", Color(0.7, 0.78, 0.82))
	hud.set_status("Подойдите ближе и направьте корпус на цель", GOLD)

func _on_attack_hit(collider: Object, point: Vector3, kind: String, damage: int) -> void:
	if state != "play" or not is_instance_valid(collider): return
	if collider is Node and collider.is_in_group("training_target"):
		_register_target(collider as Node3D, point)
	elif collider is Node and collider.is_in_group("enemy"):
		if not training_open:
			hud.set_status("Сначала завершите тренировку", GOLD)
		elif not enemy_defeated:
			_damage_enemy(damage, point, kind)
		else:
			hud.set_status("Противник уже побеждён — пройдите в финал", GREEN)
	elif collider == training_gate and not training_open:
		hud.set_status("Дверь заперта: требуется две груши", GOLD)
	elif collider == final_gate and not final_open:
		hud.set_status("Дверь заперта: требуется победа", GOLD)
	else:
		_on_attack_missed(kind)

func _register_target(target: Node3D, point: Vector3) -> void:
	var key := target.get_instance_id()
	hits += 1
	if targets.has(key):
		hud.set_status("Эта груша уже засчитана", GOLD)
		hud.show_hit("УЖЕ ЗАСЧИТАНО", GOLD)
		_play_sound("Hit")
		return
	targets[key] = true
	var mesh := target.get_node("Mesh") as MeshInstance3D
	var label := target.get_node("TargetLabel") as Label3D
	mesh.material_override = preload("res://scenes/target_hit_material.tres")
	label.text = "ЗАСЧИТАНО"
	label.modulate = GREEN
	var t := create_tween()
	t.tween_property(mesh, "scale", Vector3(0.84, 1.06, 0.84), 0.08)
	t.tween_property(mesh, "scale", Vector3.ONE, 0.23).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hit_effect(point, CYAN, "+1 ЦЕЛЬ")
	_play_sound("Hit")
	hud.show_hit("ГРУША %d / 2" % targets.size(), GREEN)
	if targets.size() == 2:
		training_open = true
		_raise_gate(training_gate)
		hud.set_status("Тренировка завершена. Ворота на арену открыты", GREEN, 4.0)
	else:
		hud.set_status("Первая груша засчитана. Найдите вторую", GREEN)
	_update_stage()

func _damage_enemy(amount: int, point: Vector3, kind: String) -> void:
	if enemy_defeated or not training_open: return
	var actual := mini(enemy_hp, amount)
	enemy_hp -= actual
	hits += 1
	enemy_label.text = "СОПЕРНИК\n%d HP" % enemy_hp
	enemy_torso.material_override = enemy_hit_material
	enemy_flash_left = 0.13
	_hit_effect(point, GOLD if kind == "heavy" else RED, "-%d" % actual)
	_play_sound("Heavy" if kind == "heavy" else "Hit")
	hud.show_hit("-%d HP" % actual, GOLD if kind == "heavy" else RED)
	var attack_name := "Тяжёлый удар" if kind == "heavy" else ("Удар ногой" if kind == "kick" else "Удар рукой")
	var broken := false
	# Порог гарантирует повреждение, дополнительный шанс делает его вариативным.
	if enemy_left_arm.visible and (enemy_hp <= 60 or (enemy_hp <= 80 and randf() < 0.30)):
		_detach(enemy_left_arm, -1.0)
		broken = true
	if enemy_right_arm.visible and (enemy_hp <= 20 or (enemy_hp <= 40 and randf() < 0.30)):
		_detach(enemy_right_arm, 1.0)
		broken = true
	hud.set_status("%s: -%d HP%s" % [attack_name, actual, "  •  Деталь оторвана!" if broken else ""], GOLD if broken else CYAN)
	if enemy_hp == 0: _win_enemy()
	_update_stage()

func _win_enemy() -> void:
	enemy_defeated = true
	final_open = true
	enemy_windup = -1.0
	threat_zone.hide()
	enemy_label.text = "ПОБЕЖДЁН"
	enemy_label.modulate = GREEN
	# Коллизия остаётся только у пола и стен, а не у выключенного робота.
	enemy.get_node("CollisionShape3D").set_deferred("disabled", true)
	reward_pad.show()
	reward_coin.show()
	_raise_gate(final_gate)
	_play_sound("Victory")
	hud.set_status("Победа! Пройдите в финальную зону за наградой", GREEN, 5.0)

func _raise_gate(gate: AnimatableBody3D) -> void:
	_play_sound("Gate")
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(gate, "position:y", 6.4, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	gate.collision_layer = 0
	gate.collision_mask = 0

func _update_enemy(delta: float) -> void:
	var offset: Vector3 = player.global_position - enemy.global_position
	var distance := Vector2(offset.x, offset.z).length()
	if enemy_windup >= 0.0:
		enemy_windup -= delta
		if enemy_windup <= 0.0:
			enemy_windup = -1.0
			threat_zone.hide()
			_enemy_swing()
			enemy_cd = 1.45
			enemy_torso.material_override = enemy_rest_material
			enemy_label.text = "СОПЕРНИК\n%d HP" % enemy_hp
			if distance <= 3.2:
				var taken: int = player.receive_damage(18)
				_play_sound("Heavy")
				hud.flash_damage()
				if state == "play": hud.set_status("Блок: -%d HP" % taken if taken < 18 else "Получен удар: -%d HP" % taken, GOLD if taken < 18 else RED)
			else:
				hud.set_status("Атака противника не достигла цели", GREEN)
		return
	enemy_cd = maxf(0.0, enemy_cd - delta)
	if distance <= 3.2 and enemy_cd <= 0.0:
		enemy_windup = 0.85
		threat_zone.show()
		if distance > 0.05:
			enemy.look_at(Vector3(player.global_position.x, enemy.global_position.y, player.global_position.z), Vector3.UP)
		enemy_torso.material_override = enemy_warning_material
		enemy_label.text = "АТАКА!\nQ — БЛОК"
		_play_sound("Warning")
		hud.set_status("Противник готовит удар! Q — блок или отойдите", RED, 1.1)

func _enemy_swing() -> void:
	# Visible counterstrike, even if both arms are already damaged.
	var limb: MeshInstance3D = enemy_left_arm if enemy_left_arm.visible else (enemy_right_arm if enemy_right_arm.visible else enemy_torso)
	var rest := limb.position
	var t := create_tween()
	t.tween_property(limb, "position", rest + Vector3(0, 0.05, -0.55), 0.10)
	t.tween_property(limb, "position", rest, 0.22)

func _on_player_defeated() -> void:
	if state == "play": _finish(false)

func _on_final_entered(body: Node3D) -> void:
	if state != "play" or body != player or not enemy_defeated or not final_open or reward_claimed: return
	reward_claimed = true
	coins += REWARD
	reward_coin.hide()
	hud.set_coins(coins)
	_play_sound("Coin")
	_finish(true)

func _finish(won: bool) -> void:
	state = "result"
	threat_zone.hide()
	player.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_hint("")
	hud.show_result(won, REWARD if won else 0, elapsed, hits, attempts, player.hp)

func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = glow > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = glow
	return mat

func _detach(mesh: MeshInstance3D, side: float) -> void:
	if not mesh.visible: return
	var part := RigidBody3D.new()
	part.collision_layer = 4
	part.collision_mask = 1
	part.mass = 1.5
	add_child(part)
	part.global_transform = mesh.global_transform
	var model := MeshInstance3D.new()
	model.mesh = mesh.mesh
	model.material_override = mesh.material_override
	part.add_child(model)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.mesh.get_aabb().size
	collider.shape = shape
	part.add_child(collider)
	mesh.hide()
	part.apply_central_impulse(Vector3(side * 3.8, 3.4, 1.0))
	part.apply_torque_impulse(Vector3(1.3, side * 2.1, 0.7))
	get_tree().create_timer(12.0, false).timeout.connect(func():
		if is_instance_valid(part):
			part.queue_free()
	)

func _hit_effect(point: Vector3, color: Color, value: String) -> void:
	var fx := Node3D.new()
	add_child(fx)
	fx.global_position = point
	var label := Label3D.new()
	label.text = value
	label.font_size = 60
	label.outline_size = 8
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.position = Vector3(0,0.2,0)
	fx.add_child(label)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 1.25, 0.65)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.06,0.06,0.20)
	var spark_mat := _material(color, 1.3)
	for i in range(8):
		var spark := MeshInstance3D.new()
		spark.mesh = spark_mesh
		spark.material_override = spark_mat
		fx.add_child(spark)
		var a := TAU * float(i) / 8.0
		var endpoint := Vector3(cos(a), 0.4 + randf() * 0.6, sin(a)) * 0.85
		spark.rotation = Vector3(randf(), a, randf())
		tween.tween_property(spark, "position", endpoint, 0.27)
		tween.tween_property(spark, "scale", Vector3.ZERO, 0.32)
	tween.finished.connect(fx.queue_free)

func _play_sound(which: String) -> void:
	var s := audio.get_node_or_null(which) as AudioStreamPlayer
	if s: s.play()
