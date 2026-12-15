extends CharacterBody3D

const RobotVisual = preload("res://scripts/RobotVisual.gd")
const DamageEffects = preload("res://scripts/RobotDamageEffects.gd")
const PART_LAYER := 8
const PARTS := {
	&"Torso": {"name": "Корпус", "hp": 70},
	&"Head": {"name": "Голова", "hp": 35},
	&"LeftArm": {"name": "Левая рука", "hp": 45},
	&"RightArm": {"name": "Правая рука", "hp": 45},
	&"LeftLeg": {"name": "Левая нога", "hp": 50},
	&"RightLeg": {"name": "Правая нога", "hp": 50},
	&"ChestPlate": {"name": "Нагрудная броня", "hp": 30},
}
const BREAKABLE := [&"LeftArm", &"RightArm", &"LeftLeg", &"RightLeg", &"ChestPlate"]

@export var show_idle_label := true
@export var title := "РОБОТ"
@export var max_hp := 100
@export var armor_color := Color(0.79, 0.21, 0.14)

@onready var chassis: Node3D = $Chassis
@onready var torso: MeshInstance3D = $Chassis/Torso
@onready var left_arm: MeshInstance3D = $Chassis/LeftArm
@onready var right_arm: MeshInstance3D = $Chassis/RightArm
@onready var left_leg: MeshInstance3D = $LeftLeg
@onready var right_leg: MeshInstance3D = $RightLeg
@onready var label: Label3D = $EnemyLabel

var hp: int
var home: Transform3D
var swing: Tween
var collapse: Tween
var debris: Array[RigidBody3D] = []
var parts: Dictionary[StringName, MeshInstance3D] = {}
var part_hp: Dictionary[StringName, int] = {}
var part_capacity: Dictionary[StringName, int] = {}
var hitboxes: Dictionary[StringName, Area3D] = {}
var materials: Dictionary[StringName, ShaderMaterial] = {}
var models: Dictionary[StringName, Node3D] = {}
var visual_profile := -1
var walk_blend := 0.0
var gait_step := 0
var steel_audio: Node
var rest_positions: Dictionary[MeshInstance3D, Vector3] = {}
var flashes: Dictionary[StringName, Tween] = {}
var gait := 0.0
var stun_left := 0.0
var knockback := Vector3.ZERO
var damage_rng := RandomNumberGenerator.new()
var effects := DamageEffects.new()
var use_right_arm := false
var structural_training := false
var training_parts: Array[StringName] = []
var _action_text := ""
var _action_color := Color.WHITE

func _ready() -> void:
	steel_audio = get_node_or_null("/root/SteelAudio")
	home = global_transform
	add_child(effects)
	parts = {&"Torso": torso, &"Head": $Chassis/Head, &"ChestPlate": $Chassis/Torso/ChestPlate,
		&"LeftArm": left_arm, &"RightArm": right_arm, &"LeftLeg": left_leg, &"RightLeg": right_leg}
	for part_id: StringName in PARTS:
		var mesh := parts[part_id]
		rest_positions[mesh] = mesh.position
		materials[part_id] = RobotVisual.armor(armor_color)
		_add_hitbox(part_id, mesh)
	$CollisionShape3D.shape = $CollisionShape3D.shape.duplicate()
	configure(title, max_hp, armor_color)
	reset()

func configure(new_title: String, health: int, color: Color) -> void:
	title = new_title
	max_hp = health
	armor_color = color
	var capacity_factor := lerpf(0.8, 1.2, clampf((max_hp - 60) / 80.0, 0.0, 1.0))
	var profile := 1
	if health <= 80:
		profile = 0
	elif health >= 130:
		profile = 2
	if profile != visual_profile:
		_build_model(profile)
	for part_id: StringName in parts:
		var paint := armor_color.darkened(0.13) if part_id == &"ChestPlate" else armor_color
		materials[part_id].set_shader_parameter("paint", paint)
		part_capacity[part_id] = roundi(int(PARTS[part_id]["hp"]) * capacity_factor)

func _build_model(profile: int) -> void:
	for model in models.values():
		model.get_parent().remove_child(model)
		model.queue_free()
	visual_profile = profile
	var lighting: Color = [Color("#8bf2f2"), Color("#ffad48"), Color("#ffd079")][profile]
	var visual := RobotVisual.new(lighting)
	models[&"Torso"] = visual.torso(torso, materials[&"Torso"])
	models[&"Head"] = visual.head(parts[&"Head"], materials[&"Head"], profile)
	models[&"ChestPlate"] = visual.chest(parts[&"ChestPlate"], materials[&"ChestPlate"])
	models[&"LeftArm"] = visual.arm(left_arm, materials[&"LeftArm"], -1.0, profile)
	models[&"RightArm"] = visual.arm(right_arm, materials[&"RightArm"], 1.0, profile)
	models[&"LeftLeg"] = visual.leg(left_leg, materials[&"LeftLeg"], -1.0, profile)
	models[&"RightLeg"] = visual.leg(right_leg, materials[&"RightLeg"], 1.0, profile)

func _arm_joints(limb: MeshInstance3D) -> Array[Node3D]:
	return [limb.get_node("FabricatedModel/Shoulder"), limb.get_node("FabricatedModel/Shoulder/Elbow")]

func _leg_joints(limb: MeshInstance3D) -> Array[Node3D]:
	return [limb.get_node("FabricatedModel/Hip"), limb.get_node("FabricatedModel/Hip/Knee")]

func _add_hitbox(part_id: StringName, mesh: MeshInstance3D) -> void:
	var area := Area3D.new()
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = false
	area.set_meta(&"combat_target", self)
	area.set_meta(&"combat_part", part_id)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.get_aabb().size
	collider.shape = shape
	collider.position = mesh.get_aabb().get_center()
	area.add_child(collider)
	mesh.add_child(area)
	hitboxes[part_id] = area

func reset() -> void:
	_stop_swing()
	if collapse and collapse.is_valid():
		collapse.kill()
	chassis.position.y = 0.0
	label.position.y = 3.0
	_set_collision_height(2.5)
	for part_id: StringName in parts:
		if flashes.has(part_id):
			flashes[part_id].kill()
		var mesh := parts[part_id]
		mesh.position = rest_positions[mesh]
		materials[part_id].set_shader_parameter("wear", 0.0)
		materials[part_id].set_shader_parameter("impact", 0.0)
		mesh.show()
		hitboxes[part_id].collision_layer = PART_LAYER
		part_hp[part_id] = part_capacity[part_id]
	flashes.clear()
	for piece in debris:
		piece.hide()
		piece.collision_layer = 0
		piece.collision_mask = 0
		piece.queue_free()
	debris.clear()
	effects.clear()
	global_transform = home
	reset_physics_interpolation()
	gait = 0.0
	walk_blend = 0.0
	gait_step = 0
	stun_left = 0.0
	knockback = Vector3.ZERO
	use_right_arm = false
	stop_walk()
	hp = max_hp
	collision_layer = 2
	add_to_group("combat_target")
	set_combat_action()

func part_name(part_id: StringName) -> String:
	return PARTS[part_id]["name"]

func strike(amount: int, part_id: StringName, point: Vector3, direction: Vector3,
		kind: String, combo_critical: bool) -> Dictionary:
	if hp <= 0 or amount <= 0 or not parts.has(part_id) or not parts[part_id].visible:
		return {}
	var force := 0.05
	match kind:
		"heavy", "kick", "spin_strike":
			force = 0.18
		"power_strike":
			force = 0.30
	if combo_critical:
		force += 0.13
	var structural_critical := damage_rng.randf() < 0.09 + force * 0.35
	var local_damage := roundi(amount * 1.6) if structural_critical else amount
	if structural_training and part_id not in training_parts:
		return {}
	part_hp[part_id] = maxi(0, part_hp[part_id] - local_damage)
	var wear := 1.0 - float(part_hp[part_id]) / part_capacity[part_id]
	var actual := mini(hp - int(structural_training), amount)
	hp -= actual
	var detached := false
	if hp == 0:
		_break_apart(point, direction)
	else:
		var chance := force + wear * 0.31 + (0.18 if structural_critical else 0.0)
		detached = part_id in BREAKABLE and (
			part_hp[part_id] == 0 if structural_training else damage_rng.randf() < chance)
		if detached:
			_detach(part_id, point, direction, 4.0 + force * 7.0)
			if part_id in [&"LeftLeg", &"RightLeg"] and not left_leg.visible and not right_leg.visible:
				_lower_chassis()
		else:
			_flash_part(part_id, wear)
			if wear >= 0.62:
				effects.start_smoke(parts[part_id])
		var forceful := force >= 0.18
		effects.impact(point, direction, 30 if detached else (21 if forceful or structural_critical else 12),
			detached or forceful, false, forceful or detached)
	_update_label()
	return {"damage": actual, "critical": structural_critical, "detached": detached}

func _flash_part(part_id: StringName, wear: float) -> void:
	if flashes.has(part_id):
		flashes[part_id].kill()
	var material := materials[part_id]
	material.set_shader_parameter("wear", wear)
	material.set_shader_parameter("impact", 1.15)
	var flash := create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	flashes[part_id] = flash
	flash.tween_property(material, "shader_parameter/impact", 0.0, 0.24)

func _break_apart(point: Vector3, direction: Vector3) -> void:
	_stop_swing()
	stop_walk()
	if collapse and collapse.is_valid():
		collapse.kill()
	collision_layer = 0
	remove_from_group("combat_target")
	var center := torso.global_position
	# Release the plate before the torso so each keeps its own pose and geometry.
	for part_id: StringName in BREAKABLE + [&"Head", &"Torso"]:
		var outward := center.direction_to(parts[part_id].global_position)
		if part_id == &"ChestPlate":
			outward = global_basis.x * 0.85 + Vector3.UP * 0.25
		var launch := (direction + outward * 1.45).normalized()
		_detach(part_id, point, launch, damage_rng.randf_range(4.0, 7.5))
	effects.impact(center, Vector3.UP, 58, true, true)

func _detach(part_id: StringName, point: Vector3, direction: Vector3, force: float) -> void:
	var mesh := parts[part_id]
	if not mesh.visible:
		return
	var piece := RigidBody3D.new()
	piece.collision_layer = 4
	piece.collision_mask = 1
	piece.mass = 2.4 if part_id == &"Torso" else 0.9
	piece.contact_monitor = true
	piece.max_contacts_reported = 1
	piece.body_entered.connect(_on_debris_landed.bind(piece), CONNECT_ONE_SHOT)
	piece.continuous_cd = true
	add_child(piece)
	piece.top_level = true
	piece.global_transform = mesh.global_transform
	piece.reset_physics_interpolation()
	var model := models[part_id].duplicate() as Node3D
	piece.add_child(model)
	for panel: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for index in range(panel.mesh.get_surface_count()):
			if panel.mesh.surface_get_material(index) == materials[part_id]:
				panel.set_surface_override_material(index, materials[part_id].duplicate())
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.get_aabb().size
	collider.shape = shape
	piece.add_child(collider)
	mesh.hide()
	hitboxes[part_id].collision_layer = 0
	effects.stop_smoke(mesh)
	part_hp[part_id] = 0
	var launch := direction.normalized() * force + Vector3.UP * 2.6
	piece.apply_impulse(launch * piece.mass, (point - piece.global_position).limit_length(0.45))
	piece.apply_torque_impulse(Vector3(damage_rng.randf_range(-1.0, 1.0),
		damage_rng.randf_range(-1.0, 1.0), damage_rng.randf_range(-1.0, 1.0)) * piece.mass * 0.65)
	debris.append(piece)

func _on_debris_landed(_body: Node, piece: RigidBody3D) -> void:
	if steel_audio:
		steel_audio.play_at("debris", piece.global_position, -3.0)

func _lower_chassis() -> void:
	_set_collision_height(1.95)
	collapse = create_tween().set_parallel(true)
	collapse.tween_property(chassis, "position:y", -0.57, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	collapse.tween_property(label, "position:y", 2.43, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _set_collision_height(height: float) -> void:
	var shape := $CollisionShape3D.shape as BoxShape3D
	shape.size.y = height
	$CollisionShape3D.position.y = height * 0.5

func set_combat_action(text := "", color := Color.WHITE) -> void:
	_action_text = text
	_action_color = color
	_update_label()

func _update_label() -> void:
	label.visible = show_idle_label or (hp > 0 and (not _action_text.is_empty() or stun_left > 0.0))
	if hp <= 0:
		label.text = "%s\nВЫВЕДЕН ИЗ СТРОЯ" % title
		label.modulate = Color(0.91, 0.57, 0.35)
		return
	var caption := title if _action_text.is_empty() else _action_text
	label.modulate = _action_color
	if stun_left > 0.0:
		caption = "ОГЛУШЁН"
		label.modulate = Color(1.0, 0.76, 0.29)
	label.text = "%s\n%d / %d HP" % [caption, hp, max_hp] if show_idle_label else caption

func stagger(duration: float, impulse: Vector3) -> void:
	stun_left = maxf(stun_left, duration)
	if not impulse.is_zero_approx():
		knockback = impulse
	_stop_swing()
	stop_walk()
	set_combat_action()

func recover(delta: float, bounds: Rect2) -> void:
	var at := global_position
	var next := Vector2(at.x + knockback.x * delta, at.z + knockback.z * delta).clamp(bounds.position, bounds.end)
	velocity = Vector3(next.x - at.x, 0.0, next.y - at.z) / delta
	move_and_slide()
	knockback = knockback.move_toward(Vector3.ZERO, 12.0 * delta)
	stun_left = maxf(0.0, stun_left - delta)
	if stun_left == 0.0:
		knockback = Vector3.ZERO
		stop_walk()
		_update_label()

func movement_factor() -> float:
	var speed_factor := 1.0
	for leg: StringName in [&"LeftLeg", &"RightLeg"]:
		if parts[leg].visible:
			speed_factor *= lerpf(0.73, 1.0, float(part_hp[leg]) / part_capacity[leg])
		else:
			speed_factor *= 0.54
	return speed_factor if left_leg.visible or right_leg.visible else 0.0

func step(direction: Vector3, speed: float, delta: float, face_motion := true) -> void:
	if face_motion:
		look_at(global_position + direction, Vector3.UP)
	var factor := movement_factor()
	velocity = direction * speed * factor
	move_and_slide()

func stop_walk() -> void:
	velocity = Vector3.ZERO

func _process(delta: float) -> void:
	if hp <= 0 or swing and swing.is_running():
		return
	var pace := Vector2(velocity.x, velocity.z).length()
	walk_blend = lerpf(walk_blend, clampf(pace / 2.4, 0.0, 1.0), 1.0 - exp(-13.0 * delta))
	gait += delta * (5.0 + pace * 2.4)
	var step_index := floori(gait / PI)
	if steel_audio and pace > 0.4 and step_index != gait_step:
		steel_audio.play_at("step", global_position, -2.0)
	gait_step = step_index
	for index in range(2):
		var phase := gait + index * PI
		var leg := _leg_joints(left_leg if index == 0 else right_leg)
		var arm := _arm_joints(left_arm if index == 0 else right_arm)
		leg[0].rotation.x = sin(phase) * 0.46 * walk_blend
		leg[1].rotation.x = -maxf(0.0, sin(phase - 0.83)) * 0.65 * walk_blend
		if is_zero_approx(chassis.rotation.z) and _action_text.is_empty():
			arm[0].rotation.x = 0.12 - sin(phase) * 0.24 * walk_blend
			arm[1].rotation.x = 0.24 + cos(phase) * 0.10 * walk_blend

func attack_arms() -> int:
	return int(left_arm.visible) + int(right_arm.visible)

func can_kick() -> bool:
	return left_leg.visible and right_leg.visible

func _attack_limb(kind: String) -> MeshInstance3D:
	if kind == "kick":
		return right_leg
	return right_arm if right_arm.visible and (use_right_arm or not left_arm.visible) else left_arm

func prepare_attack(kind: String, duration: float) -> void:
	_stop_swing()
	var limb := _attack_limb(kind)
	var side := signf(limb.position.x)
	var kicking := kind == "kick"
	var heavy := kind == "heavy"
	var joints := _leg_joints(limb) if kicking else _arm_joints(limb)
	swing = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	swing.tween_property(joints[0], "rotation:x", 0.72 if kicking else (-0.68 if heavy else 0.08), duration)
	swing.tween_property(joints[1], "rotation:x", -1.32 if kicking else 1.38, duration)
	swing.tween_property(chassis, "rotation:y", -side * (0.28 if heavy else 0.12), duration)
	swing.tween_property(chassis, "rotation:x", -0.13 if kicking else -0.035, duration)

func attack(kind := "jab") -> bool:
	if attack_arms() == 0 or (kind == "kick" and not can_kick()):
		return false
	if swing and swing.is_valid():
		swing.kill()
	var limb := _attack_limb(kind)
	var kicking := kind == "kick"
	var heavy := kind == "heavy"
	if not kicking:
		use_right_arm = not use_right_arm
	var side := signf(limb.position.x)
	var joints := _leg_joints(limb) if kicking else _arm_joints(limb)
	var rest := rest_positions[limb]
	swing = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	swing.tween_property(joints[0], "rotation:x", 1.44 if kicking else 1.49, 0.085)
	swing.tween_property(joints[1], "rotation:x", -0.12 if kicking else 0.14, 0.085)
	swing.tween_property(joints[0], "rotation:y", side * (0.53 if heavy else 0.16), 0.085)
	swing.tween_property(limb, "position", rest + Vector3(0, 0.03, -0.16), 0.085)
	swing.tween_property(chassis, "rotation:y", side * (0.31 if heavy else 0.18), 0.085)
	swing.tween_property(chassis, "rotation:x", -0.18 if kicking else 0.14, 0.085)
	swing.chain().tween_interval(0.035)
	swing.chain().tween_property(joints[0], "rotation", Vector3.ZERO, 0.25)
	swing.parallel().tween_property(joints[1], "rotation", Vector3.ZERO, 0.25)
	swing.parallel().tween_property(limb, "position", rest, 0.25)
	swing.parallel().tween_property(chassis, "rotation", Vector3.ZERO, 0.25)
	return true

func pose_guard() -> void:
	_stop_swing()
	swing = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for arm in [left_arm, right_arm]:
		var joints := _arm_joints(arm)
		swing.tween_property(joints[0], "rotation", Vector3(0.60, signf(arm.position.x) * 0.33, 0), 0.10)
		swing.tween_property(joints[1], "rotation:x", 1.55, 0.10)

func pose_dodge(side: float) -> void:
	_stop_swing()
	swing = create_tween().set_trans(Tween.TRANS_SINE)
	swing.tween_property(chassis, "rotation:z", -side * 0.29, 0.084).set_ease(Tween.EASE_OUT)
	swing.tween_property(chassis, "rotation:z", 0.0, 0.19).set_ease(Tween.EASE_IN_OUT)

func clear_action(keep_pose := false) -> void:
	if not keep_pose:
		_stop_swing()
	set_combat_action()

func _stop_swing() -> void:
	if swing and swing.is_valid():
		swing.kill()
	for limb in [left_arm, right_arm]:
		limb.position = rest_positions[limb]
		for joint in _arm_joints(limb):
			joint.rotation = Vector3.ZERO
	for limb in [left_leg, right_leg]:
		limb.position = rest_positions[limb]
		for joint in _leg_joints(limb):
			joint.rotation = Vector3.ZERO
	chassis.rotation = Vector3.ZERO
