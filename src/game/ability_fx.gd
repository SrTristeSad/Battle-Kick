class_name AbilityFx
extends Node3D
## Compact, pooled ability indicators. Presentation only; no physics or lights.

var kind := C.POWER_STRENGTH
var compact := false
var elapsed := 0.0
var halo: MeshInstance3D
var accents: Array[MeshInstance3D] = []


func build(power: int, street: bool) -> void:
	kind = clampi(power, 0, C.POWER_NAMES.size() - 1)
	compact = street
	var color := Looks.power_color(kind)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.51
	ring_mesh.outer_radius = 0.57
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 5
	halo = _piece(ring_mesh, Color(color, 0.75))
	halo.position.y = 0.035
	halo.scale.y = 0.12
	var detail := SphereMesh.new()
	detail.radius = 0.5
	detail.height = 1.0
	detail.radial_segments = 8
	detail.rings = 4
	for i in (3 if compact else 5):
		accents.append(_piece(detail, Color(color, 0.82)))
	hide()


func _piece(mesh: Mesh, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = Looks.unshaded(color)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func present(active: bool, speed: float, dt: float) -> void:
	if not active:
		if visible:
			elapsed = 0.0
			hide()
		return
	if not visible:
		show()
	elapsed += clampf(dt, 0.0, 0.1)
	var size := 0.83 if compact else 1.0
	var pulse := 1.0 + 0.12 * sin(elapsed * 8.0)
	halo.scale = Vector3(pulse * size, 0.12, pulse * size)
	match kind:
		C.POWER_STRENGTH:
			for i in accents.size():
				var angle := TAU * float(i) / float(accents.size()) + elapsed * 1.5
				var part := accents[i]
				part.show()
				part.position = Vector3(cos(angle) * 0.64, 0.22 + 0.14 * sin(angle + elapsed * 3.0), sin(angle) * 0.64) * size
				part.rotation = Vector3(0, -angle, 0.25)
				part.scale = Vector3(0.10, 0.34, 0.10) * size
		C.POWER_SPEED:
			for i in accents.size():
				var part := accents[i]
				part.visible = speed > 1.2
				var phase := fposmod(elapsed * 2.8 + float(i) * 0.24, 1.0)
				var offset := (float(i) - float(accents.size() - 1) * 0.5) * 0.23
				part.position = Vector3(offset, 0.18 + float(i % 2) * 0.13, -0.35 - phase * 0.95) * size
				part.rotation = Vector3(PI * 0.5, 0, 0)
				part.scale = Vector3(0.075, (0.34 + clampf(speed / 8.0, 0.0, 1.0) * 0.5) * (1.0 - phase * 0.45), 0.075) * size
		C.POWER_FIRE:
			for i in accents.size():
				var part := accents[i]
				var angle := elapsed * 5.0 + TAU * float(i) / float(accents.size())
				part.show()
				part.position = Vector3(cos(angle) * 0.24, 0.30 + sin(angle) * 0.16, 0.55) * size
				part.rotation = Vector3(0, 0, angle)
				part.scale = Vector3(0.09, 0.24, 0.09) * size
