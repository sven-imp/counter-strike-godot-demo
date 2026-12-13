extends RefCounted
## One-shot effects: grenade explosion (fireball, shockwave, sparks, smoke, dust, light, scorch) and shared flame textures.

const Util = preload("res://scripts/util.gd")

static var _flame_tex: Texture2D
static var _puff_tex: Texture2D


## Teardrop flame sprite (soft, bright core). Generated once, no asset file needed.
static func flame_tex() -> Texture2D:
	if _flame_tex == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var u := (float(x) + 0.5) / n * 2.0 - 1.0          # -1..1
				var v := 1.0 - (float(y) + 0.5) / n                 # 0 bottom .. 1 top
				var w := (1.0 - pow(v, 1.4)) * 0.62 + 0.05          # tapers toward the tip
				var d := absf(u) / maxf(w, 0.001)
				var a := clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a) * clampf(1.0 - pow(v, 3.0) * 0.9, 0.0, 1.0)
				a *= clampf(v * 10.0, 0.0, 1.0)                     # soft bottom edge
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_flame_tex = ImageTexture.create_from_image(img)
	return _flame_tex


## Soft round puff for smoke / dust.
static func puff_tex() -> Texture2D:
	if _puff_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_puff_tex = t
	return _puff_tex


## Billboard particle material (vertex colour drives tint + fade).
static func particle_mat(tex: Texture2D, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	m.disable_receive_shadows = true
	return m


static func ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	return g


static func curve(pts: Array) -> Curve:
	var c := Curve.new()
	for p in pts:
		c.add_point(p)
	return c


## Sprite particle emitter (billboards). `grow`: scale curve end value.
static func sprites(tex: Texture2D, additive: bool, amount: int, life: float, size: float, colors: Gradient,
		vel_min: float, vel_max: float, dir: Vector3, spread: float, accel: Vector3, scale_curve: Curve = null) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.gravity = accel
	p.color_ramp = colors
	p.angle_min = -180.0
	p.angle_max = 180.0
	if scale_curve != null:
		p.scale_amount_curve = scale_curve
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = particle_mat(tex, additive)
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.fixed_fps = 30
	p.visibility_range_end = 70.0
	return p


static func _oneshot(p: CPUParticles3D, pos: Vector3, life: float) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	Util.world.add_child(p)
	p.global_position = pos
	p.emitting = true
	Util.world.get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)


static func _glow_sphere(pos: Vector3, col: Color, r0: float, r1: float, dur: float, delay_fade: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.material = m
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * r0
	Util.world.add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * r1, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, dur).set_delay(delay_fade).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


static func explosion(pos: Vector3, radius: float) -> void:
	if Util.world == null:
		return
	var up := Vector3.UP
	# ---- fireball: hot white-yellow core + orange shell, expanding fast then fading
	_glow_sphere(pos + up * 0.5, Color(1.0, 0.85, 0.45, 0.95), 0.25, radius * 0.38, 0.28, 0.06)
	_glow_sphere(pos + up * 0.6, Color(1.0, 0.38, 0.06, 0.6), 0.3, radius * 0.55, 0.50, 0.12)
	# ---- ground shockwave ring + dome of compressed air
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.93
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rm.albedo_color = Color(1.0, 0.82, 0.6, 0.55)
	tm.material = rm
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale = Vector3(0.4, 0.5, 0.4)
	Util.world.add_child(ring)
	ring.global_position = pos + up * 0.12
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(radius * 1.25, 0.8, radius * 1.25), 0.38).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(rm, "albedo_color:a", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)
	_glow_sphere(pos + up * 0.3, Color(1.0, 0.9, 0.75, 0.10), 0.4, radius * 1.1, 0.22)
	# ---- flame tongues (additive sprites)
	var flames := sprites(flame_tex(), true, 26, 0.7, 1.9,
		ramp([Color(1, 0.95, 0.7, 1), Color(1, 0.55, 0.12, 0.9), Color(0.7, 0.1, 0.02, 0.0)], [0.0, 0.35, 1.0]),
		3.0, 7.5, up, 70.0, Vector3(0, 2.5, 0), curve([Vector2(0, 0.5), Vector2(0.25, 1.0), Vector2(1, 0.25)]))
	_oneshot(flames, pos + up * 0.2, 0.8)
	# ---- sparks and glowing shrapnel
	var sparks := CPUParticles3D.new()
	sparks.amount = 70
	sparks.lifetime = 1.0
	sparks.direction = up
	sparks.spread = 90.0
	sparks.initial_velocity_min = 7.0
	sparks.initial_velocity_max = 20.0
	sparks.gravity = Vector3(0, -12, 0)
	sparks.color_ramp = ramp([Color(1, 0.95, 0.6, 1), Color(1, 0.5, 0.1, 1), Color(0.5, 0.1, 0.0, 0)], [0.0, 0.4, 1.0])
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.056
	sm.radial_segments = 4
	sm.rings = 2
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.vertex_color_use_as_albedo = true
	sm.material = smat
	sparks.mesh = sm
	_oneshot(sparks, pos + up * 0.25, 1.0)
	# ---- debris chunks that fall back down
	Util.burst(pos + up * 0.2, up, Color(0.22, 0.2, 0.18), 22, 11.0, 1.3, 0.05, -14.0, 80.0, false)
	# ---- billowing black/grey smoke column + low dust ring
	var smoke := sprites(puff_tex(), false, 22, 2.6, 2.6,
		ramp([Color(0.05, 0.05, 0.05, 0.0), Color(0.09, 0.08, 0.07, 0.85), Color(0.28, 0.27, 0.26, 0.0)], [0.0, 0.18, 1.0]),
		1.0, 4.0, up, 40.0, Vector3(0, 1.1, 0), curve([Vector2(0, 0.35), Vector2(1, 1.6)]))
	_oneshot(smoke, pos + up * 0.5, 2.7)
	var dust := sprites(puff_tex(), false, 28, 1.6, 2.2,
		ramp([Color(0.7, 0.63, 0.52, 0.0), Color(0.7, 0.63, 0.52, 0.6), Color(0.6, 0.55, 0.48, 0.0)], [0.0, 0.2, 1.0]),
		4.0, 9.0, up, 88.0, Vector3(0, -1.0, 0), curve([Vector2(0, 0.3), Vector2(1, 1.4)]))
	_oneshot(dust, pos + up * 0.15, 1.7)
	# ---- big white-hot flash sprite, secondary fireball pops and a lingering smoke cloud (CS2 HE look)
	var flash := sprites(flame_tex(), true, 1, 0.16, radius * 1.6,
		ramp([Color(1, 1, 0.9, 1), Color(1, 0.8, 0.4, 0.8), Color(1, 0.5, 0.1, 0)], [0.0, 0.4, 1.0]),
		0.0, 0.01, up, 1.0, Vector3.ZERO, curve([Vector2(0, 0.6), Vector2(1, 1.3)]))
	_oneshot(flash, pos + up * 0.9, 0.2)
	for i in 3:
		var off := Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1)) * radius * 0.18
		Util.world.get_tree().create_timer(0.06 + 0.07 * i).timeout.connect(func():
			_glow_sphere(pos + off, Color(1.0, 0.5, 0.1, 0.5), 0.3, radius * 0.3, 0.3, 0.05))
	var cloud := sprites(puff_tex(), false, 16, 5.5, 3.6,
		ramp([Color(0.1, 0.1, 0.1, 0.0), Color(0.16, 0.15, 0.14, 0.7), Color(0.35, 0.34, 0.33, 0.0)], [0.0, 0.15, 1.0]),
		0.8, 2.6, up, 55.0, Vector3(0, 0.5, 0), curve([Vector2(0, 0.4), Vector2(1, 1.9)]))
	_oneshot(cloud, pos + up * 0.6, 5.6)
	var embers := sprites(flame_tex(), true, 30, 2.6, 0.12,
		ramp([Color(1, 0.8, 0.35, 1), Color(1, 0.4, 0.08, 0.9), Color(0.4, 0.05, 0.0, 0)], [0.0, 0.5, 1.0]),
		2.0, 7.0, up, 80.0, Vector3(0, -2.0, 0), curve([Vector2(0, 1.0), Vector2(1, 0.2)]))
	_oneshot(embers, pos + up * 0.4, 2.7)
	if Util.weapon != null and Util.player != null:
		var pd: float = Util.player.global_position.distance_to(pos)
		if pd < radius * 2.2:
			Util.weapon.pulse_light(3.0 * (1.0 - pd / (radius * 2.2)))
	# ---- light: harsh flash, then orange afterglow
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.35)
	l.omni_range = radius * 2.4
	l.light_energy = 16.0
	Util.world.add_child(l)
	l.global_position = pos + up * 0.6
	var lt := l.create_tween()
	lt.tween_property(l, "light_energy", 5.0, 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	lt.tween_property(l, "light_energy", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lt.tween_callback(l.queue_free)
	# ---- scorch mark on whatever floor is below
	var space: PhysicsDirectSpaceState3D = Util.world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + up * 0.4, pos - up * 2.0, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		Util.decal(hit["position"], hit["normal"], radius * 0.85, Util.hole_tex(), 45.0, true)
	Util.play3d("explosion_debris", pos, -2.0, randf_range(0.9, 1.1), 40.0)


## Brief fireball for the molotov bottle bursting.
static func molotov_burst(pos: Vector3) -> void:
	if Util.world == null:
		return
	_glow_sphere(pos + Vector3.UP * 0.3, Color(1.0, 0.55, 0.12, 0.8), 0.2, 2.2, 0.35, 0.05)
	var flames := sprites(flame_tex(), true, 22, 0.8, 1.5,
		ramp([Color(1, 0.9, 0.55, 1), Color(1, 0.45, 0.08, 0.9), Color(0.6, 0.08, 0.0, 0.0)], [0.0, 0.4, 1.0]),
		2.5, 6.0, Vector3.UP, 85.0, Vector3(0, 1.0, 0), curve([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 0.2)]))
	_oneshot(flames, pos + Vector3.UP * 0.1, 0.9)
	Util.burst(pos + Vector3.UP * 0.1, Vector3.UP, Color(0.5, 0.85, 0.5, 0.8), 16, 5.0, 0.9, 0.03, -9.8, 80.0, false)   # glass shards
