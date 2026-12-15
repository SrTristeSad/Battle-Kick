class_name AbilityFx
extends Node3D
## Compact, pooled ability indicators. Presentation only; no physics or lights.

var kind := C.POWER_STRENGTH
var compact := false
var elapsed := 0.0
var halo: MeshInstance3D
var accents: Array[MeshInstance3D] = []


func build(power: int, street: bool, quality: int = MatchFx.FULL) -> void:
	kind = clampi(power, 0, C.POWER_NAMES.size() - 1)
	compact = street
	var color := Looks.power_color(kind)
	halo = _piece(Looks.torus(0.51, 0.57, 24, 5), Color(color, 0.75))
	halo.position.y = 0.035
	halo.scale.y = 0.12
	# Keep a readable halo in every quality setting. Strength has
	# faceted shards, speed elongated streaks, fire tapering embers.
	var detail: Mesh = Looks.cone(0.0, 0.45, 1.0, 5) if kind == C.POWER_STRENGTH or kind == C.POWER_FIRE else Looks.sphere(0.5, 1.0, 7, 3)
	var count := 0 if quality == MatchFx.MINIMAL else (2 if quality == MatchFx.REDUCED else (4 if compact else 6))
	for i in count:
		var tint := color.lerp(Color.WHITE, 0.22 if i % 2 == 0 else 0.0)
		accents.append(_piece(detail, Color(tint, 0.80)))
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
				part.position = Vector3(cos(angle) * 0.65, 0.23 + 0.18 * sin(angle + elapsed * 3.0), sin(angle) * 0.65) * size
				part.rotation = Vector3(0, -angle, 0.32)
				part.scale = Vector3(0.13, 0.40, 0.13) * size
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
				var rise := fposmod(elapsed * 1.6 + float(i) / float(accents.size()), 1.0)
				part.position = Vector3(cos(angle) * 0.27, 0.15 + rise * 0.48, 0.52 + sin(angle) * 0.10) * size
				part.rotation = Vector3(0.14, 0, sin(angle) * 0.25)
				part.scale = Vector3(0.13, 0.30, 0.13) * size * lerpf(1.0, 0.30, rise)
