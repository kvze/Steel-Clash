extends CharacterBody3D

signal attack_hit(collider: Node3D, hit_position: Vector3, attack: String, damage: int,
	critical: bool, finisher: String, part: StringName)
signal attack_missed(attack: String)
signal attack_started(attack: String)
signal action_denied(message: String)
signal vitals_changed(hp: int, stamina: float)
signal player_defeated

const ATTACKS = {
	"jab": {"damage": 20, "cost": 12.0, "time": 0.36, "reach": 2.5, "windup": 0.10},
	"heavy": {"damage": 35, "cost": 25.0, "time": 0.82, "reach": 2.8, "windup": 0.26},
	"kick": {"damage": 25, "cost": 18.0, "time": 0.56, "reach": 3.2, "windup": 0.18}
}
const RobotVisual = preload("res://scripts/RobotVisual.gd")
const SkillEffects = preload("res://scripts/SkillEffects.gd")
const SKILLS = {
	"power_strike": {"key": "1", "name": "Таран", "color": Color(1.0, 0.59, 0.27),
		"cost": 28.0, "cooldown": 6.0, "time": 0.71, "windup": 0.29, "reach": 3.35,
		"power": 48, "step": 10, "effect": "%d урона и сильное отбрасывание"},
	"rapid_strikes": {"key": "2", "name": "Шквал", "color": Color(0.33, 0.86, 1.0),
		"cost": 22.0, "cooldown": 5.0, "time": 0.55, "windup": 0.10, "reach": 2.7,
		"power": 12, "step": 3, "effect": "Три удара по %d урона"},
	"spin_strike": {"key": "3", "name": "Разворот", "color": Color(0.82, 0.58, 1.0),
		"cost": 25.0, "cooldown": 7.0, "time": 0.67, "windup": 0.26, "reach": 3.05,
		"power": 31, "step": 7, "effect": "%d урона по целям вокруг"},
	"reinforce": {"key": "4", "name": "Броня", "color": Color(0.44, 0.77, 1.0),
		"cost": 15.0, "cooldown": 12.0, "time": 0.38, "duration": 5.0,
		"power": 60, "step": 10, "effect": "На %d%% меньше входящего урона в течение 5 с"},
	"recharge": {"key": "5", "name": "Подзарядка", "color": Color(0.40, 1.0, 0.63),
		"cost": 0.0, "cooldown": 12.0, "time": 0.42,
		"power": 55, "step": 15, "effect": "Восстанавливает до %d энергии"},
}
const MAX_SKILL_LEVEL := 3
const RAPID_STRIKE_COUNT := 3
const RAPID_STRIKE_INTERVAL := 0.13
const COMBO_WINDOW := 0.42
const CRITICAL_MULTIPLIER := 1.5
const PARRY_WINDOW := 0.20
const PARRY_RECOVERY := 0.45
const PARRY_COST := 4.0
const BLOCK_COST := 8.0
const DODGE_COST := 20.0
const DODGE_DURATION := 0.28
const DODGE_INVULNERABILITY := 0.20
const DODGE_SPEED := 10.5
const JUMP_SPEED := 4.6

enum Defense { NONE, BLOCK, PARRY, DODGE }

const THIRD_PERSON_AIM_POINT := Vector3(0.20, -0.46, -3.1)
const THIRD_PERSON_MIN_BODY_DISTANCE := 1.0
const COMBAT_RAY_MASK := 1 | 8
const THIRD_PERSON_AIM_OFFSETS := [
	Vector2.ZERO,
	Vector2(-0.10, 0), Vector2(0.10, 0),
	Vector2(0, -0.08), Vector2(0, 0.08),
	Vector2(-0.08, -0.06), Vector2(0.08, -0.06),
	Vector2(-0.08, 0.06), Vector2(0.08, 0.06),
]

@export var speed: float = 5.5
@export var mouse_sensitivity: float = 0.0025
@onready var avatar: Node3D = $Avatar
@onready var camera_rig: Node3D = $CameraRig
@onready var first_person_camera: Camera3D = $CameraRig/FirstPersonCamera
@onready var third_person_camera: Camera3D = $CameraRig/SpringArm3D/ThirdPersonCamera
@onready var first_arms: Node3D = $CameraRig/FirstArms
@onready var spring_arm: SpringArm3D = $CameraRig/SpringArm3D
@onready var left_arm: Node3D = $Avatar/LeftArm
@onready var right_arm: Node3D = $Avatar/RightArm
@onready var left_leg: Node3D = $Avatar/LeftLeg
@onready var kick_leg: Node3D = $Avatar/KickLeg
@onready var fp_left: Node3D = $CameraRig/FirstArms/Left
@onready var fp_right: Node3D = $CameraRig/FirstArms/Right
@onready var fp_foot: Node3D = $CameraRig/FirstArms/KickFoot

var hp: int = 100
var stamina: float = 100.0
var enabled: bool = false
var first_person: bool = false
var pitch: float = -0.16
var cooldown: float = 0.0
var regen_delay: float = 0.0
var windup: float = 0.0
var pending_attack: String = ""
var buffered_attack := ""
var combo_target: Node3D
var combo_step := 0
var combo_left := 0.0
var counter_target: Node3D
var counter_left := 0.0
var block_held: bool = false
var parry_left := 0.0
var parry_recovery := 0.0
var dodge_left := 0.0
var dodge_direction := Vector3.ZERO
var jump_buffer := 0.0
var last_defense := Defense.NONE
var animation: Tween
var rests: Dictionary = {}
var skill_effects := SkillEffects.new()
var skill_cooldowns: Dictionary = {}
var skill_levels: Dictionary[String, int] = {}
var armor_left := 0.0
var rapid_strike_index := 0
var rapid_connected := false
var joints: Dictionary[Node3D, Array] = {}
var upper_body: Node3D
var stride := 0.0
var gait_weight := 0.0
var shake := 0.0
var camera_shake_enabled := true
var shake_clock := 0.0
var previous_step := 0
var was_grounded := false
var steel_audio: Node
var active_skills: Array[String] = []
var component_damage_enabled := false
var chest_condition := 100
var drive_condition := 100
var chest_material: ShaderMaterial
var drive_material: ShaderMaterial

func _ready() -> void:
	add_child(skill_effects)
	spring_arm.add_excluded_object(get_rid())
	_build_avatar()
	steel_audio = get_node_or_null("/root/SteelAudio")
	for limb in [left_arm, right_arm, kick_leg, fp_left, fp_right, fp_foot]:
		rests[limb] = limb.position
	camera_rig.rotation.x = pitch
	_set_camera_mode(false)

func _build_avatar() -> void:
	var visual := RobotVisual.new(Color("#79e7ff"))
	var paint := RobotVisual.armor(Color("#287aab"))
	var helmet := RobotVisual.armor(Color("#798e9a"))
	upper_body = Node3D.new()
	avatar.add_child(upper_body)
	upper_body.position.y = 1.24
	visual.torso(upper_body, paint, true)
	var head := Node3D.new()
	upper_body.add_child(head)
	head.position = Vector3(0, 0.76, 0)
	visual.head(head, helmet, 1).scale *= 0.82
	var plate := Node3D.new()
	upper_body.add_child(plate)
	plate.position = Vector3(0, 0.10, -0.29)
	chest_material = RobotVisual.armor(Color("#287aab"))
	drive_material = RobotVisual.armor(Color("#287aab"))
	visual.chest(plate, chest_material).scale *= 0.83
	for arm in [left_arm, right_arm]:
		var arm_model := visual.arm(arm, paint, signf(arm.position.x), 1, true)
		var shoulder := arm_model.get_node("Shoulder") as Node3D
		joints[arm] = [shoulder, shoulder.get_node("Elbow")]
	for leg in [left_leg, kick_leg]:
		var leg_model := visual.leg(leg, drive_material, signf(leg.position.x), 1, true)
		var hip := leg_model.get_node("Hip") as Node3D
		joints[leg] = [hip, hip.get_node("Knee")]
	visual.view_fist(fp_left, paint)
	visual.view_fist(fp_right, paint)
	visual.view_boot(fp_foot, paint)

func camera_impact(strength: float) -> void:
	if camera_shake_enabled:
		shake = maxf(shake, strength)

func set_camera_shake(value: bool) -> void:
	camera_shake_enabled = value
	if not value:
		shake = 0.0
		for camera in [first_person_camera, third_person_camera]:
			camera.h_offset = 0.0
			camera.v_offset = 0.0

func _process(delta: float) -> void:
	shake_clock += delta
	shake = move_toward(shake, 0.0, delta * 3.8)
	var displacement := shake * shake * 0.085
	for camera in [first_person_camera, third_person_camera]:
		camera.h_offset = sin(shake_clock * 77.0) * displacement
		camera.v_offset = cos(shake_clock * 93.0) * displacement * 0.64

func _animate_gait(delta: float) -> void:
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor()
	var weight := clampf(planar_speed / speed, 0.0, 1.0) if grounded and dodge_left <= 0.0 else 0.0
	gait_weight = lerpf(gait_weight, weight, 1.0 - exp(-14.0 * delta))
	stride += delta * (4.0 + planar_speed * 1.6)
	var step_index := floori(stride / PI)
	if steel_audio and grounded:
		if not was_grounded:
			steel_audio.play_at("land", global_position, -3.0)
		elif gait_weight > 0.21 and step_index != previous_step:
			steel_audio.play_at("step", global_position, -3.0)
	previous_step = step_index
	was_grounded = grounded
	var posing := animation and animation.is_running()
	if posing and not block_held:
		return
	upper_body.position.y = 1.24 + (0.022 - 0.040 * absf(cos(stride))) * gait_weight
	for index in range(2):
		var phase := stride + index * PI
		var leg: Array = joints[left_leg if index == 0 else kick_leg]
		leg[0].rotation.x = sin(phase) * 0.52 * gait_weight
		leg[1].rotation.x = -maxf(0.0, sin(phase - 0.72)) * 0.67 * gait_weight
		if not block_held:
			var arm: Array = joints[left_arm if index == 0 else right_arm]
			arm[0].rotation.x = 0.16 - sin(phase) * 0.28 * gait_weight
			arm[1].rotation.x = 0.27 + cos(phase) * 0.09 * gait_weight
	if not block_held:
		first_arms.position = Vector3(cos(stride) * 0.019, sin(stride * 2.0) * 0.014, 0) * gait_weight

func set_active(value: bool) -> void:
	enabled = value

func restore() -> void:
	velocity = Vector3.ZERO
	hp = 100
	stamina = 100.0
	block_held = false
	parry_left = 0.0
	parry_recovery = 0.0
	dodge_left = 0.0
	dodge_direction = Vector3.ZERO
	jump_buffer = 0.0
	last_defense = Defense.NONE
	pending_attack = ""
	buffered_attack = ""
	clear_combo()
	counter_target = null
	counter_left = 0.0
	windup = 0.0
	cooldown = 0.0
	regen_delay = 0.0
	skill_cooldowns.clear()
	armor_left = 0.0
	rapid_strike_index = 0
	rapid_connected = false
	skill_effects.clear()
	shake = 0.0
	gait_weight = 0.0
	chest_condition = 100
	drive_condition = 100
	_update_component_wear()
	_reset_pose()
	vitals_changed.emit(hp, stamina)

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	cooldown = maxf(0.0, cooldown - delta)
	armor_left = maxf(0.0, armor_left - delta)
	for kind in skill_cooldowns:
		skill_cooldowns[kind] = maxf(0.0, float(skill_cooldowns[kind]) - delta)
	regen_delay = maxf(0.0, regen_delay - delta)
	parry_left = maxf(0.0, parry_left - delta)
	parry_recovery = maxf(0.0, parry_recovery - delta)
	combo_left = maxf(0.0, combo_left - delta)
	counter_left = maxf(0.0, counter_left - delta)
	if combo_left == 0.0:
		clear_combo()
	if counter_left == 0.0:
		counter_target = null
	_update_guard()
	if regen_delay <= 0.0 and not block_held and stamina < 100.0:
		stamina = minf(100.0, stamina + 24.0 * delta)
		vitals_changed.emit(hp, stamina)
	_move_player(delta)
	_animate_gait(delta)
	if not first_person:
		_align_third_person_camera()
	if not pending_attack.is_empty():
		windup -= delta
		if windup <= 0.0:
			var attack := pending_attack
			pending_attack = ""
			if SKILLS.has(attack):
				_resolve_skill_strike(attack)
			else:
				_resolve_attack(attack)
	if cooldown <= 0.0 and not buffered_attack.is_empty():
		var attack := buffered_attack
		buffered_attack = ""
		request_attack(attack)

func _movement_direction() -> Vector3:
	var axes := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return global_basis * Vector3(axes.x, 0.0, axes.y)

func _move_player(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
		if jump_buffer > 0.0 and dodge_left <= 0.0:
			velocity.y = JUMP_SPEED
			jump_buffer = 0.0
	else:
		velocity.y -= 9.8 * delta
	jump_buffer = maxf(0.0, jump_buffer - delta)
	var move_speed := speed * (0.50 if block_held else (0.65 if not pending_attack.is_empty() else 1.0))
	move_speed *= lerpf(0.65, 1.0, drive_condition / 100.0)
	var movement := _movement_direction() * move_speed
	if dodge_left > 0.0:
		movement = dodge_direction * DODGE_SPEED
		dodge_left = maxf(0.0, dodge_left - delta)
	velocity.x = movement.x
	velocity.z = movement.z
	move_and_slide()

func _update_guard() -> void:
	var guarding := (Input.is_action_pressed("guard") or parry_left > 0.0) and _can_guard()
	if guarding == block_held:
		return
	block_held = guarding
	_reset_pose()
	if block_held:
		buffered_attack = ""
		clear_combo()
		_animate_guard()

func _can_guard() -> bool:
	return pending_attack.is_empty() and dodge_left <= 0.0 and cooldown <= 0.10

func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.screen_relative.x * mouse_sensitivity)
		pitch = clampf(pitch - event.screen_relative.y * mouse_sensitivity, deg_to_rad(-65), deg_to_rad(55))
		camera_rig.rotation.x = pitch
	elif event.is_action_pressed("light_attack"):
		request_attack("jab")
	elif event.is_action_pressed("heavy_attack"):
		request_attack("heavy")
	elif event.is_action_pressed("kick"):
		request_attack("kick")
	elif event.is_action_pressed("guard"):
		if _can_guard() and stamina >= PARRY_COST and parry_recovery <= 0.0:
			parry_left = PARRY_WINDOW
			parry_recovery = PARRY_RECOVERY
	elif event.is_action_pressed("dodge"):
		_request_dodge()
	elif event.is_action_pressed("jump"):
		jump_buffer = 0.12
	elif event.is_action_pressed("change_camera"):
		toggle_camera()
	elif event is InputEventKey and event.pressed and not event.echo:
		for kind: String in SKILLS:
			if event.is_action_pressed(kind):
				request_skill(kind)
				break

func toggle_camera() -> void:
	_set_camera_mode(not first_person)

func _set_camera_mode(value: bool) -> void:
	first_person = value
	if first_person:
		first_person_camera.make_current()
		avatar.hide()
	else:
		_align_third_person_camera()
		third_person_camera.make_current()
	first_arms.visible = first_person

func _align_third_person_camera() -> void:
	# Keep the view converged at melee distance as the spring arm retracts.
	third_person_camera.look_at(camera_rig.to_global(THIRD_PERSON_AIM_POINT))
	# Only hide the body when the camera has retracted into the space it occupies.
	avatar.visible = spring_arm.get_hit_length() >= THIRD_PERSON_MIN_BODY_DISTANCE

func request_attack(kind: String) -> void:
	if not enabled or not ATTACKS.has(kind):
		return
	if Input.is_action_pressed("guard"):
		action_denied.emit("Отпустите Q, чтобы атаковать")
		return
	if cooldown > 0.0 or not pending_attack.is_empty():
		if buffered_attack.is_empty():
			buffered_attack = kind
		return
	var data: Dictionary = ATTACKS[kind]
	var cost: float = data["cost"]
	if stamina < cost:
		action_denied.emit("Недостаточно энергии — дождитесь восстановления")
		return
	var follow_up := _continues_combo(kind)
	if not follow_up:
		clear_combo()
	block_held = false
	parry_left = 0.0
	cooldown = float(data["time"]) * (0.85 if follow_up else 1.0)
	windup = float(data["windup"]) * (0.80 if follow_up else 1.0)
	if follow_up:
		combo_left = maxf(combo_left, windup + 0.05)
	pending_attack = kind
	_spend_energy(cost, 0.55)
	attack_started.emit(kind)
	_animate_attack(kind, windup)

func skill_level(kind: String) -> int:
	return skill_levels.get(kind, 1) if active_skills.is_empty() else 1

func change_skill_level(kind: String, delta: int) -> void:
	if SKILLS.has(kind):
		skill_levels[kind] = clampi(skill_level(kind) + delta, 1, MAX_SKILL_LEVEL)

func skill_power(kind: String) -> int:
	var data: Dictionary = SKILLS[kind]
	return data["power"] + (skill_level(kind) - 1) * data["step"]

func request_skill(kind: String) -> void:
	if not enabled or not SKILLS.has(kind):
		return
	if not active_skills.is_empty() and kind not in active_skills:
		action_denied.emit("Навык не выбран на терминале")
		return
	var data: Dictionary = SKILLS[kind]
	var remaining: float = skill_cooldowns.get(kind, 0.0)
	if remaining > 0.0:
		action_denied.emit("%s  ·  ещё %.1f с" % [data["name"], remaining])
		return
	if Input.is_action_pressed("guard"):
		action_denied.emit("Отпустите Q, чтобы применить навык")
		return
	if cooldown > 0.0 or not pending_attack.is_empty():
		action_denied.emit("Дождитесь окончания приёма")
		return
	var cost: float = data["cost"]
	if stamina < cost:
		action_denied.emit("Для навыка «%s» нужно %d энергии" % [data["name"], cost])
		return
	if kind == "recharge" and stamina >= 100.0:
		action_denied.emit("Энергия уже полная")
		return
	clear_combo()
	buffered_attack = ""
	block_held = false
	parry_left = 0.0
	skill_cooldowns[kind] = data["cooldown"]
	cooldown = data["time"]
	if cost > 0.0:
		_spend_energy(cost, 0.55)
	_animate_skill(kind)
	if data.has("reach"):
		pending_attack = kind
		windup = data["windup"]
		if kind == "rapid_strikes":
			rapid_strike_index = 0
			rapid_connected = false
		attack_started.emit(kind)
	elif kind == "reinforce":
		armor_left = data["duration"]
		skill_effects.reinforce(data["color"], armor_left)
	else:
		stamina = minf(100.0, stamina + skill_power(kind))
		vitals_changed.emit(hp, stamina)
		skill_effects.recharge(data["color"])

func _continues_combo(kind: String) -> bool:
	return is_instance_valid(combo_target) and combo_left > 0.0 and (
		(combo_step == 1 and (kind == "jab" or kind == "kick")) or
		(combo_step == 2 and (kind == "jab" or kind == "heavy")))

func clear_combo() -> void:
	combo_target = null
	combo_step = 0
	combo_left = 0.0

func _confirm_combo_hit(kind: String, target: Node3D) -> String:
	var finisher := ""
	if target == combo_target and _continues_combo(kind):
		if combo_step == 2:
			finisher = "Тройной удар" if kind == "jab" else "Тяжёлый финал"
		elif kind == "kick":
			finisher = "Удар с ноги"
		else:
			combo_step = 2
			combo_left = cooldown + COMBO_WINDOW
			return ""
	clear_combo()
	if finisher.is_empty() and kind == "jab":
		combo_target = target
		combo_step = 1
		combo_left = cooldown + COMBO_WINDOW
	return finisher

func grant_counter(target: Node3D, duration: float) -> void:
	counter_target = target
	counter_left = duration

func _resolve_attack(kind: String) -> void:
	var data: Dictionary = ATTACKS[kind]
	var hit := _scan_attack(float(data["reach"]))
	if not hit.is_empty():
		var target := hit["collider"] as Node3D
		var finisher := _confirm_combo_hit(kind, target)
		_emit_attack_hit(hit, kind, data["damage"], finisher)
	else:
		clear_combo()
		attack_missed.emit(kind)

func _emit_attack_hit(hit: Dictionary, kind: String, base_damage: int, finisher := "") -> void:
	var target := hit["collider"] as Node3D
	if target == counter_target and counter_left > 0.0:
		counter_target = null
		counter_left = 0.0
		if finisher.is_empty():
			finisher = "Контрудар"
	var critical := not finisher.is_empty()
	var damage := roundi(base_damage * (CRITICAL_MULTIPLIER if critical else 1.0))
	attack_hit.emit(target, hit["position"], kind, damage, critical, finisher, hit.get("part", &""))

func _resolve_skill_strike(kind: String) -> void:
	var data: Dictionary = SKILLS[kind]
	var reach: float = data["reach"]
	var damage := skill_power(kind)
	skill_effects.attack(kind, data["color"], rapid_strike_index, reach)
	if kind == "spin_strike":
		var hits := _scan_spin(reach)
		for hit in hits:
			_emit_attack_hit(hit, kind, damage)
		if hits.is_empty():
			attack_missed.emit(kind)
		return
	var hit := _scan_attack(reach)
	if not hit.is_empty():
		_emit_attack_hit(hit, kind, damage)
	if kind != "rapid_strikes":
		if hit.is_empty():
			attack_missed.emit(kind)
		return
	rapid_connected = rapid_connected or not hit.is_empty()
	rapid_strike_index += 1
	if rapid_strike_index < RAPID_STRIKE_COUNT:
		pending_attack = kind
		windup += RAPID_STRIKE_INTERVAL
		return
	if not rapid_connected:
		attack_missed.emit(kind)

func _scan_spin(reach: float) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var origin := global_position + Vector3.UP * 1.25
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin, COMBAT_RAY_MASK, [get_rid()])
	query.hit_from_inside = true
	query.collide_with_areas = true
	for target: Node3D in get_tree().get_nodes_in_group("combat_target"):
		var center := target.global_position + Vector3.UP * 1.25
		var direction := origin.direction_to(center)
		query.to = origin + direction * minf(reach, origin.distance_to(center))
		var hit := _combat_contact(space, query)
		if hit.get("collider") == target:
			hits.append(hit)
	return hits

func _scan_attack(reach: float) -> Dictionary:
	var camera := first_person_camera if first_person else third_person_camera
	var view := camera.global_transform
	var origin := global_position + Vector3.UP * 1.25
	var view_distance := view.origin.distance_to(origin) + reach
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(view.origin, view.origin, COMBAT_RAY_MASK, [get_rid()])
	query.hit_from_inside = true
	query.collide_with_areas = true
	var offsets := [Vector2.ZERO] if first_person else THIRD_PERSON_AIM_OFFSETS
	for offset: Vector2 in offsets:
		var ray_direction := (view.basis * Vector3(offset.x, offset.y, -1.0)).normalized()
		query.from = view.origin
		query.to = view.origin + ray_direction * view_distance
		var sight := _combat_contact(space, query)
		var target := sight.get("collider") as Node3D
		if not is_instance_valid(target) or not target.is_in_group("combat_target"):
			continue
		var strike_direction: Vector3 = sight["position"] - origin
		if strike_direction.dot(-global_basis.z) <= 0.0 or strike_direction.length_squared() < 0.0001:
			continue
		if sight.has("part"):
			if offset != Vector2.ZERO or strike_direction.length() > reach:
				continue
			# Check the path at the aimed height, so a low hit can reach a leg.
			var point: Vector3 = sight["position"]
			query.from = Vector3(origin.x, clampf(point.y, global_position.y + 0.28, global_position.y + 2.0), origin.z)
			query.to = point + query.from.direction_to(point) * 0.025
			if _combat_contact(space, query).get("collider") == target:
				return sight
			continue
		query.from = origin
		query.to = origin + strike_direction.normalized() * reach
		var contact := _combat_contact(space, query)
		if contact.get("collider") == target:
			return contact
	return {}

func _combat_contact(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	var hit := space.intersect_ray(query)
	var collider: Object = hit.get("collider")
	if collider is Area3D:
		hit["collider"] = collider.get_meta(&"combat_target")
		hit["part"] = collider.get_meta(&"combat_part")
	return hit

func get_aim_hit() -> Dictionary:
	var kind := "jab" if pending_attack.is_empty() else pending_attack
	var data: Dictionary = SKILLS[kind] if SKILLS.has(kind) else ATTACKS[kind]
	if kind == "spin_strike":
		var hits := _scan_spin(data["reach"])
		return {"collider": hits[0]["collider"]} if not hits.is_empty() else {}
	return _scan_attack(data["reach"])

func get_aim_target() -> Node3D:
	return get_aim_hit().get("collider") as Node3D

func _reset_pose() -> void:
	if animation and animation.is_valid():
		animation.kill()
	for limb in rests:
		limb.position = rests[limb]
		limb.rotation = Vector3.ZERO
	for limb_joints in joints.values():
		for joint: Node3D in limb_joints:
			joint.rotation = Vector3.ZERO
	upper_body.rotation = Vector3.ZERO
	upper_body.position.y = 1.24
	first_arms.position = Vector3.ZERO
	avatar.rotation.y = 0.0
	avatar.rotation.z = 0.0
	first_arms.rotation.z = 0.0
	fp_foot.hide()

func _animate_attack(kind: String, strike_time: float) -> void:
	_reset_pose()
	var kicking := kind == "kick"
	var power := kind == "power_strike"
	var heavy := kind == "heavy" or power
	var use_right := heavy or (kind == "jab" and combo_step == 1)
	var limb := kick_leg if kicking else (right_arm if use_right else left_arm)
	var view_limb := fp_foot if kicking else (fp_right if use_right else fp_left)
	var swing: Array = joints[limb]
	var side := signf(limb.position.x)
	fp_foot.visible = kicking
	animation = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD)
	var draw := strike_time * (0.58 if heavy or kicking else 0.32)
	var launch := strike_time - draw
	animation.tween_property(swing[0], "rotation:x", 0.77 if kicking else (-0.51 if heavy else 0.39), draw)
	animation.tween_property(swing[1], "rotation:x", -1.25 if kicking else 1.28, draw)
	animation.tween_property(upper_body, "rotation:y", -side * (0.32 if heavy else 0.12), draw)
	animation.tween_property(view_limb, "position", rests[view_limb] + Vector3(side * 0.085, 0.13, 0.10), draw)
	animation.chain()
	animation.tween_property(swing[0], "rotation:x", 1.47, launch).set_ease(Tween.EASE_OUT)
	animation.tween_property(swing[0], "rotation:y", side * (0.46 if heavy else 0.15), launch)
	animation.tween_property(swing[1], "rotation:x", -0.09 if kicking else 0.14, launch)
	animation.tween_property(upper_body, "rotation:y", side * (0.36 if heavy else 0.19), launch)
	animation.tween_property(upper_body, "rotation:x", -0.15 if kicking else 0.13, launch)
	animation.tween_property(limb, "position:z", rests[limb].z - (0.25 if power else 0.10), launch)
	animation.tween_property(view_limb, "position", rests[view_limb] + Vector3(-side * 0.24, 0.22, -0.58), launch)
	animation.tween_property(view_limb, "rotation", Vector3(0.14, side * 0.20, side * 0.20), launch)
	animation.chain().tween_interval(0.025 if heavy else 0.015)
	animation.chain()
	for target in [swing[0], swing[1], upper_body, view_limb]:
		animation.tween_property(target, "rotation", Vector3.ZERO, 0.20).set_ease(Tween.EASE_OUT)
	animation.tween_property(limb, "position", rests[limb], 0.19)
	animation.tween_property(view_limb, "position", rests[view_limb], 0.18)
	animation.finished.connect(func(): fp_foot.hide())

func _animate_skill(kind: String) -> void:
	var strike_time: float = SKILLS[kind].get("windup", 0.0)
	if kind == "power_strike":
		_animate_attack(kind, strike_time)
		return
	_reset_pose()
	animation = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	match kind:
		"rapid_strikes":
			for i in range(RAPID_STRIKE_COUNT):
				var limb := left_arm if i % 2 == 0 else right_arm
				var view_limb := fp_left if i % 2 == 0 else fp_right
				var launch := strike_time if i == 0 else 0.055
				var punch: Array = joints[limb]
				animation.tween_property(punch[0], "rotation:x", 1.43, launch)
				animation.tween_property(punch[1], "rotation:x", 0.26, launch)
				animation.tween_property(upper_body, "rotation:y", signf(limb.position.x) * 0.22, launch)
				animation.tween_property(view_limb, "position", view_limb.position + Vector3(0, 0.17, -0.48), launch)
				animation.chain().tween_property(punch[0], "rotation:x", 0.64, 0.075)
				animation.tween_property(punch[1], "rotation:x", 0.88, 0.075)
				animation.tween_property(upper_body, "rotation:y", 0.0, 0.075)
				animation.tween_property(view_limb, "position", rests[view_limb], 0.075)
				animation.chain()
		"spin_strike":
			fp_foot.show()
			animation.tween_property(avatar, "rotation:y", -PI, strike_time)
			var kick: Array = joints[kick_leg]
			animation.tween_property(kick[0], "rotation", Vector3(0.89, 0, 1.04), strike_time)
			animation.tween_property(kick[1], "rotation:x", -0.28, strike_time)
			animation.tween_property(fp_foot, "position", fp_foot.position + Vector3(-0.54, 0.23, -0.44), strike_time)
			animation.tween_property(first_arms, "rotation:z", -0.39, strike_time)
			animation.chain().tween_property(avatar, "rotation:y", -TAU, 0.25)
			animation.tween_property(kick[0], "rotation", Vector3.ZERO, 0.25)
			animation.tween_property(kick[1], "rotation:x", 0.0, 0.25)
			animation.tween_property(fp_foot, "position", rests[fp_foot], 0.23)
			animation.tween_property(first_arms, "rotation:z", 0.0, 0.25)
			animation.finished.connect(func(): fp_foot.hide())
		"reinforce", "recharge":
			var bracing := kind == "reinforce"
			var lift := Vector3(0.24, 0.25, -0.29) if bracing else Vector3(-0.20, 0.34, -0.12)
			for limb in [left_arm, right_arm, fp_left, fp_right]:
				var side := 1.0 if limb == left_arm or limb == fp_left else -1.0
				var offset := Vector3(lift.x * side, lift.y, lift.z)
				if joints.has(limb):
					animation.tween_property(joints[limb][0], "rotation", Vector3(0.65, -side * 0.25, 0), 0.14)
					animation.tween_property(joints[limb][1], "rotation:x", 1.40, 0.14)
				else:
					animation.tween_property(limb, "position", rests[limb] + offset, 0.14)
			animation.chain().tween_interval(0.05)
			animation.chain()
			for limb in [left_arm, right_arm, fp_left, fp_right]:
				if joints.has(limb):
					animation.tween_property(joints[limb][0], "rotation", Vector3.ZERO, 0.16)
					animation.tween_property(joints[limb][1], "rotation:x", 0.0, 0.16)
				else:
					animation.tween_property(limb, "position", rests[limb], 0.16)

func _animate_guard() -> void:
	animation = create_tween().set_parallel(true)
	for arm in [left_arm, right_arm]:
		animation.tween_property(joints[arm][0], "rotation", Vector3(0.61, signf(arm.position.x) * 0.35, 0), 0.09)
		animation.tween_property(joints[arm][1], "rotation:x", 1.52, 0.09)
	animation.tween_property(fp_left, "position", fp_left.position + Vector3(0.14, 0.34, -0.14), 0.09)
	animation.tween_property(fp_right, "position", fp_right.position + Vector3(-0.14, 0.34, -0.14), 0.09)

func _request_dodge() -> void:
	if not is_on_floor() or dodge_left > 0.0 or not pending_attack.is_empty():
		return
	if stamina < DODGE_COST:
		action_denied.emit("Для уклонения нужно 20 энергии")
		return
	dodge_direction = _movement_direction().normalized()
	if dodge_direction.is_zero_approx():
		dodge_direction = global_basis.z
	dodge_left = DODGE_DURATION
	cooldown = 0.38
	parry_left = 0.0
	block_held = false
	buffered_attack = ""
	clear_combo()
	_spend_energy(DODGE_COST, 0.55)
	_reset_pose()
	var lean := -dodge_direction.dot(global_basis.x) * 0.34
	animation = create_tween().set_parallel(true)
	animation.tween_property(avatar, "rotation:z", lean, 0.08)
	animation.tween_property(first_arms, "rotation:z", lean * 0.5, 0.08)
	animation.chain().tween_property(avatar, "rotation:z", 0.0, DODGE_DURATION - 0.08)
	animation.parallel().tween_property(first_arms, "rotation:z", 0.0, DODGE_DURATION - 0.08)

func _spend_energy(cost: float, delay: float) -> void:
	stamina -= cost
	regen_delay = delay
	vitals_changed.emit(hp, stamina)

func restore_energy(amount: float) -> void:
	stamina = minf(100.0, stamina + amount)
	vitals_changed.emit(hp, stamina)

func calibration_feedback() -> void:
	hp = maxi(1, hp - 20)
	chest_condition = 55
	drive_condition = 70
	_update_component_wear()
	vitals_changed.emit(hp, stamina)

func _update_component_wear() -> void:
	chest_material.set_shader_parameter("wear", 1.0 - chest_condition / 100.0)
	drive_material.set_shader_parameter("wear", 1.0 - drive_condition / 100.0)

func receive_damage(amount: int, hit_drive := false) -> int:
	last_defense = Defense.NONE
	if not enabled or hp <= 0 or amount <= 0:
		return 0
	if dodge_left > DODGE_DURATION - DODGE_INVULNERABILITY:
		last_defense = Defense.DODGE
		return 0
	if parry_left > 0.0 and stamina >= PARRY_COST:
		last_defense = Defense.PARRY
		parry_left = 0.0
		_spend_energy(PARRY_COST, 0.55)
		return 0
	var actual := amount
	if block_held and stamina >= BLOCK_COST:
		last_defense = Defense.BLOCK
		_spend_energy(BLOCK_COST, 0.65)
		actual = maxi(1, int(amount * 0.25))
	else:
		clear_combo()
		buffered_attack = ""
	if armor_left > 0.0:
		actual = maxi(1, roundi(actual * (100 - skill_power("reinforce")) / 100.0))
	if component_damage_enabled:
		if hit_drive:
			drive_condition = maxi(0, drive_condition - actual * 2)
		else:
			actual += roundi(actual * 0.25 * (1.0 - chest_condition / 100.0))
			chest_condition = maxi(0, chest_condition - actual * 2)
		_update_component_wear()
	hp = maxi(0, hp - actual)
	vitals_changed.emit(hp, stamina)
	if hp == 0: player_defeated.emit()
	return actual
