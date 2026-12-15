extends StaticBody3D

const Geometry = preload("res://scripts/FabricationMesh.gd")
const RobotVisual = preload("res://scripts/RobotVisual.gd")

enum Kind { HANGING, SPRING, ARMORED }

@export var kind: Kind
@export var title: String
@onready var model: Node3D = $Model
@onready var label: Label3D = $Label

var hits := 0
var reaction: Tween

func _ready() -> void:
	_build_hardware()
	reset()

func _build_hardware() -> void:
	var bag := model.get_node("Bag") as MeshInstance3D
	var padding := RobotVisual.armor([Color("#2a5961"), Color("#354c68"), Color("#80613d")][kind])
	var frame := RobotVisual.metal(Color("#303a43"), 0.41, 0.59)
	var silver := RobotVisual.metal(Color("#8f9da4"), 0.68, 0.37)
	var trim := RobotVisual.metal(Color("#bea169") if kind == Kind.ARMORED else Color("#81adb6"), 0.38, 0.54)
	bag.material_override = padding
	var g := Geometry.new()
	var center := bag.position
	var radius: float = [0.48, 0.56, 0.65][kind]
	for index in range(3):
		var band := model.get_node("Band%d" % index) as MeshInstance3D
		band.material_override = frame
		band.scale.y *= 0.68
	for index in range(8):
		var angle := index * TAU / 8.0
		var forward := Vector3.BACK.rotated(Vector3.UP, angle)
		var orientation := Vector3(0, angle, 0)
		if kind == Kind.ARMORED:
			g.box(padding, center + forward * radius, Vector3(0.39, 1.13, 0.133),
				0.035, orientation, 0.80)
		else:
			g.box(frame, center + forward * (radius - 0.026), Vector3(0.085, 1.24, 0.068),
				0.012, orientation)
		for y in [-0.48, 0.48]:
			g.box(silver, center + forward * (radius + 0.038) + Vector3.UP * y,
				Vector3(0.070, 0.074, 0.041), 0.009, orientation)
	g.drum(frame, center + Vector3.UP * 0.79, radius * 0.73, 0.17, Vector3.ZERO, 24)
	g.drum(silver, center + Vector3.UP * 0.895, radius * 0.35, 0.06, Vector3.ZERO, 16)
	if kind == Kind.HANGING:
		for side in [-1, 1]:
			g.rod(silver, Vector3(-side * 0.23, -0.48, 0), Vector3(0, 0.05, 0), 0.032)
		g.drum(frame, Vector3(0, 0.06, 0), 0.13, 0.21, Vector3(0, 0, PI / 2.0))
	else:
		g.drum(silver, Vector3(0, 0.15, 0), 0.153, 0.30)
		var coils := 5 if kind == Kind.SPRING else 2
		for i in range(coils):
			g.drum(frame, Vector3(0, 0.045 + i * 0.06, 0), 0.25, 0.037)
	g.drum(frame, center + Vector3.BACK * (radius + 0.057), 0.263, 0.11, Vector3(PI / 2.0, 0, 0))
	g.drum(trim, center + Vector3.BACK * (radius + 0.122), 0.207, 0.044, Vector3(PI / 2.0, 0, 0))
	g.drum(frame, center + Vector3.BACK * (radius + 0.15), 0.168, 0.029, Vector3(PI / 2.0, 0, 0))
	g.box(trim, center + Vector3.BACK * (radius + 0.171), Vector3(0.14, 0.043, 0.024), 0.008)
	g.box(trim, center + Vector3.BACK * (radius + 0.171), Vector3(0.043, 0.14, 0.024), 0.008)
	g.build(model, "TargetHardware")

func reset() -> void:
	if reaction and reaction.is_valid():
		reaction.kill()
	model.rotation = Vector3.ZERO
	model.scale = Vector3.ONE
	hits = 0
	label.text = title

func strike(damage: int, direction: Vector3) -> int:
	if reaction and reaction.is_valid():
		reaction.kill()
	hits += 1
	var force := float(damage) / 35.0
	var axis := Vector3.UP.cross(direction).normalized()
	reaction = create_tween().set_parallel(true)
	match kind:
		Kind.HANGING:
			reaction.tween_property(model, "rotation", axis * -0.65 * force, 0.11)
		Kind.SPRING:
			reaction.tween_property(model, "rotation", axis * 0.34 * force, 0.09)
			reaction.tween_property(model, "scale", Vector3(1.05, 0.89, 1.05), 0.09)
		Kind.ARMORED:
			damage = roundi(damage * 0.65)
			reaction.tween_property(model, "scale", Vector3(0.97, 1.0, 0.97), 0.06)
	reaction.chain().tween_property(model, "rotation", Vector3.ZERO, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	reaction.parallel().tween_property(model, "scale", Vector3.ONE, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	label.text = "%s\nУдары: %d" % [title, hits]
	return damage
