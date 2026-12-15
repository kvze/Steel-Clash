extends RefCounted

const Geometry = preload("res://scripts/FabricationMesh.gd")
const AXLE := Vector3(0, 0, PI / 2.0)
const LENS := Vector3(PI / 2.0, 0, 0)
const ARMOR_SHADER = preload("res://assets/robot_armor.gdshader")

var frame := metal(Color("#2e3842"), 0.55, 0.42)
var steel := metal(Color("#a3b2bb"), 0.74, 0.29)
var seal := metal(Color("#141921"), 0.16, 0.70)
var marking := metal(Color("#e1e4dc"), 0.18, 0.48)
var lens: StandardMaterial3D

func _init(light_color: Color) -> void:
	lens = metal(light_color, 0.18, 0.28)
	lens.emission_enabled = true
	lens.emission = light_color
	lens.emission_energy_multiplier = 1.6

static func metal(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material

static func armor(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ARMOR_SHADER
	material.set_shader_parameter("paint", color)
	return material

func torso(parent: Node3D, paint: Material, player := false) -> Node3D:
	var mount := _mount(parent)
	if player:
		mount.scale = Vector3(0.78, 0.83, 0.88)
	var g := Geometry.new()
	g.box(frame, Vector3(0, 0.03, 0), Vector3(1.34, 0.92, 0.65), 0.09, Vector3.ZERO, 0.67)
	g.box(seal, Vector3(0, -0.39, 0.02), Vector3(0.62, 0.46, 0.45), 0.05)
	g.box(frame, Vector3(0, -0.49, 0.04), Vector3(0.94, 0.32, 0.54), 0.06, Vector3.ZERO, 1.08)
	g.drum(steel, Vector3(0, 0.59, 0), 0.245, 0.16)
	g.drum(frame, Vector3(0, 0.68, 0), 0.157, 0.38)
	for index in range(3):
		g.drum(seal, Vector3(0, 0.67 + index * 0.053, 0), 0.175, 0.020)
	for side in [-1, 1]:
		var x := float(side)
		g.drum(frame, Vector3(x * 0.68, 0.33, 0), 0.215, 0.48, AXLE)
		g.drum(steel, Vector3(x * 0.85, 0.33, 0), 0.16, 0.08, AXLE)
		g.box(paint, Vector3(x * 0.46, 0.22, -0.29), Vector3(0.45, 0.49, 0.23),
			0.04, Vector3(-0.15, x * 0.25, -x * 0.21), 0.64)
		g.box(paint, Vector3(x * 0.42, 0.18, 0.37), Vector3(0.42, 0.65, 0.26),
			0.055, Vector3(0.13, -x * 0.12, x * 0.16), 0.76)
		g.rod(frame, Vector3(x * 0.47, 0.09, 0.17), Vector3(x * 0.30, -0.50, 0.24), 0.084)
		g.rod(steel, Vector3(x * 0.38, -0.24, 0.21), Vector3(x * 0.30, -0.50, 0.24), 0.048)
		for index in range(4):
			var y := 0.26 - index * 0.10
			g.box(seal, Vector3(x * 0.42, y, 0.49), Vector3(0.266, 0.058, 0.038), 0.009)
			g.box(steel, Vector3(x * 0.42, y - 0.017, 0.512), Vector3(0.21, 0.013, 0.019), 0.003)
		g.box(marking, Vector3(x * 0.59, 0.31, 0.48), Vector3(0.038, 0.16, 0.012),
			0.002, Vector3(0, 0, x * 0.17))
	for index in range(3):
		g.box(steel, Vector3(0, -0.16 - index * 0.08, -0.29), Vector3(0.45, 0.038, 0.085), 0.008)
	g.box(seal, Vector3(0, 0.1, 0.45), Vector3(0.35, 0.76, 0.20), 0.035)
	g.box(steel, Vector3(0, 0.20, 0.555), Vector3(0.17, 0.46, 0.052), 0.018)
	for index in range(4):
		g.box(lens, Vector3(0, 0.33 - index * 0.095, 0.59), Vector3(0.10, 0.03, 0.025), 0.004)
	g.build(mount, "Powertrain")
	return mount

func chest(parent: Node3D, paint: Material) -> Node3D:
	var mount := _mount(parent)
	var g := Geometry.new()
	g.box(seal, Vector3(0, 0.01, -0.005), Vector3(1.02, 0.54, 0.14), 0.038, Vector3.ZERO, 0.65)
	g.box(paint, Vector3(0, 0.03, -0.081), Vector3(0.99, 0.47, 0.124), 0.043, Vector3.ZERO, 0.64)
	g.drum(frame, Vector3(0, 0.047, -0.145), 0.185, 0.073, LENS, 12)
	g.drum(steel, Vector3(0, 0.047, -0.195), 0.148, 0.036, LENS, 12)
	g.drum(seal, Vector3(0, 0.047, -0.216), 0.118, 0.032, LENS)
	g.drum(lens, Vector3(0, 0.047, -0.238), 0.088, 0.024, LENS)
	for side in [-1, 1]:
		g.drum(steel, Vector3(side * 0.325, 0.127, -0.15), 0.036, 0.026, LENS, 6)
		for i in range(3):
			g.box(seal, Vector3(side * (0.214 + i * 0.042), -0.054, -0.147),
				Vector3(0.016, 0.081, 0.018), 0.003, Vector3(0, 0, -side * 0.33))
	g.build(mount, "ReactorShield")
	return mount

func head(parent: Node3D, paint: Material, profile := 1) -> Node3D:
	var mount := _mount(parent)
	mount.scale.x = [0.86, 1.0, 1.08][profile]
	var g := Geometry.new()
	g.box(frame, Vector3(0, -0.042, 0.024), Vector3(0.64, 0.37, 0.55), 0.06, Vector3.ZERO, 0.76)
	g.box(paint, Vector3(0, 0.135, 0.03), Vector3(0.70, 0.22, 0.66), 0.053,
		Vector3(-0.18, 0, 0), 1.07)
	g.box(seal, Vector3(0, 0.010, -0.328), Vector3(0.57, 0.16, 0.15), 0.024)
	g.box(steel, Vector3(0, -0.122, -0.295), Vector3(0.39, 0.18, 0.17), 0.031, Vector3.ZERO, 0.67)
	for side in [-1, 1]:
		g.box(lens, Vector3(side * 0.131, 0.027, -0.426), Vector3(0.219, 0.057, 0.028),
			0.009, Vector3(0, 0, side * 0.12))
		g.box(paint, Vector3(side * 0.252, -0.072, -0.284), Vector3(0.145, 0.23, 0.20),
			0.025, Vector3(0.15, 0, side * 0.27))
		g.drum(seal, Vector3(side * 0.312, -0.01, 0.032), 0.124, 0.12, AXLE)
		g.drum(steel, Vector3(side * 0.367, -0.01, 0.032), 0.092, 0.05, AXLE, 12)
		g.drum(lens, Vector3(side * 0.394, -0.01, 0.032), 0.028, 0.017, AXLE)
		g.box(lens, Vector3(side * 0.125, -0.012, 0.307), Vector3(0.046, 0.074, 0.023), 0.006)
	if profile == 0:
		g.rod(steel, Vector3(-0.24, 0.20, 0.22), Vector3(-0.29, 0.45, 0.25), 0.018)
		g.rod(lens, Vector3(-0.29, 0.45, 0.25), Vector3(-0.30, 0.49, 0.25), 0.021)
	g.build(mount, "SensorHelmet")
	return mount

func arm(parent: Node3D, paint: Material, side: float, profile := 1, player := false) -> Node3D:
	var mount := _mount(parent)
	if player:
		mount.scale = Vector3(0.82, 0.87, 0.84)
	var shoulder := _joint(mount, "Shoulder", Vector3(0, 0.39, 0))
	var elbow := _joint(shoulder, "Elbow", Vector3(0, -0.46, 0))
	var bulk: float = [0.86, 1.0, 1.17][profile]
	var g := Geometry.new()
	g.drum(seal, Vector3.ZERO, 0.18, 0.39, AXLE)
	g.box(paint, Vector3(side * 0.035, -0.02, 0), Vector3(0.48 * bulk, 0.34, 0.54 * bulk),
		0.067, Vector3(0.13, 0, side * 0.21), 0.79)
	g.drum(steel, Vector3(side * 0.222 * bulk, -0.06, 0), 0.12, 0.075, AXLE, 12)
	g.drum(frame, Vector3(side * 0.265 * bulk, -0.06, 0), 0.076, 0.042, AXLE, 12)
	g.box(frame, Vector3(0, -0.288, 0.025), Vector3(0.27, 0.31, 0.29), 0.043)
	g.rod(steel, Vector3(side * 0.128, -0.17, 0.10), Vector3(side * 0.165, -0.45, 0.09), 0.041)
	for index in range(3 if profile == 2 else 2):
		g.box(marking, Vector3(side * (0.10 - index * 0.068), 0.02, 0.258 * bulk + 0.014),
			Vector3(0.035, 0.130, 0.022), 0.004, Vector3(0, 0, -0.39))
	if profile == 2:
		g.box(frame, Vector3(side * 0.06, 0.17, 0), Vector3(0.53, 0.165, 0.56),
			0.04, Vector3(0.10, 0, side * 0.18))
		g.box(paint, Vector3(side * 0.07, 0.237, 0), Vector3(0.52, 0.124, 0.54),
			0.035, Vector3(0.10, 0, side * 0.18))
	if profile == 0:
		g.box(lens, Vector3(side * 0.10, 0.165, 0.10), Vector3(0.16, 0.034, 0.12), 0.006)
	g.build(shoulder, "ShoulderArmor")
	g = Geometry.new()
	g.drum(steel, Vector3.ZERO, 0.121, 0.35, AXLE, 12)
	g.drum(seal, Vector3(side * 0.167, 0, 0), 0.077, 0.047, AXLE)
	g.box(frame, Vector3(0, -0.205, 0.02), Vector3(0.422 * bulk, 0.398, 0.47 * bulk), 0.061)
	g.box(paint, Vector3(0, -0.206, -0.128), Vector3(0.423 * bulk, 0.37, 0.34 * bulk),
		0.062, Vector3(-0.12, 0, 0), 1.15)
	g.box(lens, Vector3(0, -0.17, 0.26 * bulk), Vector3(0.21, 0.034, 0.023), 0.006)
	_fist(g, Vector3(0, -0.51, 0.01), paint)
	g.build(elbow, "Gauntlet")
	return mount

func leg(parent: Node3D, paint: Material, side: float, profile := 1, player := false) -> Node3D:
	var mount := _mount(parent)
	if player:
		mount.scale.x = 0.84
	mount.scale.x *= [0.87, 1.0, 1.13][profile]
	var hip := _joint(mount, "Hip", Vector3(0, 0.39, 0))
	var knee := _joint(hip, "Knee", Vector3(0, -0.39, 0))
	var g := Geometry.new()
	g.drum(seal, Vector3.ZERO, 0.135, 0.36, AXLE)
	g.box(frame, Vector3(0, -0.15, 0.02), Vector3(0.37, 0.37, 0.35), 0.045)
	g.box(paint, Vector3(0, -0.15, -0.15), Vector3(0.37, 0.30, 0.15),
		0.035, Vector3(0.10, 0, 0), 0.83)
	g.rod(steel, Vector3(side * 0.15, -0.03, 0.105), Vector3(side * 0.158, -0.36, 0.13), 0.04)
	g.build(hip, "Thigh")
	g = Geometry.new()
	g.drum(steel, Vector3.ZERO, 0.112, 0.388, AXLE)
	g.drum(frame, Vector3(side * 0.195, 0, 0), 0.078, 0.046, AXLE, 12)
	g.box(paint, Vector3(0, -0.15, -0.096), Vector3(0.41, 0.325, 0.38), 0.053,
		Vector3(-0.14, 0, 0), 1.10)
	g.box(frame, Vector3(0, -0.20, 0.14), Vector3(0.31, 0.24, 0.16), 0.034)
	g.box(lens, Vector3(0, -0.147, 0.229), Vector3(0.13, 0.031, 0.026), 0.006)
	_boot(g, Vector3(0, -0.365, -0.091), paint)
	g.build(knee, "ShinAndBoot")
	return mount

func view_fist(parent: Node3D, paint: Material) -> void:
	var g := Geometry.new()
	_fist(g, Vector3.ZERO, paint)
	g.box(paint, Vector3(0, 0.025, 0.26), Vector3(0.34, 0.23, 0.44), 0.043,
		Vector3(0.24, 0, 0), 0.94)
	g.box(lens, Vector3(0, 0.15, 0.29), Vector3(0.18, 0.019, 0.045), 0.004)
	g.build(parent, "ViewGauntlet").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func view_boot(parent: Node3D, paint: Material) -> void:
	var g := Geometry.new()
	_boot(g, Vector3.ZERO, paint)
	g.build(parent, "ViewBoot").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _fist(g: Geometry, at: Vector3, paint: Material) -> void:
	g.box(seal, at, Vector3(0.31, 0.225, 0.305), 0.039)
	g.box(paint, at + Vector3(0, 0.039, -0.024), Vector3(0.34, 0.14, 0.296), 0.029)
	for index in range(4):
		g.box(steel, at + Vector3(-0.113 + 0.075 * index, -0.025, -0.154),
			Vector3(0.062, 0.122, 0.093), 0.016)

func _boot(g: Geometry, at: Vector3, paint: Material) -> void:
	g.box(seal, at - Vector3(0, 0.055, 0.032), Vector3(0.46, 0.083, 0.59), 0.017)
	g.box(paint, at + Vector3(0, 0.028, -0.061), Vector3(0.437, 0.147, 0.55),
		0.03, Vector3(0.15, 0, 0), 1.12)
	g.box(steel, at + Vector3(0, -0.017, -0.294), Vector3(0.315, 0.065, 0.080), 0.012)
	for z in [-0.19, 0.0, 0.19]:
		g.box(frame, at + Vector3(0, -0.097, z), Vector3(0.42, 0.025, 0.085), 0.005)

func _mount(parent: Node3D) -> Node3D:
	return _joint(parent, "FabricatedModel", Vector3.ZERO)

func _joint(parent: Node3D, joint_name: String, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.name = joint_name
	joint.position = at
	parent.add_child(joint)
	return joint
