class_name BallView
extends Node3D
## The ball mesh (procedural panel texture) and a soft shadow blob that helps read its height.

var mesh: MeshInstance3D
var blob: MeshInstance3D
var locator: MeshInstance3D
var _axis := Vector3.RIGHT
var ball_material: StandardMaterial3D
const TRAIL_COUNT := 8
const TRAIL_STEP := 1.0 / 35.0
var trail: Array[MeshInstance3D] = []
var fire_history: Array[Vector3] = []
var fire_elapsed := 0.0
var fire_last := Vector3.ZERO
var fire_enabled := false


func build() -> void:
	mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = C.BALL_R
	sm.height = C.BALL_R * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mesh.mesh = sm
	# Visual size only; simulation retains C.BALL_R.
	mesh.scale = Vector3.ONE * 1.18
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color("f8fafc"))
	var spots := [Vector2(8, 8), Vector2(24, 16), Vector2(40, 8), Vector2(56, 16), Vector2(16, 26), Vector2(48, 26), Vector2(32, 4)]
	for s in spots:
		for y in range(-4, 5):
			for x in range(-4, 5):
				if x * x + y * y <= 14:
					img.set_pixel(clampi(int(s.x) + x, 0, 63), clampi(int(s.y) + y, 0, 31), Color("111827"))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.4
	mesh.material_override = m
	ball_material = m
	ball_material.emission = Color("ff650a")
	ball_material.emission_energy_multiplier = 1.6
	add_child(mesh)
	blob = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	q.orientation = PlaneMesh.FACE_Y
	blob.mesh = q
	var bimg := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			bimg.set_pixel(x, y, Color(0, 0, 0, clampf(1.0 - d, 0.0, 1.0) * 0.55))
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = ImageTexture.create_from_image(bimg)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob.material_override = bm
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)
	locator = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.24
	ring.outer_radius = 0.34
	ring.rings = 20
	ring.ring_segments = 5
	locator.mesh = ring
	locator.scale = Vector3(1, 0.08, 1)
	locator.material_override = Looks.unshaded(Color("fff1b2"))
	locator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(locator)
	_build_fire_trail()


func _build_fire_trail() -> void:
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = 8
	shape.rings = 4
	for i in TRAIL_COUNT:
		var part := MeshInstance3D.new()
		part.mesh = shape
		var f := float(i) / float(TRAIL_COUNT - 1)
		var color := Color("ffe39a").lerp(Color("ff5b1e"), f)
		color.a = lerpf(0.88, 0.16, f)
		part.material_override = Looks.unshaded(color)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.hide()
		add_child(part)
		trail.append(part)


func set_fire(enabled: bool, dt: float = 0.0) -> void:
	if ball_material == null:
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
			if fire_history.size() > TRAIL_COUNT:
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
		var width := lerpf(0.24, 0.055, float(i) / float(TRAIL_COUNT - 1))
		part.position = (from + to) * 0.5
		part.quaternion = Quaternion(Vector3.UP, delta / distance)
		part.scale = Vector3(width, distance + width * 0.75, width)
		part.show()
		from = to


func show_at(p: Vector3, vel: Vector3, dt: float) -> void:
	mesh.position = p
	var h := Vector3(vel.x, 0, vel.z)
	var sp := h.length()
	if sp > 0.05:
		_axis = Vector3.UP.cross(h / sp)
		mesh.rotate(_axis.normalized(), -sp * dt / C.BALL_R)
	blob.position = Vector3(p.x, 0.012, p.z)
	locator.position = Vector3(p.x, 0.025, p.z)
	var s := clampf(1.0 - (p.y - C.BALL_R) / 6.0, 0.35, 1.0)
	blob.scale = Vector3(s, 1, s)
