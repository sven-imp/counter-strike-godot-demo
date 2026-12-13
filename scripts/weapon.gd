extends Node3D
## AK-47 (original Blender model) + HE / smoke / molotov grenades (each with its own Blender viewmodel).
##  * Viewmodel renders in a SubViewport with its own camera (fixed FOV) so it never clips into walls.
##    The Blender animations (idle/draw/fire/reload, exact CS:S timings) are played via AnimationPlayer;
##    sway / bob / strafe-tilt / landing dip are layered procedurally on top (toggle: cl_sway, cl_bob).
##  * Recoil is split: visible camera punch (70 %) + hidden bullet offset (30 %) from a per-weapon 2D pattern.
##  * Hitscan with surface-based wall-bang penetration, falloff, headshots, prop impulses.

const Util = preload("res://scripts/util.gd")
const Grenade = preload("res://scripts/grenade.gd")
const FX = preload("res://scripts/fx.gd")
const Blood = preload("res://scripts/blood.gd")
const U := Util.U

const Weapons = preload("res://scripts/weapons.gd")
const SPEED_U := 221.0         # reference speed for bob / spread scaling

enum State { DRAW, READY, RELOAD, THROW }

var player
var main_cam: Camera3D
var state: int = State.DRAW
var cur: String = "ak47"
var d: Dictionary = Weapons.DEFS["ak47"]
var ammo: int = 30
var reserve: int = 90
var scope_level: int = 0
var _ws: Dictionary = {}           # per-weapon {ammo, reserve}
var _wm: Dictionary = {}           # per-weapon {node, anim, rest, muzzle, eject}
var _pattern: Array = []
var _vm_lights: Array = []
var _warm: DirectionalLight3D
var _venv: Environment
var _shade: float = 0.0
var _shade_raw: float = 0.0
var _lt: int = 0
var _fire_glow_t: float = 0.0
var _fire_glow: float = 0.0
var _pulse: float = 0.0
var nades: Dictionary = {"he": 2, "smoke": 2, "molotov": 2}
var spread_deg: float = 0.2
var shot_i: int = 0
var last_hit_time: float = -10.0

var _layer: CanvasLayer
var _container: SubViewportContainer
var _vp: SubViewport
var _vm_cam: Camera3D
var _pivot: Node3D
var _model: Node3D
var _anim: AnimationPlayer
var _muzzle: Node3D
var _eject: Node3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _brass: CPUParticles3D
var _rest: Dictionary = {}
var _gmodels: Dictionary = {}      # grenade kind -> {node, anim, wick}
var _wick_fx: CPUParticles3D
var _inspect_id: int = 0

var _next_fire: float = 0.0
var _next_dry: float = 0.0
var _last_shot: float = -10.0
var _token: int = 0
var _sway: Vector2 = Vector2.ZERO
var _bob_t: float = 0.0
var _dip: float = 0.0
var _roll: float = 0.0
var _spray_tex: Texture2D


func setup(p: Node, c: Camera3D) -> void:
	player = p
	main_cam = c
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_container)
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.handle_input_locally = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_container.add_child(_vp)

	_vm_cam = Camera3D.new()
	_vm_cam.cull_mask = 2                       # only the viewmodel layer
	_vm_cam.near = 0.01
	_vm_cam.far = 6.0
	_vm_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_vm_cam.fov = float(Util.cv["viewmodel_fov"])
	# The viewmodel lives in its OWN world so the level's sun, shadows, fog and lights never touch it.
	# It gets a small studio rig (key / fill / rim, parented to the camera so the lighting stays constant
	# relative to the view) plus a sky for ambient light and PBR reflections on the blued/parkerized steel.
	_vp.own_world_3d = true
	var vsky := ProceduralSkyMaterial.new()
	vsky.sky_top_color = Color(0.42, 0.55, 0.78)
	vsky.sky_horizon_color = Color(0.85, 0.86, 0.88)
	vsky.ground_horizon_color = Color(0.55, 0.52, 0.48)
	vsky.ground_bottom_color = Color(0.25, 0.23, 0.21)
	var vsk := Sky.new()
	vsk.sky_material = vsky
	var venv := Environment.new()
	venv.background_mode = Environment.BG_CLEAR_COLOR
	venv.sky = vsk
	venv.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	venv.ambient_light_sky_contribution = 1.0
	venv.ambient_light_energy = 0.75
	venv.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	venv.tonemap_mode = Environment.TONE_MAPPER_ACES
	venv.tonemap_white = 6.0
	_vm_cam.environment = venv
	_venv = venv
	_vp.add_child(_vm_cam)
	for rig in [[Vector3(-38, -28, 0), Color(1.0, 0.95, 0.88), 1.5], [Vector3(-12, 145, 0), Color(0.62, 0.72, 1.0), 0.55],
			[Vector3(-60, 20, 0), Color(1.0, 0.97, 0.92), 0.5]]:
		var dl := DirectionalLight3D.new()
		dl.rotation_degrees = rig[0]
		dl.light_color = rig[1]
		dl.light_energy = rig[2]
		dl.shadow_enabled = _vm_lights.is_empty()          # key light self-shadows the gun and hands
		dl.directional_shadow_max_distance = 3.0
		_vm_cam.add_child(dl)
		_vm_lights.append(dl)
	_warm = DirectionalLight3D.new()                        # fire / explosion glow
	_warm.rotation_degrees = Vector3(-15, -50, 0)
	_warm.light_color = Color(1.0, 0.55, 0.2)
	_warm.light_energy = 0.0
	_vm_cam.add_child(_warm)
	_pivot = Node3D.new()
	_vm_cam.add_child(_pivot)

	for wid in Weapons.ORDER:
		var wd: Dictionary = Weapons.DEFS[wid]
		var m := Util.load_model("res://assets/models/%s.glb" % wd["model"])
		_pivot.add_child(m)
		Util.set_layers(m, 2, false)
		m.visible = false
		var rest := {}
		for n in ["ViewRoot", "Bolt", "Mag", "ArmR", "ArmL"]:
			var nd := m.find_child(n, true, false) as Node3D
			if nd != null:
				rest[nd] = nd.transform
		var an: AnimationPlayer = null
		var aps := m.find_children("*", "AnimationPlayer", true, false)
		if aps.size() > 0:
			an = aps[0] as AnimationPlayer
			an.animation_finished.connect(_on_anim_finished)
			if an.has_animation("idle"):
				an.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		_wm[wid] = {"node": m, "anim": an, "rest": rest, "muzzle": m.find_child("Muzzle", true, false), "eject": m.find_child("EjectPort", true, false)}
		_ws[wid] = {"ammo": int(wd["mag"]), "reserve": int(wd["reserve"])}
	for k in ["he", "smoke", "molotov"]:
		var gm := Util.load_model("res://assets/models/vm_%s.glb" % k)
		_pivot.add_child(gm)
		Util.set_layers(gm, 2, false)
		gm.visible = false
		var gaps := gm.find_children("*", "AnimationPlayer", true, false)
		_gmodels[k] = {"node": gm, "anim": (gaps[0] if gaps.size() > 0 else null), "wick": gm.find_child("Wick", true, false)}
	_build_fx()
	_select("ak47")
	_apply_hand()


func _build_fx() -> void:
	# muzzle flash (billboard, additive) + short light, only seen in the viewmodel layer
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 0.95, 0.75, 1), Color(1, 0.6, 0.15, 0.8), Color(1, 0.3, 0.0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 96
	t.height = 96
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = t
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.20, 0.20)
	q.material = m
	_flash = MeshInstance3D.new()
	_flash.mesh = q
	_flash.layers = 2
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.7, 0.35)
	_flash_light.omni_range = 2.5
	_flash_light.light_energy = 2.5
	_flash_light.light_cull_mask = 2
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	# brass: ejected out of the LEFT port (mirrored layout) across the screen
	_brass = CPUParticles3D.new()
	_brass.one_shot = true
	_brass.amount = 1
	_brass.lifetime = 0.8
	_brass.explosiveness = 1.0
	_brass.local_coords = false
	_brass.direction = Vector3(-1.0, 0.7, 0.35)
	_brass.spread = 12.0
	_brass.initial_velocity_min = 2.0
	_brass.initial_velocity_max = 3.0
	_brass.gravity = Vector3(0, -9.8, 0)
	_brass.angular_velocity_min = 300.0
	_brass.angular_velocity_max = 900.0
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0045
	cm.bottom_radius = 0.0045
	cm.height = 0.03
	cm.material = Util.mat(Color(0.85, 0.62, 0.2), 0.3, 1.0)
	_brass.mesh = cm
	_brass.layers = 2
	_brass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brass.emitting = false


func _select(wid: String) -> void:
	if _model != null:
		_model.visible = false
	cur = wid
	d = Weapons.DEFS[wid]
	var w: Dictionary = _wm[wid]
	_model = w["node"]
	_anim = w["anim"]
	_rest = w["rest"]
	_muzzle = w["muzzle"]
	_eject = w["eject"]
	_pattern = Weapons.pattern(String(d["pattern"]))
	_model.visible = true
	if _muzzle != null:
		_attach(_flash, _muzzle)
		_attach(_flash_light, _muzzle)
	if _eject != null:
		_attach(_brass, _eject)
	scope_level = 0
	var st: Dictionary = _ws[wid]
	ammo = int(st["ammo"])
	reserve = int(st["reserve"])
	shot_i = 0


func _attach(n: Node, parent: Node) -> void:
	if n.get_parent() == null:
		parent.add_child(n)
	elif n.get_parent() != parent:
		n.reparent(parent, false)


func _switch(wid: String) -> void:
	if wid == cur or not (state == State.READY or state == State.RELOAD or state == State.DRAW):
		return
	_ws[cur] = {"ammo": ammo, "reserve": reserve}
	_token += 1
	_inspect_id += 1
	_select(wid)
	Util.play2d("swap", -6.0)
	_start_draw()


func max_speed_u() -> float:
	var sp: float = float(d["speed"])
	return sp * (0.72 if scope_level > 0 else 1.0)


func scope_fov() -> float:
	var z: Array = d["zoom"]
	if scope_level <= 0 or z.is_empty():
		return 0.0
	return float(z[scope_level - 1])


func _zoom_toggle() -> void:
	var z: Array = d["zoom"]
	if z.is_empty():
		return
	scope_level = (scope_level + 1) % (z.size() + 1)
	Util.play2d("zoom", -6.0)


func pulse_light(e: float) -> void:
	_pulse = maxf(_pulse, e)


func _update_lighting(dt: float) -> void:
	# The viewmodel has its own world, so level lighting is sampled and fed in: standing in the shadow of a
	# wall dims the gun like the level (sun visibility from the camera), and fires / blasts add warm light.
	_lt += 1
	var shade := _shade_raw
	var sun = Util.sun
	if sun != null and main_cam != null and _lt % 4 == 0:
		var to_sun: Vector3 = sun.global_basis.z
		var space := get_world_3d().direct_space_state
		var bx := main_cam.global_basis.x
		var blocked := 0
		var offs: Array = [Vector3.ZERO, bx * 0.4, -bx * 0.4, Vector3.UP * 0.45]
		for o in offs:
			var from: Vector3 = main_cam.global_position + (o as Vector3)
			var q := PhysicsRayQueryParameters3D.create(from, from + to_sun * 45.0, 1 | 2)
			if not space.intersect_ray(q).is_empty():
				blocked += 1
		shade = float(blocked) / float(offs.size())
		_shade_raw = shade
	_shade = lerpf(_shade, shade, 1.0 - exp(-7.0 * dt))
	_vm_lights[0].light_energy = lerpf(1.5, 0.06, _shade)
	_vm_lights[1].light_energy = lerpf(0.55, 0.28, _shade)
	_vm_lights[2].light_energy = lerpf(0.5, 0.12, _shade)
	_venv.ambient_light_energy = lerpf(0.75, 0.34, _shade)
	_fire_glow_t -= dt
	if _fire_glow_t <= 0.0:
		_fire_glow_t = 0.2
		_fire_glow = 0.0
		for f in get_tree().get_nodes_in_group("fire"):
			_fire_glow = maxf(_fire_glow, clampf(1.0 - main_cam.global_position.distance_to((f as Node3D).global_position) / 9.0, 0.0, 1.0))
	var glow := _fire_glow
	_pulse = maxf(0.0, _pulse - dt * 6.0)
	_warm.light_energy = glow * (1.1 + 0.25 * sin(Time.get_ticks_msec() * 0.021)) + _pulse


func _apply_hand() -> void:
	var right: bool = bool(Util.cv["cl_righthand"])
	_pivot.scale.x = 1.0 if right else -1.0


func _reset_pose() -> void:
	for nd in _rest.keys():
		(nd as Node3D).transform = _rest[nd]


func _play(anim_name: String) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_anim.stop()
	_anim.play(anim_name)


func _on_anim_finished(anim_name: StringName) -> void:
	if state == State.READY and anim_name != &"idle":
		_play("idle")


func on_respawn() -> void:
	for wid in Weapons.ORDER:
		_ws[wid] = {"ammo": int(Weapons.DEFS[wid]["mag"]), "reserve": int(Weapons.DEFS[wid]["reserve"])}
	ammo = int(d["mag"])
	reserve = int(d["reserve"])
	nades = {"he": 2, "smoke": 2, "molotov": 2}
	shot_i = 0
	_token += 1
	_start_draw()


func _show_rifle() -> void:
	_model.visible = true
	scope_level = 0
	for k in _gmodels.keys():
		(_gmodels[k]["node"] as Node3D).visible = false
	if _wick_fx != null:
		_wick_fx.queue_free()
		_wick_fx = null


func _start_draw() -> void:
	_token += 1
	var tok := _token
	state = State.DRAW
	_show_rifle()
	_reset_pose()
	_play("draw")
	Util.play2d("draw", -6.0)
	await get_tree().create_timer(float(d["draw"])).timeout
	if tok == _token:
		state = State.READY
		_play("idle")


# ------------------------------------------------------------------ per-frame (visual) --------------------------
func _process(dt: float) -> void:
	if main_cam == null:
		return
	_vm_cam.global_transform = main_cam.global_transform
	_vm_cam.fov = float(Util.cv["viewmodel_fov"])
	var vm_on: bool = player.alive and scope_level == 0
	_container.visible = vm_on
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if vm_on else SubViewport.UPDATE_DISABLED
	_update_lighting(dt)
	_apply_hand()
	_update_procedural(dt)
	_update_spread(dt)


func _update_procedural(dt: float) -> void:
	var right: float = 1.0 if bool(Util.cv["cl_righthand"]) else -1.0
	var ld: Vector2 = player.look_delta
	player.look_delta = Vector2.ZERO
	var sway_on: bool = bool(Util.cv["cl_sway"])
	var bob_on: bool = bool(Util.cv["cl_bob"])
	if sway_on:
		_sway += Vector2(-ld.x, ld.y) * 0.0009
		_sway = _sway.clamp(Vector2(-0.03, -0.03), Vector2(0.03, 0.03))
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * dt))
	var hs := Vector2(player.vel.x, player.vel.z).length()
	var speed_f := clampf(hs / (SPEED_U * U), 0.0, 1.0)
	_bob_t += hs * dt * (1.6 if player.on_ground else 0.15)
	var bob := Vector3.ZERO
	if bob_on:
		bob = Vector3(cos(_bob_t * 0.5) * 0.0035, -absf(sin(_bob_t * 0.5)) * 0.0045, 0.0) * speed_f
	if player.land_dip > 0.0:
		_dip = maxf(_dip, player.land_dip * 0.045)
		player.land_dip = 0.0
	_dip = lerpf(_dip, 0.0, 1.0 - exp(-8.0 * dt))
	var side_v: float = player.vel.dot(player.global_basis.x)
	var roll_target := 0.0
	if sway_on:
		roll_target = clampf(-side_v * 0.45, -2.5, 2.5)
	_roll = lerpf(_roll, roll_target, 1.0 - exp(-10.0 * dt))
	var off: Vector3 = d["offset"]
	_pivot.position = Vector3((0.19 + off.x) * right + _sway.x + bob.x, -0.195 + off.y + _sway.y + bob.y - _dip, -0.46 + off.z)
	_pivot.rotation = Vector3(deg_to_rad(_sway.y * 40.0), deg_to_rad(1.5 * -right + _sway.x * 40.0), deg_to_rad(_roll))


func _update_spread(dt: float) -> void:
	var hs := Vector2(player.vel.x, player.vel.z).length() / U
	var sp: Array = d["spread"]
	var target: float = float(sp[0]) + float(sp[1]) * clampf(hs / SPEED_U, 0.0, 1.0)
	if scope_level > 0:
		target = 0.02 + float(sp[1]) * 1.2 * clampf(hs / SPEED_U, 0.0, 1.0)
	if not player.on_ground:
		target += float(sp[2])
	if player.ducked:
		target *= 0.8
	target += 0.35 * clampf(float(shot_i) / 10.0, 0.0, 1.0)
	spread_deg = lerpf(spread_deg, target, 1.0 - exp(-14.0 * dt))


# ------------------------------------------------------------------ per-tick (logic) ----------------------------
func _physics_process(dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	# recoil recovery
	if shot_i > 0 and now - _last_shot > 0.4:
		shot_i = 0
	if shot_i == 0:
		player.punch_target = player.punch_target.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * dt))
	if Util.paused or not player.alive:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if state == State.READY or state == State.RELOAD or state == State.DRAW:
		for wid in Weapons.ORDER:
			if Input.is_action_just_pressed(String(Weapons.DEFS[wid]["action"])):
				_switch(wid)
		if Input.is_action_just_pressed("zoom") and state == State.READY:
			_zoom_toggle()
		if state != State.READY:
			pass
		elif Input.is_action_just_pressed("reload") and ammo < int(d["mag"]) and reserve > 0:
			_start_reload()
		elif Input.is_action_just_pressed("throw_he"):
			_throw("he")
		elif Input.is_action_just_pressed("throw_smoke"):
			_throw("smoke")
		elif Input.is_action_just_pressed("throw_molotov"):
			_throw("molotov")
		elif Input.is_action_just_pressed("inspect"):
			_inspect()
		elif (Input.is_action_pressed("fire") if bool(d["auto"]) else Input.is_action_just_pressed("fire")):
			_try_fire(now)
	if Input.is_action_just_pressed("spray"):
		_spray()


func _try_fire(now: float) -> void:
	if now < _next_fire:
		return
	if ammo <= 0:
		if now > _next_dry:
			_next_dry = now + 0.3
			Util.play2d("dry_fire", -4.0)
			if reserve > 0:
				_start_reload()
		return
	var cyc: float = float(d["cycle"])
	_next_fire = (_next_fire + cyc) if now - _next_fire < 0.03 else (now + cyc)
	ammo -= 1
	_last_shot = now

	# --- recoil: visible punch 70 %, hidden bullet offset 30 %
	var pat: Vector2 = _pattern[mini(shot_i, _pattern.size() - 1)]
	shot_i += 1
	player.punch_target = Vector2(pat.y * 0.7, -pat.x * 0.7)
	player.punch_view(Vector2(float(d["kick"]), randf_range(-0.12, 0.12) * maxf(1.0, float(d["kick"]) * 0.5)))
	var residual := pat * 0.3

	# --- spread + direction (one ray per pellet)
	var b := main_cam.global_basis
	for pi in int(d["pellets"]):
		var ang := randf() * TAU
		var rad := spread_deg * sqrt(randf())
		if int(d["pellets"]) > 1:
			rad += float(d["pellet_spread"]) * sqrt(randf())
		var dd := (-b.z).rotated(b.y, deg_to_rad(-residual.x + cos(ang) * rad))
		dd = dd.rotated(b.x, deg_to_rad(residual.y + sin(ang) * rad))
		_fire_bullet(main_cam.global_position, dd.normalized())
	if scope_level > 0:
		scope_level = 0                                   # the bolt cycle drops the scope
		Util.play2d("zoom", -10.0, 0.8)

	# --- feedback
	_play("fire")
	Util.play2d(String(d["sound"]), -1.5, randf_range(0.97, 1.03))
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.3)
	_flash.visible = true
	_flash_light.visible = true
	get_tree().create_timer(0.045).timeout.connect(func():
		_flash.visible = false
		_flash_light.visible = false)
	if cur != "shotgun":
		_brass.restart()
		_brass.emitting = true
	if cur == "shotgun":
		get_tree().create_timer(0.38).timeout.connect(func(): Util.play2d("shotgun_pump", -4.0))
	elif cur == "sniper":
		get_tree().create_timer(0.55).timeout.connect(func(): Util.play2d("bolt_cycle", -4.0))


func _start_reload() -> void:
	_token += 1
	var tok := _token
	state = State.RELOAD
	shot_i = 0
	scope_level = 0
	_play("reload")
	var t0 := 0.0
	var events: Array = d["events"]
	for ev in events:
		await get_tree().create_timer(float(ev[0]) - t0).timeout
		t0 = float(ev[0])
		if tok != _token:
			return
		Util.play2d(String(ev[1]), -4.0)
	await get_tree().create_timer(float(d["reload"]) - t0).timeout
	if tok != _token:
		return
	var need: int = int(d["mag"]) - ammo
	var take := mini(need, reserve)
	ammo += take
	reserve -= take
	state = State.READY
	_play("idle")


func _inspect() -> void:
	if _anim == null or not _anim.has_animation("inspect"):
		return
	_inspect_id += 1
	var my := _inspect_id
	_play("inspect")
	Util.play2d("draw", -10.0, 0.9)
	await get_tree().create_timer(2.5).timeout
	if my == _inspect_id and state == State.READY and _anim.current_animation == "inspect":
		Util.play2d("bolt_pull", -8.0)
		await get_tree().create_timer(0.25).timeout
		if my == _inspect_id and state == State.READY and _anim.current_animation == "inspect":
			Util.play2d("bolt_release", -8.0)


func _throw(kind: String) -> void:
	if int(nades[kind]) <= 0:
		return
	nades[kind] = int(nades[kind]) - 1
	_token += 1
	_inspect_id += 1
	var tok := _token
	state = State.THROW
	scope_level = 0
	# swap to the grenade viewmodel and play its Blender "throw" clip (raise, pin pull, wind-up, release at 0.68 s)
	var gd: Dictionary = _gmodels[kind]
	var gnode: Node3D = gd["node"]
	_model.visible = false
	gnode.visible = true
	for nm in ["Grenade", "Pin"]:
		var part := gnode.find_child(nm, true, false) as Node3D
		if part != null:
			part.visible = true
	var ganim = gd["anim"]
	if ganim != null and (ganim as AnimationPlayer).has_animation("throw"):
		(ganim as AnimationPlayer).stop()
		(ganim as AnimationPlayer).play("throw")
	Util.play2d("draw", -8.0, 1.2)
	await get_tree().create_timer(0.36).timeout
	if tok != _token:
		return
	if kind == "molotov":
		_light_wick(gd["wick"])
		Util.play2d("fire_ignite", -10.0, 1.6)
	else:
		Util.play2d("pin_pull", -2.0)
	await get_tree().create_timer(0.32).timeout        # release point (0.68 s into the clip)
	if tok != _token:
		return
	var rel := gnode.find_child("Grenade", true, false) as Node3D
	if rel != null:
		rel.visible = false
	if _wick_fx != null:
		_wick_fx.queue_free()
		_wick_fx = null
	Util.hud.radio("Fire in the hole!")
	Util.play2d("radio", -8.0)
	var g := Grenade.new()
	g.kind = kind
	Util.world.add_child(g)
	var dir := -main_cam.global_basis.z
	var v: Vector3 = dir * 15.0 + Vector3.UP * 3.0 + player.vel * 0.7
	g.launch(main_cam.global_position + dir * 0.5, v)
	await get_tree().create_timer(0.30).timeout
	if tok != _token:
		return
	_start_draw()


func _light_wick(wick) -> void:
	if wick == null:
		return
	if _wick_fx != null:
		_wick_fx.queue_free()
	_wick_fx = FX.sprites(FX.flame_tex(), true, 8, 0.45, 0.055,
		FX.ramp([Color(1, 0.95, 0.6, 0.0), Color(1, 0.65, 0.2, 1.0), Color(0.9, 0.2, 0.03, 0.0)], [0.0, 0.25, 1.0]),
		0.05, 0.16, Vector3.UP, 10.0, Vector3(0, 0.25, 0), FX.curve([Vector2(0, 0.8), Vector2(0.3, 1.0), Vector2(1, 0.2)]))
	_wick_fx.local_coords = false
	_wick_fx.layers = 2
	wick.add_child(_wick_fx)
	var wl := OmniLight3D.new()
	wl.light_color = Color(1.0, 0.6, 0.25)
	wl.omni_range = 1.2
	wl.light_energy = 1.6
	_wick_fx.add_child(wl)


func _spray() -> void:
	var q := PhysicsRayQueryParameters3D.create(main_cam.global_position, main_cam.global_position - main_cam.global_basis.z * 3.2, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	if _spray_tex == null:
		_spray_tex = ImageTexture.create_from_image(Util.make_spray_image())
	Util.decal(hit["position"], hit["normal"], 0.55, _spray_tex, 180.0, false)
	Util.play2d("splash", -14.0, 2.6)


# ------------------------------------------------------------------ hitscan --------------------------------------
func _fire_bullet(origin: Vector3, dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var from := origin
	var dmg: float = float(d["damage"])
	var rmod: float = float(d["range_mod"])
	var pen_mul: float = float(d["pen"])
	var travelled := 0.0
	var excl: Array[RID] = [player.get_rid()]
	for pen in 4:
		var to := from + dir * 160.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 8)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		var end_pos: Vector3 = to
		if not hit.is_empty():
			end_pos = hit["position"]
		_segment_effects(from, end_pos)
		if hit.is_empty():
			break
		var pos: Vector3 = hit["position"]
		var nrm: Vector3 = hit["normal"]
		var cn := hit["collider"] as Node
		travelled += from.distance_to(pos)
		var dm := dmg * pow(rmod, (travelled / U) / 500.0)
		var surf := "concrete"
		if cn != null and cn.has_meta("surf"):
			surf = String(cn.get_meta("surf"))

		if cn != null and cn.has_meta("bot"):
			var bot = cn.get_meta("bot")
			bot.take_hit(dm, pos, dir, String(cn.get_meta("zone")), String(d["name"]))
			Util.impact_fx("flesh", pos, nrm, false)
			Blood.hit(pos, dir, dm, String(cn.get_meta("zone")) == "head", cn)
		else:
			Util.impact_fx(surf, pos, nrm, true, cn)
			if cn != null and cn.has_method("take_hit"):
				cn.take_hit(dm, pos, dir)
		if cn is RigidBody3D:
			var rb := cn as RigidBody3D
			rb.apply_impulse(dir * float(d["impulse"]) * float(Util.cv["phys_pushscale"]), pos - rb.global_position)

		# wall-bang
		var info: Array = Util.PEN.get(surf, [0.0, 0.0])
		var thick: float = float(info[0]) * pen_mul
		if thick <= 0.0 or dm < 6.0:
			break
		dmg = dm * minf(float(info[1]) * pen_mul, 0.95) / maxf(pow(rmod, (travelled / U) / 500.0), 0.01)
		excl.append((cn as CollisionObject3D).get_rid())
		from = pos + dir * thick


func _segment_effects(a: Vector3, b: Vector3) -> void:
	for w in get_tree().get_nodes_in_group("water"):
		w.bullet_segment(a, b)
	for s in get_tree().get_nodes_in_group("smoke"):
		s.clear_segment(a, b)
