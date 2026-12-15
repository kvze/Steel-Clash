extends CharacterBody3D

@export var title := "РОБОТ"
@export var max_hp := 100
@export var armor_color := Color(0.79, 0.21, 0.14)

@onready var torso: MeshInstance3D = $Torso
@onready var left_arm: MeshInstance3D = $LeftArm
@onready var right_arm: MeshInstance3D = $RightArm
@onready var left_leg: MeshInstance3D = $LeftLeg
@onready var right_leg: MeshInstance3D = $RightLeg
@onready var label: Label3D = $EnemyLabel

var hp: int
var home: Transform3D
var armor: StandardMaterial3D
var flash: Tween
var swing: Tween
var debris: Array[RigidBody3D] = []
var rest_positions := {}
var gait := 0.0
var stun_left := 0.0
var knockback := Vector3.ZERO

func _ready() -> void:
	home = global_transform
	armor = torso.material_override.duplicate()
	armor.albedo_color = armor_color
	for part in [torso, $Head, left_arm, right_arm, left_leg, right_leg]:
		part.material_override = armor
		rest_positions[part] = part.position
	reset()

func reset() -> void:
	for tween in [flash, swing]:
		if tween and tween.is_valid():
			tween.kill()
	for part in debris:
		if is_instance_valid(part):
			part.queue_free()
	debris.clear()
	for part in rest_positions:
		part.position = rest_positions[part]
		part.show()
	torso.material_override = armor
	global_transform = home
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	stun_left = 0.0
	knockback = Vector3.ZERO
	stop_walk()
	hp = max_hp
	collision_layer = 1
	add_to_group("combat_target")
	label.modulate = Color.WHITE
	telegraph(false)

func strike(amount: int) -> int:
	var actual := mini(hp, amount)
	hp -= actual
	if hp <= max_hp * 0.6:
		_detach(left_arm, -1.0)
	if hp <= max_hp * 0.2:
		_detach(right_arm, 1.0)
	if flash and flash.is_valid():
		flash.kill()
	torso.material_override = preload("res://scenes/target_hit_material.tres")
	flash = create_tween()
	flash.tween_interval(0.12)
	flash.tween_callback(func(): torso.material_override = armor)
	if hp == 0:
		collision_layer = 0
		remove_from_group("combat_target")
		label.modulate = Color(0.4, 0.95, 0.7)
	telegraph(false)
	return actual

func telegraph(active: bool) -> void:
	if active:
		label.text = "АТАКА!  •  Q / Alt"
	elif hp > 0 and stun_left > 0.0:
		label.text = "ОГЛУШЁН\n%d / %d HP" % [hp, max_hp]
	elif hp > 0:
		label.text = "%s\n%d / %d HP" % [title, hp, max_hp]
	else:
		label.text = "%s\nВЫВЕДЕН ИЗ СТРОЯ" % title

func stagger(duration: float, impulse: Vector3) -> void:
	stun_left = maxf(stun_left, duration)
	if not impulse.is_zero_approx():
		knockback = impulse
	if swing and swing.is_valid():
		swing.kill()
	for part in [torso, left_arm, right_arm]:
		part.position = rest_positions[part]
	stop_walk()
	label.modulate = Color(1.0, 0.76, 0.29)
	telegraph(false)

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
		label.modulate = Color.WHITE
		telegraph(false)

func step(direction: Vector3, speed: float, delta: float) -> void:
	look_at(global_position + direction, Vector3.UP)
	velocity = direction * speed
	move_and_slide()
	gait += delta * 11.0
	left_leg.rotation.x = sin(gait) * 0.45
	right_leg.rotation.x = -left_leg.rotation.x

func stop_walk() -> void:
	left_leg.rotation.x = 0.0
	right_leg.rotation.x = 0.0
	velocity = Vector3.ZERO

func attack() -> void:
	if swing and swing.is_valid():
		swing.kill()
	var limb := left_arm if left_arm.visible else (right_arm if right_arm.visible else torso)
	var rest: Vector3 = rest_positions[limb]
	swing = create_tween()
	swing.tween_property(limb, "position", rest + Vector3(0, 0.06, -0.68), 0.09)
	swing.tween_property(limb, "position", rest, 0.24)

func _detach(mesh: MeshInstance3D, side: float) -> void:
	if not mesh.visible:
		return
	mesh.hide()
	var part := RigidBody3D.new()
	part.collision_layer = 4
	part.collision_mask = 1
	part.mass = 1.5
	add_child(part)
	part.top_level = true
	part.global_transform = mesh.global_transform
	var model := MeshInstance3D.new()
	model.mesh = mesh.mesh
	model.material_override = armor
	part.add_child(model)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.mesh.get_aabb().size
	collider.shape = shape
	part.add_child(collider)
	part.apply_central_impulse(global_basis * Vector3(side * 3.8, 3.4, 1.0))
	part.apply_torque_impulse(Vector3(1.3, side * 2.1, 0.7))
	debris.append(part)
