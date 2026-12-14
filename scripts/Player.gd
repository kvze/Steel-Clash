extends CharacterBody3D

signal attack_hit(collider: Object, hit_position: Vector3, attack: String, damage: int)
signal attack_missed(attack: String)
signal attack_started(attack: String)
signal action_denied(message: String)
signal vitals_changed(hp: int, stamina: float)
signal player_defeated
signal camera_changed(first_person: bool)

const ATTACKS = {
	"jab": {"damage": 20, "cost": 12.0, "time": 0.38, "reach": 2.5, "windup": 0.10},
	"heavy": {"damage": 35, "cost": 25.0, "time": 0.85, "reach": 2.8, "windup": 0.26},
	"kick": {"damage": 25, "cost": 18.0, "time": 0.60, "reach": 3.2, "windup": 0.18}
}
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
var block_held: bool = false
var animation: Tween
var rests: Dictionary = {}

func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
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
	pending_attack = ""
	windup = 0.0
	cooldown = 0.0
	regen_delay = 0.0
	if animation and animation.is_valid():
		animation.kill()
	for limb in rests:
		limb.position = rests[limb]
	fp_foot.hide()
	vitals_changed.emit(hp, stamina)

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	cooldown = maxf(0.0, cooldown - delta)
	regen_delay = maxf(0.0, regen_delay - delta)
	block_held = Input.is_physical_key_pressed(KEY_Q) and pending_attack.is_empty() and cooldown <= 0.0
	if regen_delay <= 0.0 and not block_held and stamina < 100.0:
		stamina = minf(100.0, stamina + 24.0 * delta)
		vitals_changed.emit(hp, stamina)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	var input_vec := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): input_vec.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): input_vec.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): input_vec.y += 1.0
	input_vec = input_vec.normalized()
	var direction := global_transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)
	var move_speed := speed * (0.50 if block_held else (0.65 if not pending_attack.is_empty() else 1.0))
	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	move_and_slide()
	if not pending_attack.is_empty():
		windup -= delta
		if windup <= 0.0:
			var attack := pending_attack
			pending_attack = ""
			_resolve_attack(attack)

func _unhandled_input(event: InputEvent) -> void:
	if not enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pitch = clampf(pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-65), deg_to_rad(55))
		camera_rig.rotation.x = pitch
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT: request_attack("jab")
		elif event.button_index == MOUSE_BUTTON_RIGHT: request_attack("heavy")
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: request_attack("jab")
			KEY_F: request_attack("kick")
			KEY_C: _set_camera_mode(not first_person)

func _set_camera_mode(value: bool) -> void:
	first_person = value
	if first_person:
		first_person_camera.make_current()
	else:
		third_person_camera.make_current()
	body_mesh.visible = not first_person
	avatar.visible = not first_person
	first_arms.visible = first_person
	camera_changed.emit(first_person)

func request_attack(kind: String) -> void:
	if not enabled or not ATTACKS.has(kind) or cooldown > 0.0 or not pending_attack.is_empty():
		return
	if block_held or Input.is_physical_key_pressed(KEY_Q):
		action_denied.emit("Отпустите Q, чтобы атаковать")
		return
	var data: Dictionary = ATTACKS[kind]
	var cost: float = data["cost"]
	if stamina < cost:
		action_denied.emit("Недостаточно энергии — дождитесь восстановления")
		return
	stamina -= cost
	regen_delay = 0.55
	cooldown = data["time"]
	windup = data["windup"]
	pending_attack = kind
	vitals_changed.emit(hp, stamina)
	attack_started.emit(kind)
	_animate_attack(kind, windup)

func _resolve_attack(kind: String) -> void:
	var data: Dictionary = ATTACKS[kind]
	var hit := _scan_attack(float(data["reach"]))
	if not hit.is_empty():
		attack_hit.emit(hit["collider"], hit["position"], kind, int(data["damage"]))
	else:
		attack_missed.emit(kind)

func _scan_attack(reach: float) -> Dictionary:
	var forward := -global_transform.basis.z.normalized()
	# Все лучи стартуют от робота, не от камеры. Центр имеет приоритет.
	# Каждый луч останавливается на первой коллизии — стены не простреливаются.
	var origin := global_position + Vector3.UP * 1.25
	var fallback: Dictionary = {}
	var excluded: Array[RID] = [get_rid()]
	for angle in [0.0, -0.15, 0.15]:
		var ray_dir := forward.rotated(Vector3.UP, angle)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + ray_dir * reach, 1, excluded)
		query.collide_with_areas = false
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty(): continue
		if fallback.is_empty(): fallback = hit
		var target := hit.get("collider") as Node
		if is_instance_valid(target) and target.is_in_group("combat_target"):
			return hit
	return fallback

func get_aim_data() -> Dictionary:
	# Прицел в обоих режимах отображает реальное направление атаки, а не ось камеры.
	var camera := first_person_camera if first_person else third_person_camera
	var hit := _scan_attack(float(ATTACKS["jab"]["reach"]))
	var aim_point := global_position + Vector3.UP * 1.25 - global_transform.basis.z.normalized() * 2.5
	var target_ready := false
	if not hit.is_empty():
		aim_point = hit["position"]
		var target := hit.get("collider") as Node
		target_ready = is_instance_valid(target) and target.is_in_group("combat_target")
	var viewport_size := get_viewport().get_visible_rect().size
	var screen_point := viewport_size * 0.5
	if not camera.is_position_behind(aim_point):
		screen_point = camera.unproject_position(aim_point)
		# Не допускаем ухода прицела за край экрана при резком наклоне камеры.
		screen_point = screen_point.clamp(Vector2(24, 24), viewport_size - Vector2(24, 24))
	return {"position": screen_point, "ready": target_ready}

func _animate_attack(kind: String, strike_time: float) -> void:
	if animation and animation.is_valid(): animation.kill()
	for part_node in rests: part_node.position = rests[part_node]
	fp_foot.visible = kind == "kick"
	animation = create_tween().set_parallel(true)
	var limb: Node3D = left_arm if kind == "jab" else (right_arm if kind == "heavy" else kick_leg)
	var view_limb: Node3D = fp_left if kind == "jab" else (fp_right if kind == "heavy" else fp_foot)
	var distance := 0.70 if kind == "heavy" else 0.55
	animation.tween_property(limb, "position", limb.position + Vector3(0, 0.18 if kind == "kick" else 0.0, -distance), strike_time)
	animation.tween_property(view_limb, "position", view_limb.position + Vector3(0, 0.12, -0.55), strike_time)
	animation.chain().tween_property(limb, "position", rests[limb], 0.17)
	animation.parallel().tween_property(view_limb, "position", rests[view_limb], 0.17)
	animation.finished.connect(func(): fp_foot.hide())

func receive_damage(amount: int) -> int:
	if not enabled or hp <= 0: return 0
	var actual := amount
	if block_held and stamina >= 8.0:
		stamina -= 8.0
		regen_delay = 0.65
		actual = maxi(1, int(amount * 0.25))
	hp = maxi(0, hp - actual)
	vitals_changed.emit(hp, stamina)
	if hp == 0: player_defeated.emit()
	return actual
