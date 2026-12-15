extends RefCounted

var surfaces: Dictionary[Material, SurfaceTool] = {}

func _surface(material: Material) -> SurfaceTool:
	if not surfaces.has(material):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(material)
		surfaces[material] = surface
	return surfaces[material]

func box(material: Material, at: Vector3, size: Vector3, bevel: float = 0.035,
		angles := Vector3.ZERO, taper := 1.0) -> void:
	var surface := _surface(material)
	var pose := Transform3D(Basis.from_euler(angles), at)
	var half := size * 0.5
	var corner := minf(half.x, half.z) * 0.45
	var edge := minf(bevel, minf(half.x, minf(half.y, half.z)) * 0.48)
	var rings: Array[PackedVector3Array] = [
		_octagon(half.x * taper - edge, -half.y, half.z - edge, corner),
		_octagon(half.x * taper, -half.y + edge, half.z, corner + edge * 0.35),
		_octagon(half.x, half.y - edge, half.z, corner + edge * 0.35),
		_octagon(half.x - edge, half.y, half.z - edge, corner),
	]
	for layer in range(3):
		for index in range(8):
			var next := (index + 1) % 8
			_quad(surface, pose, rings[layer][index], rings[layer + 1][index],
				rings[layer + 1][next], rings[layer][next])
	for index in range(1, 7):
		_triangle(surface, pose, rings[0][0], rings[0][index], rings[0][index + 1])
		_triangle(surface, pose, rings[3][0], rings[3][index + 1], rings[3][index])

func drum(material: Material, at: Vector3, radius: float, height: float,
		angles := Vector3.ZERO, sides := 16) -> void:
	var surface := _surface(material)
	var pose := Transform3D(Basis.from_euler(angles), at)
	var half := height * 0.5
	for index in range(sides):
		var a := TAU * float(index) / sides
		var b := TAU * float(index + 1) / sides
		var u := Vector3(cos(a), 0.0, sin(a))
		var v := Vector3(cos(b), 0.0, sin(b))
		var lo := Vector3.DOWN * half
		var hi := Vector3.UP * half
		_round_vertex(surface, pose, u * radius + lo, u)
		_round_vertex(surface, pose, v * radius + hi, v)
		_round_vertex(surface, pose, u * radius + hi, u)
		_round_vertex(surface, pose, u * radius + lo, u)
		_round_vertex(surface, pose, v * radius + lo, v)
		_round_vertex(surface, pose, v * radius + hi, v)
		_triangle(surface, pose, lo, u * radius + lo, v * radius + lo)
		_triangle(surface, pose, hi, v * radius + hi, u * radius + hi)

func _round_vertex(surface: SurfaceTool, pose: Transform3D, at: Vector3, normal: Vector3) -> void:
	surface.set_normal(pose.basis * normal)
	surface.set_uv(Vector2(at.x + at.z * 0.31, at.y + at.z * 0.37))
	surface.add_vertex(pose * at)

func rod(material: Material, a: Vector3, b: Vector3, radius: float, sides := 12) -> void:
	var axis := a.direction_to(b)
	var guide := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := guide.cross(axis).normalized()
	var pose := Basis(axis.cross(forward), axis, forward)
	drum(material, a.lerp(b, 0.5), radius, a.distance_to(b), pose.get_euler(), sides)

func build(parent: Node3D, node_name: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for material in surfaces:
		var surface := surfaces[material]
		surface.index()
		surface.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	parent.add_child(instance)
	return instance

func _octagon(x: float, y: float, z: float, cut: float) -> PackedVector3Array:
	var c := minf(cut, minf(x, z) * 0.86)
	return PackedVector3Array([
		Vector3(-x + c, y, -z), Vector3(x - c, y, -z), Vector3(x, y, -z + c),
		Vector3(x, y, z - c), Vector3(x - c, y, z), Vector3(-x + c, y, z),
		Vector3(-x, y, z - c), Vector3(-x, y, -z + c),
	])

func _quad(surface: SurfaceTool, pose: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(surface, pose, a, b, c)
	_triangle(surface, pose, a, c, d)

func _triangle(surface: SurfaceTool, pose: Transform3D, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := pose.basis * (c - b).cross(a - b).normalized()
	for vertex in [a, c, b]:
		surface.set_normal(normal)
		surface.set_uv(Vector2(vertex.x + vertex.z * 0.31, vertex.y + vertex.z * 0.37))
		surface.add_vertex(pose * vertex)
