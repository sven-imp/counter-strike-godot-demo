extends RefCounted
## Shared helpers, console variables ("convars") and global handles.
## Accessed everywhere as:  const Util = preload("res://scripts/util.gd")

const U := 0.0254   # one Source unit (inch) in metres

# ------------------------------------------------------------------ convars (all tweakable from the pause menu)
static var cv: Dictionary = {
	"sv_gravity": 800.0,        # units/s^2
	"sv_accelerate": 10.0,
	"sv_airaccelerate": 10.0,   # surf servers use 100+
	"sv_friction": 4.0,
	"sv_stopspeed": 75.0,
	"sv_maxspeed": 250.0,
	"sv_jumpspeed": 301.993,    # units/s (CS:S)
	"autobhop": false,
	"phys_pushscale": 1.0,
	"cl_righthand": true,
	"cl_bob": true,
	"cl_sway": true,
	"ragdoll": true,            # Jolt rigid-body ragdolls on death (off = Blender death clip)
	"sensitivity": 0.066,       # degrees per mouse count (m_yaw 0.022 * 3.0)
	"fov": 100.0,               # horizontal
	"viewmodel_fov": 50.0,      # vertical, viewmodel camera
	"volume": 0.8,
	"blood": true,
	"shadows": true,            # sun shadows (big GPU cost)
	"render_scale": 1.0,        # 3D resolution scale (FSR upscaling below 1.0)
	"show_fps": false,
}

# ------------------------------------------------------------------ global handles (set by main.gd)
static var world: Node3D
static var player: Node
static var hud: Node
static var weapon: Node
static var paused: bool = true
static var stats: Dictionary = {"kills": 0, "deaths": 0, "headshots": 0}

# bullet penetration table: surface -> [max thickness skipped (m), damage multiplier after passing]
const PEN := {
	"concrete": [0.0, 0.0],
	"wood": [0.14, 0.80],
	"metal": [0.05, 0.55],
	"glass": [0.02, 0.95],
	"flesh": [0.35, 0.80],
}

static var sun: DirectionalLight3D
static var _cache: Dictionary = {}
static var _decals: Dictionary = {}                  # group -> Array of decal nodes (ring-buffer caps below)
const DECAL_CAP := {"bullet": 70, "blood": 60}
static var _burst_mats: Dictionary = {}
static var _burst_meshes: Dictionary = {}
static var _voices3d: int = 0
static var _voices2d: int = 0


# ------------------------------------------------------------------ input map (defined in code: robust, no editor needed)
static func _key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = keycode
	InputMap.action_add_event(action, e)


static func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


static func setup_input() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	_mouse("jump", MOUSE_BUTTON_WHEEL_UP)       # classic "bind mwheelup +jump" bhop script
	_mouse("jump", MOUSE_BUTTON_WHEEL_DOWN)
	_key("crouch", KEY_CTRL)
	_key("crouch", KEY_C)
	_key("walk", KEY_SHIFT)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_key("reload", KEY_R)
	_key("slot_1", KEY_1)
	_key("slot_2", KEY_2)
	_key("slot_3", KEY_3)
	_key("slot_4", KEY_7)
	_key("slot_5", KEY_8)
	_mouse("zoom", MOUSE_BUTTON_RIGHT)
	_key("throw_he", KEY_4)
	_key("throw_smoke", KEY_5)
	_key("throw_molotov", KEY_6)
	_key("inspect", KEY_F)
	_key("use", KEY_E)
	_key("spray", KEY_T)
	_key("toggle_bhop", KEY_F3)
	_key("respawn", KEY_F4)
	_key("scoreboard", KEY_TAB)


# ------------------------------------------------------------------ assets
static func load_model(path: String) -> Node3D:
	## Uses the editor-imported scene when available, otherwise parses the .glb at runtime
	## (so the project also runs without a prior import pass).
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is PackedScene:
			return res.instantiate() as Node3D
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	if err != OK:
		push_error("Could not load model: " + path)
		return Node3D.new()
	var n := doc.generate_scene(st, 60.0, false, false)
	return n as Node3D


static func snd(sname: String) -> AudioStream:
	if _cache.has(sname):
		return _cache[sname]
	var path := "res://assets/audio/%s.wav" % sname
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path) as AudioStream
	if s == null:
		s = _parse_wav(path)
	_cache[sname] = s
	return s


static func _parse_wav(path: String) -> AudioStreamWAV:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 44:
		return null
	var pos := 12
	var rate := 44100
	var channels := 1
	var data := PackedByteArray()
	while pos + 8 <= bytes.size():
		var id := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var size := bytes.decode_u32(pos + 4)
		var body := pos + 8
		if id == "fmt ":
			channels = bytes.decode_u16(body + 2)
			rate = bytes.decode_u32(body + 4)
		elif id == "data":
			data = bytes.slice(body, body + size)
			break
		pos = body + size + (size & 1)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = channels == 2
	w.data = data
	return w


static func play2d(sname: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	if world == null:
		return
	var s := snd(sname)
	if s == null:
		return
	if _voices2d >= 24:
		return
	_voices2d += 1
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = vol_db + linear_to_db(float(cv["volume"]))
	p.pitch_scale = pitch
	world.add_child(p)
	p.finished.connect(func():
		_voices2d -= 1
		p.queue_free())
	p.play()


static func play3d(sname: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, unit: float = 10.0) -> void:
	if world == null:
		return
	var s := snd(sname)
	if s == null:
		return
	if _voices3d >= 32:
		return
	if player != null and (player as Node3D).global_position.distance_to(pos) > 90.0:
		return                      # beyond max_distance: inaudible, do not even spawn a voice
	_voices3d += 1
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.unit_size = unit
	p.max_distance = 90.0
	p.volume_db = vol_db + linear_to_db(float(cv["volume"]))
	p.pitch_scale = pitch
	world.add_child(p)
	p.global_position = pos
	p.finished.connect(func():
		_voices3d -= 1
		p.queue_free())
	p.play()


static func set_layers(node: Node, mask: int, no_shadow: bool = false) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = mask
	if no_shadow and node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		set_layers(c, mask, no_shadow)


# ------------------------------------------------------------------ materials
static func mat(c: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _tex(file: String, mips: bool = true) -> Texture2D:
	var key := "tex:" + file
	if _cache.has(key):
		return _cache[key]
	var img := Image.load_from_file("res://assets/textures_src/" + file)
	var t: Texture2D = null
	if img != null and not img.is_empty():
		if mips:
			img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func world_mat(tint: Color, tiles_per_m: float = 0.45, rough: float = 0.92) -> StandardMaterial3D:
	## World-triplanar concrete (PBR set authored by blender/gen_textures.py).
	var m := StandardMaterial3D.new()
	var a := _tex("concrete_albedo.png")
	if a != null:
		m.albedo_texture = a
		var nrm := _tex("concrete_normal.png")
		if nrm != null:
			m.normal_enabled = true
			m.normal_texture = nrm
	m.albedo_color = tint
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tiles_per_m
	return m


# ------------------------------------------------------------------ effects
static func basis_from_normal(n: Vector3) -> Basis:
	var up := Vector3.UP if absf(n.y) < 0.99 else Vector3.RIGHT
	var x := up.cross(n).normalized()
	var y := n.cross(x).normalized()
	return Basis(x, y, n)


static func burst(pos: Vector3, dir: Vector3, color: Color, amount: int, speed: float, life: float,
		size: float, grav: float = -9.8, spread: float = 55.0, unshaded: bool = true) -> void:
	if world == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = life
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, grav, 0)
	var mk := "%d_%s" % [int(size * 1000.0), str(unshaded)]
	var m: SphereMesh = _burst_meshes.get(mk)
	if m == null:
		m = SphereMesh.new()
		m.radius = size
		m.height = size * 2.0
		m.radial_segments = 6
		m.rings = 3
		_burst_meshes[mk] = m
	var ck := "%s_%s" % [color.to_html(true), str(unshaded)]
	var sm: StandardMaterial3D = _burst_mats.get(ck)
	if sm == null:
		sm = StandardMaterial3D.new()
		sm.albedo_color = color
		if unshaded:
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if color.a < 0.99:
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_burst_mats[ck] = sm
	m.material = sm
	p.mesh = m
	p.fixed_fps = 30
	world.add_child(p)
	p.global_position = pos
	p.emitting = true
	world.get_tree().create_timer(life + 0.4).timeout.connect(p.queue_free)


static var _hole_tex: Texture2D


static func hole_tex() -> Texture2D:
	if _hole_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(0, 0, 0, 0.95), Color(0.02, 0.02, 0.02, 0.85), Color(0, 0, 0, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_hole_tex = t
	return _hole_tex


static func decal(pos: Vector3, n: Vector3, size: float, tex: Texture2D, life: float = 30.0, unshaded: bool = true,
		parent: Node3D = null, group: String = "bullet") -> MeshInstance3D:
	## Quad decal. With `parent` (a RigidBody3D prop / ragdoll part) the decal is a child, so it sticks to the
	## body as it moves and disappears with it.
	if world == null:
		return null
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.render_priority = 1
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	(parent if parent != null and is_instance_valid(parent) else world).add_child(mi)
	var bs := Basis(n, randf() * TAU) * basis_from_normal(n)
	mi.global_transform = Transform3D(bs, pos + n * 0.004)
	var arr: Array = _decals.get(group, [])
	arr.append(mi)
	_decals[group] = arr
	while arr.size() > int(DECAL_CAP.get(group, 60)):
		var old = arr.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	world.get_tree().create_timer(life).timeout.connect(func():
		if is_instance_valid(mi):
			mi.queue_free())
	return mi


static func impact_fx(surf: String, pos: Vector3, n: Vector3, make_decal: bool = true, collider: Object = null) -> void:
	match surf:
		"metal":
			burst(pos, n, Color(1.0, 0.82, 0.45), 9, 5.5, 0.35, 0.010)
		"wood":
			burst(pos, n, Color(0.55, 0.38, 0.2), 6, 3.2, 0.5, 0.012, -9.8, 60.0, false)
		"flesh":
			if not bool(cv["blood"]):
				burst(pos, n, Color(0.55, 0.02, 0.02), 4, 2.5, 0.4, 0.014, -9.8, 55.0, false)
		"glass":
			burst(pos, n, Color(0.8, 0.95, 1.0, 0.8), 8, 3.0, 0.5, 0.01)
		_:
			burst(pos, n, Color(0.62, 0.58, 0.5, 0.8), 7, 2.0, 0.7, 0.03, -2.0, 60.0, false)
	var snd_name := "impact_concrete"
	if surf in ["metal", "wood", "flesh"]:
		snd_name = "impact_" + surf
	play3d(snd_name, pos, -5.0, randf_range(0.92, 1.08), 8.0)
	if make_decal and surf != "flesh" and surf != "glass":
		decal(pos, n, 0.07, hole_tex(), 30.0, true, (collider as Node3D) if collider is RigidBody3D else null)


static func make_spray_image() -> Image:
	if FileAccess.file_exists("user://spray.png"):
		var img := Image.load_from_file("user://spray.png")
		if img != null and not img.is_empty():
			return img
	# default spray: orange crosshair emblem drawn procedurally
	var s := 128
	var img2 := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img2.fill(Color(0, 0, 0, 0))
	var c := Vector2(s / 2.0, s / 2.0)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			var ring := absf(d - 40.0) < 4.5
			var dot := d < 8.0
			var bar := (absf(x - c.x) < 3.5 and (absf(y - c.y) > 22.0 and absf(y - c.y) < 58.0)) \
				or (absf(y - c.y) < 3.5 and (absf(x - c.x) > 22.0 and absf(x - c.x) < 58.0))
			if ring or dot or bar:
				img2.set_pixel(x, y, Color(1.0, 0.55, 0.05, 0.95))
	return img2
