class_name BallView
extends Node3D
## The ball mesh (procedural panel texture) and a soft shadow blob that helps read its height.

var mesh: MeshInstance3D
var blob: MeshInstance3D
var locator: MeshInstance3D
var _motion_pos := Vector3.ZERO
var _motion_valid := false
var ball_material: StandardMaterial3D
const TRAIL_COUNT := 8
const TRAIL_STEP := 1.0 / 35.0
var trail: Array[MeshInstance3D] = []
var fire_history: Array[Vector3] = []
var fire_elapsed := 0.0
var fire_last := Vector3.ZERO
var fire_enabled := false
var trail_limit := TRAIL_COUNT
static var _shadow_mesh: QuadMesh
static var _shadow_material: StandardMaterial3D


func build(field: int = C.FIELD_COURT, quality: int = MatchFx.FULL) -> void:
	trail_limit = MatchFx.trail_budget(quality)
	mesh = MeshInstance3D.new()
	mesh.mesh = FootballArt.mesh_for(field)
	# Visual size only; simulation retains C.BALL_R.
	mesh.scale = Vector3.ONE * 1.18
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.62
	m.metallic_specular = 0.36
	mesh.material_override = m
	ball_material = m
	ball_material.emission = Color("ff9a42")
	# Preserve the original ball panels; the trail supplies most of the
	# fire color rather than flattening the ball into an orange light.
	ball_material.emission_energy_multiplier = 0.75
	add_child(mesh)
	blob = MeshInstance3D.new()
	_prepare_shadow()
	blob.mesh = _shadow_mesh
	blob.material_override = _shadow_material
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	locator = MeshInstance3D.new()
	locator.mesh = Looks.torus(0.24, 0.34, 20, 5)
	locator.scale = Vector3(1, 0.08, 1)
	locator.material_override = Looks.unshaded(Color("fff1b2"))
	locator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(locator)
	_build_fire_trail()


static func _prepare_shadow() -> void:
	if _shadow_mesh != null and _shadow_material != null:
		return
	_shadow_mesh = QuadMesh.new()
	_shadow_mesh.size = Vector2(0.5, 0.5)
	_shadow_mesh.orientation = PlaneMesh.FACE_Y
	var bimg := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			bimg.set_pixel(x, y, Color(0, 0, 0, clampf(1.0 - d, 0.0, 1.0) * 0.55))
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.albedo_texture = ImageTexture.create_from_image(bimg)
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_fire_trail() -> void:
	var shape := Looks.sphere(0.5, 1.0, 8, 4)
	for i in trail_limit:
		var part := MeshInstance3D.new()
		part.mesh = shape
		var f := float(i) / float(maxi(1, trail_limit - 1))
		var color := Color("fff2c2").lerp(Color("f76024"), smoothstep(0.0, 1.0, f))
		color.a = lerpf(0.82, 0.12, f)
		part.material_override = Looks.unshaded(color)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
		add_child(part)
		trail.append(part)


func set_fire(enabled: bool, dt: float = 0.0) -> void:
	if ball_material == null:
		return
	if not enabled and not fire_enabled:
		return
	ball_material.emission_enabled = enabled
	if not enabled:
		fire_enabled = false
		fire_history.clear()
		fire_elapsed = 0.0
		for part in trail:
			part.hide()
		return
	var p := mesh.position
	if not fire_enabled or fire_last.distance_to(p) > 3.0:
		# Never draw between a previous shot, replay or teleport and the current ball.
		fire_history.clear()
		fire_elapsed = 0.0
		fire_last = p
		fire_enabled = true
		for part in trail:
			part.hide()
		return
	var step := clampf(dt, 0.0, 0.1)
	if step > 0.0:
		var remaining := step
		var offset := 0.0
		while fire_elapsed + remaining >= TRAIL_STEP:
			var until_sample := TRAIL_STEP - fire_elapsed
			offset += until_sample
			remaining -= until_sample
			fire_history.push_front(fire_last.lerp(p, clampf(offset / step, 0.0, 1.0)))
			if fire_history.size() > trail_limit:
				fire_history.pop_back()
			fire_elapsed = 0.0
		fire_elapsed += remaining
	fire_last = p
	var from := p
	for i in trail.size():
		var part := trail[i]
		if i >= fire_history.size():
			part.hide()
			continue
		var to := fire_history[i]
		var delta := from - to
		var distance := delta.length()
		if distance < 0.025:
			part.hide()
			from = to
			continue
		var width := lerpf(0.19, 0.045, float(i) / float(maxi(1, trail_limit - 1)))
		part.position = (from + to) * 0.5
		part.quaternion = Quaternion(Vector3.UP, delta / distance)
		part.scale = Vector3(width, distance + width * 0.75, width)
		part.show()
		from = to


func reset_motion() -> void:
	_motion_valid = false


func show_at(p: Vector3, _vel: Vector3, dt: float, held: bool = false) -> void:
	if _motion_valid:
		var turn := KickPresentation.ball_rotation(_motion_pos, p, dt, held)
		if not turn.is_equal_approx(Quaternion.IDENTITY):
			mesh.quaternion = (turn * mesh.quaternion).normalized()
	_motion_pos = p
	_motion_valid = true
	mesh.position = p
	blob.position = Vector3(p.x, 0.012, p.z)
	locator.position = Vector3(p.x, 0.025, p.z)
	var s := clampf(1.0 - (p.y - C.BALL_R) / 6.0, 0.35, 1.0)
	blob.scale = Vector3(s, 1, s)
