extends StaticBody3D

enum Kind { HANGING, SPRING, ARMORED }

@export var kind: Kind
@export var title: String
@onready var model: Node3D = $Model
@onready var label: Label3D = $Label

var hits := 0
var reaction: Tween

func _ready() -> void:
	reset()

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
