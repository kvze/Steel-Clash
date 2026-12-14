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
var block_held: bool = false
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
	if not first_person:
		_align_third_person_camera()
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
		rotate_y(-event.screen_relative.x * mouse_sensitivity)
		pitch = clampf(pitch - event.screen_relative.y * mouse_sensitivity, deg_to_rad(-65), deg_to_rad(55))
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
