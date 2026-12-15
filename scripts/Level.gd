extends Node3D

const GREEN := Color(0.35, 0.92, 0.59)
const GOLD := Color(1.0, 0.76, 0.29)
const RED := Color(1.0, 0.37, 0.30)
const CYAN := Color(0.25, 0.85, 1.0)
const RING := Rect2(-4, 2.5, 19, 9)
const ATTACK_RADIUS := 3.2
const PARRY_STUN := 1.05
const Player = preload("res://scripts/Player.gd")
const Robot = preload("res://scripts/CombatRobot.gd")
const Bag = preload("res://scripts/TrainingBag.gd")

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

var zone := Zone.START
var round_state := Round.READY
var in_ring := false
var enemy_cd := 0.65
var enemy_windup := -1.0

func _ready() -> void:
	process_physics_priority = 1
	player.attack_started.connect(func(_kind: String): _play_sound("Swing"))
	player.attack_hit.connect(_on_attack_hit)
	player.attack_missed.connect(_on_attack_missed)
	player.action_denied.connect(func(message: String): hud.set_status(message, GOLD))
	player.vitals_changed.connect(hud.set_vitals)
	player.camera_changed.connect(hud.set_camera)
	player.player_defeated.connect(_on_player_defeated)
	hud.pause_requested.connect(_pause)
	hud.resume_requested.connect(_resume)
	hud.reset_requested.connect(_reset_zone)
	hud.set_camera(player.first_person)
	_show_zone()
	_resume()

func _pause() -> void:
	player.set_active(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_pause()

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
	var target: Node3D = player.get_aim_target()
	hud.set_aim(is_instance_valid(target) and (target != enemy or (inside and round_state == Round.READY)))
	hud.tick(player.cooldown, player.block_held, player.parry_left > 0.0,
		player.dodge_left > 0.0, player.counter_left > 0.0, player.combo_step)
	if round_state == Round.READY:
		_update_enemy(delta)
	hud.set_enemy(enemy.hp, zone == Zone.ARENA and round_state != Round.LOST)

func _show_zone() -> void:
	match zone:
		Zone.START:
			hud.set_zone("СТАРТОВАЯ ЗОНА", "Север → груши   ·   Восток → арена", CYAN)
		Zone.TRAINING:
			hud.set_zone("ТРЕНИРОВКА", "Три груши с разной отдачей", CYAN)
		Zone.LAB:
			hud.set_zone("ИСПЫТАНИЕ РАЗРУШЕНИЙ", "Три корпуса с разным запасом HP", GOLD)
		Zone.ARENA:
			match round_state:
				Round.READY:
					var prompt := "Q — защита  ·  Alt — уклонение" if _inside_ring() else "Войдите в ринг для спарринга"
					hud.set_zone("БОЕВАЯ АРЕНА", prompt, RED)
				Round.WON: hud.set_zone("БОЕВАЯ АРЕНА", "Победа  ·  R — новый бой", GREEN)
				Round.LOST: hud.set_zone("БОЕВАЯ АРЕНА", "Поражение  ·  R — реванш", RED)

func _reset_zone() -> void:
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
			if player.global_position.distance_to(enemy.home.origin) < 2.0:
				_move_to_arena_entry()
			enemy.reset()
			round_state = Round.READY
			enemy_cd = 0.65
			_cancel_enemy_attack()
			hud.set_status("Новый бой готов", GREEN)
		_:
			hud.set_status("Корпус и энергия восстановлены", GREEN)
	player.restore()
	_show_zone()
	if get_tree().paused:
		_resume()

func _on_attack_hit(collider: Node3D, point: Vector3, kind: String, damage: int,
		critical: bool, finisher: String) -> void:
	var amount: int
	var color := GOLD if critical or kind == "heavy" else CYAN
	if collider is Bag:
		var direction: Vector3 = -player.global_basis.z
		amount = collider.strike(damage, direction)
	elif collider is Robot and collider.hp > 0:
		if collider == enemy and (round_state != Round.READY or not _inside_ring()):
			player.clear_combo()
			hud.set_status("Войдите в ринг для боя" if round_state == Round.READY else "R — начать новый бой", GOLD)
			return
		amount = collider.strike(damage)
		if collider == enemy:
			if enemy.hp == 0:
				_end_round(Round.WON)
			elif critical or kind != "jab":
				_stagger_enemy(kind, critical)
			elif enemy_windup >= 0.0:
				enemy.telegraph(true)
	else:
		_on_attack_missed(kind)
		return
	_hit_effect(point, color, "−%d" % amount)
	hud.show_hit("%s  ·  КРИТ  −%d" % [finisher, amount] if critical else "−%d" % amount, color)
	_play_sound("Heavy" if critical or kind == "heavy" else "Hit")

func _stagger_enemy(kind: String, critical: bool) -> void:
	var stun := 0.34 if kind == "heavy" else 0.24
	var force := 4.2 if kind == "kick" else (3.4 if kind == "heavy" else 2.4)
	if critical:
		stun = 0.62
		force += 1.0
	var away: Vector3 = enemy.global_position - player.global_position
	away.y = 0.0
	_cancel_enemy_attack()
	enemy.stagger(stun, away.normalized() * force)
	enemy_cd = 0.35

func _on_attack_missed(_kind: String) -> void:
	hud.show_hit("ПРОМАХ", Color(0.7, 0.78, 0.82), false)

func _inside_ring() -> bool:
	var at: Vector3 = player.global_position
	return RING.has_point(Vector2(at.x, at.z))

func _cancel_enemy_attack() -> void:
	enemy_windup = -1.0
	threat_zone.hide()
	enemy.stop_walk()
	enemy.telegraph(false)

func _update_enemy(delta: float) -> void:
	if enemy.stun_left > 0.0:
		enemy.recover(delta, RING.grow(-0.75))
		return
	if not _inside_ring():
		if enemy_windup >= 0.0:
			enemy_cd = 0.65
			_cancel_enemy_attack()
		elif enemy.velocity != Vector3.ZERO:
			enemy.stop_walk()
		return
	var offset: Vector3 = player.global_position - enemy.global_position
	offset.y = 0.0
	var distance := offset.length()
	if enemy_windup >= 0.0:
		enemy_windup -= delta
		if enemy_windup <= 0.0:
			_cancel_enemy_attack()
			enemy_cd = 1.30
			enemy.attack()
			if distance <= ATTACK_RADIUS:
				_resolve_enemy_attack()
			else:
				hud.set_status("Вы вышли из радиуса удара", GREEN)
		return
	enemy_cd = maxf(0.0, enemy_cd - delta)
	if distance > 2.55:
		var chase_area := RING.grow(-0.75)
		var target := Vector3(clampf(player.global_position.x, chase_area.position.x, chase_area.end.x),
			enemy.global_position.y, clampf(player.global_position.z, chase_area.position.y, chase_area.end.y))
		var direction := target - enemy.global_position
		if direction.length_squared() > 0.02:
			enemy.step(direction.normalized(), 2.75, delta)
		return
	enemy.stop_walk()
	if enemy_cd <= 0.0 and distance > 0.05:
		enemy.look_at(enemy.global_position + offset, Vector3.UP)
		enemy_windup = 0.85
		threat_zone.global_position = enemy.global_position + Vector3.UP * 0.045
		threat_zone.show()
		enemy.telegraph(true)
		_play_sound("Warning")
		hud.set_status("Замах  ·  Q перед ударом или Alt", RED, 1.1)

func _resolve_enemy_attack() -> void:
	var taken: int = player.receive_damage(18)
	if taken > 0:
		_play_sound("Heavy")
		hud.flash_damage()
	if round_state != Round.READY:
		return
	match player.last_defense:
		Player.Defense.PARRY:
			enemy.stagger(PARRY_STUN, Vector3.ZERO)
			enemy_cd = 0.35
			player.grant_counter(enemy, PARRY_STUN)
			_play_sound("Hit")
			hud.show_hit("ПАРИРОВАНИЕ", CYAN)
			hud.set_status("Парирование  ·  время для контрудара", CYAN, PARRY_STUN)
		Player.Defense.DODGE:
			hud.show_hit("УКЛОНЕНИЕ", CYAN, false)
			hud.set_status("Удар прошёл мимо", GREEN)
		Player.Defense.BLOCK:
			hud.set_status("Блок  ·  −%d HP" % taken, GOLD)
		_:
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
	_cancel_enemy_attack()
	_show_zone()
	if result == Round.WON:
		_play_sound("Victory")
		hud.set_status("Соперник побеждён  ·  R — повторить бой", GREEN, 4)
	else:
		hud.set_status("Корпус восстановлен у входа  ·  R — реванш", RED, 4)


func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = glow > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = glow
	return mat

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
