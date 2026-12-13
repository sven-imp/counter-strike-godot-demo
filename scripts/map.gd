extends RefCounted
## "fy_playground" - one compact greybox tribute map that exercises every system:
##   spawn yard (crate pyramid, barrels, cabinets)  |  movement course (stairs, crouch-jump boxes, ladder, 30 deg slope)
##   surf ramps over a wading pool (west)           |  smoke hall + bot room (east)  |  office with glass + cabinets (north)

const Util = preload("res://scripts/util.gd")
const Prop = preload("res://scripts/prop.gd")
const Glass = preload("res://scripts/glass.gd")
const Bot = preload("res://scripts/bot.gd")
const Water = preload("res://scripts/water.gd")

var root: Node3D
var pads: Array = []
var m_ground: StandardMaterial3D
var m_wall: StandardMaterial3D
var m_dark: StandardMaterial3D
var m_ramp: StandardMaterial3D
var m_trim: StandardMaterial3D
var _bot_n: int = 0


func box(pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, surf: String = "concrete") -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("surf", surf)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)
	sb.position = pos
	sb.rotation_degrees = rot_deg
	return sb


func slab(x0: float, x1: float, z0: float, z1: float, top: float, thick: float, mat: Material) -> void:
	box(Vector3((x0 + x1) * 0.5, top - thick * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, thick, z1 - z0), mat)


func prop(kind: String, pos: Vector3, yaw: float = 0.0) -> RigidBody3D:
	var p := Prop.new()
	p.setup(kind)
	root.add_child(p)
	p.global_position = pos
	p.rotation.y = deg_to_rad(yaw)
	return p


func bot(pos: Vector3, yaw: float, wps: Array, nm: String) -> void:
	var b := Bot.new()
	root.add_child(b)
	b.setup(pos, yaw, wps, nm)


func pad(pos: Vector3, label: String, dest: Vector3, yaw: float, vel: Vector3) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.08
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.6, 0.0)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.0)
	m.emission_energy_multiplier = 1.6
	cyl.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.position = pos + Vector3.UP * 0.04
	var lb := Label3D.new()
	lb.text = label
	lb.font_size = 56
	lb.pixel_size = 0.006
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.modulate = Color(1.0, 0.8, 0.3)
	lb.outline_size = 12
	root.add_child(lb)
	lb.position = pos + Vector3.UP * 1.9
	pads.append({"pos": pos, "label": label, "dest": dest, "yaw": yaw, "vel": vel})


func ladder(pos: Vector3, h: float, player: Node) -> void:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 4
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, h, 0.7)
	cs.shape = bs
	a.add_child(cs)
	root.add_child(a)
	a.position = pos + Vector3(0, h * 0.5, 0)
	a.body_entered.connect(player.enter_ladder)
	a.body_exited.connect(player.exit_ladder)
	# visuals: two rails + rungs
	for sx in [-0.38, 0.38]:
		box(pos + Vector3(sx, h * 0.5, 0.12), Vector3(0.06, h, 0.06), m_trim, Vector3.ZERO, "metal").collision_layer = 0
	var y := 0.3
	while y < h:
		box(pos + Vector3(0, y, 0.12), Vector3(0.76, 0.045, 0.045), m_trim, Vector3.ZERO, "metal").collision_layer = 0
		y += 0.3


func build(r: Node3D, player: Node) -> void:
	root = r
	m_ground = Util.world_mat(Color(0.80, 0.74, 0.62), 0.4)
	m_wall = Util.world_mat(Color(0.86, 0.80, 0.70), 0.45)
	m_dark = Util.world_mat(Color(0.50, 0.50, 0.52), 0.5)
	m_ramp = Util.world_mat(Color(0.55, 0.68, 0.80), 0.5)
	m_trim = Util.mat(Color(0.25, 0.25, 0.27), 0.5, 0.7)

	# ---------------------------------------------------------------- ground with a pool hole (x -38..-22, z -12..12)
	slab(-50, 50, -50, -12, 0.0, 3.0, m_ground)
	slab(-50, 50, 12, 50, 0.0, 3.0, m_ground)
	slab(-50, -38, -12, 12, 0.0, 3.0, m_ground)
	slab(-22, 50, -12, 12, 0.0, 3.0, m_ground)
	slab(-38, -22, -12, 12, -1.2, 3.0, m_dark)                       # pool floor
	# boundary walls
	box(Vector3(0, 4, -50.5), Vector3(102, 8, 1), m_wall)
	box(Vector3(0, 4, 50.5), Vector3(102, 8, 1), m_wall)
	box(Vector3(-50.5, 4, 0), Vector3(1, 8, 100), m_wall)
	box(Vector3(50.5, 4, 0), Vector3(1, 8, 100), m_wall)

	var water := Water.new()
	root.add_child(water)
	water.setup(Rect2(-38, -12, 16, 24), -0.30, -1.2)

	# ---------------------------------------------------------------- spawn yard props
	for row in 4:                                                   # crate pyramid
		for i in 4 - row:
			prop("crate", Vector3(8.0 + row * 0.425 + i * 0.85, 0.41 + row * 0.82, 30.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 10:                                                    # barrel field
		prop("barrel", Vector3(rng.randf_range(-13.0, -4.0), 0.46, rng.randf_range(24.0, 34.0)), rng.randf_range(0, 360))
	for i in 3:
		prop("cabinet", Vector3(14.0 + i * 0.6, 0.66, 26.0))
	prop("barrel", Vector3(-2.0, 0.46, 30.0))
	prop("barrel", Vector3(-1.3, 0.46, 30.4))

	# ---------------------------------------------------------------- movement course (z 14 -> -6)
	for i in 10:                                                    # stairs: 10 x 0.18 m rises
		var h := 0.18 * (i + 1)
		box(Vector3(-9.0, h * 0.5, 14.0 - i * 0.3), Vector3(3.0, h, 0.3), m_dark)
	box(Vector3(-9.0, 0.9, 9.3), Vector3(3.0, 1.8, 5.4), m_dark)    # top platform
	var jb := [0.5, 1.0, 1.35, 1.65]                                # jump / crouch-jump boxes
	var jp := [Vector2(-1.0, 12.0), Vector2(2.6, 9.0), Vector2(6.2, 6.0), Vector2(9.8, 3.0)]
	for i in 4:
		box(Vector3(jp[i].x, jb[i] * 0.5, jp[i].y), Vector3(2.0, jb[i], 2.0), m_wall)
	# 30 deg walkable slope
	box(Vector3(-3.5, 1.5 - 0.13, 2.2), Vector3(4.0, 0.3, 6.0), m_ramp, Vector3(30, 0, 0))
	# ladder tower
	box(Vector3(9.0, 1.8, -4.0), Vector3(4.0, 3.6, 4.0), m_wall)
	ladder(Vector3(9.0, 0.0, -1.78), 3.75, player)

	# ---------------------------------------------------------------- surf ramps over the pool (50 deg: not "ground")
	box(Vector3(-33.92, 5.44, 0.0), Vector3(8.0, 0.4, 24.0), m_ramp, Vector3(0, 0, -50))
	box(Vector3(-26.08, 5.44, 0.0), Vector3(8.0, 0.4, 24.0), m_ramp, Vector3(0, 0, 50))
	box(Vector3(-38.42, 8.43, 0.0), Vector3(4.16, 0.4, 24.0), m_dark)          # west start platform
	box(Vector3(-21.58, 8.43, 0.0), Vector3(4.16, 0.4, 24.0), m_dark)          # east platform
	for pz in [-11.0, 0.0, 11.0]:
		box(Vector3(-40.0, 4.1, pz), Vector3(1.0, 8.2, 1.0), m_trim, Vector3.ZERO, "metal")
		box(Vector3(-20.0, 4.1, pz), Vector3(1.0, 8.2, 1.0), m_trim, Vector3.ZERO, "metal")
	box(Vector3(-41.0, 9.4, 0.0), Vector3(0.3, 1.6, 24.0), m_trim, Vector3.ZERO, "metal")   # back rail

	# ---------------------------------------------------------------- smoke hall + bot room (east)
	box(Vector3(23, 2.0, -1.7), Vector3(18, 4.0, 0.4), m_wall)
	box(Vector3(23, 2.0, 1.7), Vector3(18, 4.0, 0.4), m_wall)
	box(Vector3(23, 4.15, 0.0), Vector3(18.4, 0.3, 3.8), m_wall)                 # roof: smoke gets trapped and floods
	box(Vector3(32, 2.0, -4.85), Vector3(0.4, 4.0, 6.7), m_wall)
	box(Vector3(32, 2.0, 4.85), Vector3(0.4, 4.0, 6.7), m_wall)
	box(Vector3(38, 2.0, -8.0), Vector3(12, 4.0, 0.4), m_wall)
	box(Vector3(38, 2.0, 8.0), Vector3(12, 4.0, 0.4), m_wall)
	box(Vector3(44, 2.0, 0.0), Vector3(0.4, 4.0, 16.4), m_wall)
	for lx in [18.0, 24.0, 30.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.65)
		l.omni_range = 9.0
		l.light_energy = 2.2
		root.add_child(l)
		l.position = Vector3(lx, 3.4, 0)
	var l2 := OmniLight3D.new()
	l2.light_color = Color(1.0, 0.9, 0.75)
	l2.omni_range = 14.0
	l2.light_energy = 2.5
	root.add_child(l2)
	l2.position = Vector3(38, 3.5, 0)
	prop("crate", Vector3(36.0, 0.41, 5.0))
	prop("crate", Vector3(36.0, 0.41, -5.5))
	prop("barrel", Vector3(35.0, 0.46, 2.6))
	bot(Vector3(40, 0, -3.0), 90.0, [], "Bot Delta")
	bot(Vector3(40, 0, 3.0), 90.0, [], "Bot Echo")

	# ---------------------------------------------------------------- office (north): glass windows, cabinets, clutter
	var gz := -24.0
	box(Vector3(-12.25, 2.0, gz), Vector3(3.5, 4.0, 0.4), m_wall)
	box(Vector3(-3.75, 2.0, gz), Vector3(5.5, 4.0, 0.4), m_wall)
	box(Vector3(3.75, 2.0, gz), Vector3(5.5, 4.0, 0.4), m_wall)
	box(Vector3(12.25, 2.0, gz), Vector3(3.5, 4.0, 0.4), m_wall)
	box(Vector3(0, 3.3, gz), Vector3(2.0, 1.4, 0.4), m_wall)                      # door lintel
	for wx in [-8.5, 8.5]:
		box(Vector3(wx, 0.45, gz), Vector3(4.0, 0.9, 0.4), m_wall)
		box(Vector3(wx, 3.3, gz), Vector3(4.0, 1.4, 0.4), m_wall)
		var g := Glass.new()
		g.setup(Vector3(4.0, 1.7, 0.05))
		root.add_child(g)
		g.position = Vector3(wx, 1.75, gz)
	box(Vector3(-14, 2.0, -32), Vector3(0.4, 4.0, 16), m_wall)
	box(Vector3(14, 2.0, -32), Vector3(0.4, 4.0, 16), m_wall)
	box(Vector3(0, 2.0, -40), Vector3(28.4, 4.0, 0.4), m_wall)
	for i in 6:
		prop("cabinet", Vector3(-12.0 + i * 1.6, 0.66, -39.2))
	prop("cabinet", Vector3(-10.0, 1.99, -39.2))
	prop("cabinet", Vector3(-6.8, 1.99, -39.2))
	box(Vector3(8.0, 0.4, -34.0), Vector3(3.0, 0.8, 1.2), m_dark, Vector3.ZERO, "wood")   # desk
	for i in 5:
		prop("crate", Vector3(3.0 + (i % 3) * 0.9, 0.41 + (i / 3) * 0.82, -28.0 - (i % 2) * 0.2))
	for i in 5:
		prop("barrel", Vector3(-9.0 + i * 0.9, 0.46, -27.5))
	bot(Vector3(-8.0, 0, -31.0), 0.0, [Vector3(-8, 0, -31), Vector3(-3, 0, -35)], "Bot Foxtrot")
	bot(Vector3(8.0, 0, -37.0), 180.0, [], "Bot Golf")

	# ---------------------------------------------------------------- patrolling bots in the central lane
	bot(Vector3(-10, 0, -16), 0.0, [Vector3(-10, 0, -16), Vector3(10, 0, -16)], "Bot Alpha")
	bot(Vector3(10, 0, -19), 0.0, [Vector3(10, 0, -19), Vector3(-10, 0, -19)], "Bot Bravo")
	bot(Vector3(-10, 0, -9), 0.0, [Vector3(-10, 0, -9), Vector3(3, 0, -9)], "Bot Charlie")

	# ---------------------------------------------------------------- teleport pads (E)
	pad(Vector3(-3.0, 0.0, 37.0), "SURF RAMPS  [E]", Vector3(-38.0, 8.9, 10.5), 0.0, Vector3(0, 0, -7.0))
	pad(Vector3(-38.0, 8.63, 9.0), "BACK TO SPAWN  [E]", Vector3(0, 0.1, 40), 0.0, Vector3.ZERO)
	pad(Vector3(-21.6, 8.63, 9.0), "BACK TO SPAWN  [E]", Vector3(0, 0.1, 40), 0.0, Vector3.ZERO)
	pad(Vector3(3.0, 0.0, 37.0), "SMOKE HALL  [E]", Vector3(12.0, 0.1, 0.0), -90.0, Vector3.ZERO)
