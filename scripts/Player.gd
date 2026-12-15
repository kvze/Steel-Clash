extends CharacterBody3D

signal attack_hit(collider: Node3D, hit_position: Vector3, attack: String, damage: int,
	critical: bool, finisher: String)
signal attack_missed(attack: String)
signal attack_started(attack: String)
signal action_denied(message: String)
signal vitals_changed(hp: int, stamina: float)
signal player_defeated
signal camera_changed(first_person: bool)

const ATTACKS = {
	"jab": {"damage": 20, "cost": 12.0, "time": 0.36, "reach": 2.5, "windup": 0.10},
	"heavy": {"damage": 35, "cost": 25.0, "time": 0.82, "reach": 2.8, "windup": 0.26},
	"kick": {"damage": 25, "cost": 18.0, "time": 0.56, "reach": 3.2, "windup": 0.18}
}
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
const THIRD_PERSON_AIM_OFFSETS := [
	Vector2.ZERO,
	Vector2(-0.10, 0), Vector2(0.10, 0),
	Vector2(0, -0.08), Vector2(0, 0.08),
	Vector2(-0.08, -0.06), Vector2(0.08, -0.06),
	Vector2(-0.08, 0.06), Vector2(0.08, 0.06),
]

@export var speed: float = 5.5
@export var mouse_sensitivity: float = 0.0025
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var avatar: Node3D = $Avatar
@onready var camera_rig: Node3D = $CameraRig
@onready var first_person_camera: Camera3D = $CameraRig/FirstPersonCamera
@onready var third_person_camera: Camera3D = $CameraRig/SpringArm3D/ThirdPersonCamera
@onready var first_arms: Node3D = $CameraRig/FirstArms
@onready var spring_arm: SpringArm3D = $CameraRig/SpringArm3D
@onready var left_arm: Node3D = $Avatar/LeftArm
@onready var right_arm: Node3D = $Avatar/RightArm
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
var avatar_meshes: Array[MeshInstance3D] = []

func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
	avatar_meshes.assign(avatar.find_children("*", "MeshInstance3D"))
	avatar_meshes.append(body_mesh)
	for limb in [left_arm, right_arm, kick_leg, fp_left, fp_right, fp_foot]:
		rests[limb] = limb.position
	camera_rig.rotation.x = pitch
	_set_camera_mode(false)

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
	_reset_pose()
	vitals_changed.emit(hp, stamina)

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	cooldown = maxf(0.0, cooldown - delta)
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
	if not first_person:
		_align_third_person_camera()
	if not pending_attack.is_empty():
		windup -= delta
		if windup <= 0.0:
			var attack := pending_attack
			pending_attack = ""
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
		_set_camera_mode(not first_person)

func _set_camera_mode(value: bool) -> void:
	first_person = value
	if first_person:
		first_person_camera.make_current()
		body_mesh.hide()
		avatar.hide()
	else:
		_align_third_person_camera()
		third_person_camera.make_current()
	first_arms.visible = first_person
	camera_changed.emit(first_person)

func _align_third_person_camera() -> void:
	# Keep the view converged at melee distance as the spring arm retracts.
	var aim_point := camera_rig.to_global(THIRD_PERSON_AIM_POINT)
	third_person_camera.look_at(aim_point)
	var clear_view := not _avatar_blocks_view(aim_point)
	body_mesh.visible = clear_view
	avatar.visible = clear_view

func _avatar_blocks_view(aim_point: Vector3) -> bool:
	var eye := third_person_camera.global_position
	for mesh in avatar_meshes:
		if mesh.get_aabb().grow(0.06).intersects_segment(mesh.to_local(eye), mesh.to_local(aim_point)):
			return true
	return false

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
		if target == counter_target and counter_left > 0.0:
			counter_target = null
			counter_left = 0.0
			if finisher.is_empty():
				finisher = "Контрудар"
		var critical := not finisher.is_empty()
		var damage := roundi(float(data["damage"]) * (CRITICAL_MULTIPLIER if critical else 1.0))
		attack_hit.emit(target, hit["position"], kind, damage, critical, finisher)
	else:
		clear_combo()
		attack_missed.emit(kind)

func _scan_attack(reach: float) -> Dictionary:
	var camera := first_person_camera if first_person else third_person_camera
	var view := camera.get_camera_transform()
	var origin := global_position + Vector3.UP * 1.25
	var view_distance := view.origin.distance_to(origin) + reach
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(view.origin, view.origin - view.basis.z * view_distance, 1, [get_rid()])
	query.hit_from_inside = true
	var offsets := [Vector2.ZERO] if first_person else THIRD_PERSON_AIM_OFFSETS
	for offset: Vector2 in offsets:
		var ray_direction := (view.basis * Vector3(offset.x, offset.y, -1.0)).normalized()
		query.from = view.origin
		query.to = view.origin + ray_direction * view_distance
		var sight := space.intersect_ray(query)
		var target := sight.get("collider") as Node3D
		if not is_instance_valid(target) or not target.is_in_group("combat_target"):
			continue
		var strike_direction: Vector3 = sight["position"] - origin
		if strike_direction.dot(-global_basis.z) <= 0.0 or strike_direction.length_squared() < 0.0001:
			continue
		# The camera selects the target, but the strike must reach it from the robot.
		query.from = origin
		query.to = origin + strike_direction.normalized() * reach
		var contact := space.intersect_ray(query)
		if contact.get("collider") == target:
			return contact
	return {}

func get_aim_target() -> Node3D:
	var kind := "jab" if pending_attack.is_empty() else pending_attack
	return _scan_attack(float(ATTACKS[kind]["reach"])).get("collider") as Node3D

func _reset_pose() -> void:
	if animation and animation.is_valid():
		animation.kill()
	for limb in rests:
		limb.position = rests[limb]
	avatar.rotation.z = 0.0
	first_arms.rotation.z = 0.0
	fp_foot.hide()

func _animate_attack(kind: String, strike_time: float) -> void:
	_reset_pose()
	fp_foot.visible = kind == "kick"
	animation = create_tween().set_parallel(true)
	var use_right := kind == "heavy" or (kind == "jab" and combo_step == 1)
	var limb := kick_leg if kind == "kick" else (right_arm if use_right else left_arm)
	var view_limb := fp_foot if kind == "kick" else (fp_right if use_right else fp_left)
	var distance := 0.70 if kind == "heavy" else 0.55
	var launch_time := strike_time
	if kind == "heavy":
		var draw_back := strike_time * 0.55
		animation.tween_property(limb, "position", limb.position + Vector3(0, 0.12, 0.24), draw_back)
		animation.tween_property(view_limb, "position", view_limb.position + Vector3(0, 0.08, 0.18), draw_back)
		animation.chain()
		launch_time -= draw_back
	animation.tween_property(limb, "position", rests[limb] + Vector3(0, 0.24 if kind == "kick" else 0.0, -distance), launch_time)
	animation.tween_property(view_limb, "position", rests[view_limb] + Vector3(0, 0.12, -0.55), launch_time)
	animation.chain().tween_property(limb, "position", rests[limb], 0.17)
	animation.parallel().tween_property(view_limb, "position", rests[view_limb], 0.17)
	animation.finished.connect(func(): fp_foot.hide())

func _animate_guard() -> void:
	animation = create_tween().set_parallel(true)
	animation.tween_property(left_arm, "position", left_arm.position + Vector3(0.20, 0.29, -0.26), 0.09)
	animation.tween_property(right_arm, "position", right_arm.position + Vector3(-0.20, 0.29, -0.26), 0.09)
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

func receive_damage(amount: int) -> int:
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
	hp = maxi(0, hp - actual)
	vitals_changed.emit(hp, stamina)
	if hp == 0: player_defeated.emit()
	return actual
