extends Node3D
## Voxel smoke (CS2 style). A flood-fill from the grenade expands through *open* voxels only (it hugs walls,
## pours through doorways, fills corridors) until its volume budget is used. Density lives in a 3D grid that
## is uploaded as ImageTexture3D to a FogVolume shader. Bullets carve holes along their ray; HE blasts clear spheres;
## holes slowly refill. Cloud fades out after ~18 s.

const Util = preload("res://scripts/util.gd")

const VOX := 0.6
const GX := 24
const GY := 10
const GZ := 24
const N := GX * GY * GZ
const BUDGET := 950          # voxels (~205 m^3)
const PER_TICK := 14         # flood-fill voxels per physics tick (66 Hz) -> blooms in ~1 s
const LIFETIME := 18.0
const FADE := 3.0

var origin: Vector3
var solid: PackedByteArray = PackedByteArray()     # 0 unknown, 1 free, 2 solid
var visited: PackedByteArray = PackedByteArray()
var dens: PackedFloat32Array = PackedFloat32Array()
var hole_until: PackedFloat32Array = PackedFloat32Array()
var cells: PackedInt32Array = PackedInt32Array()
var frontier: PackedInt32Array = PackedInt32Array()
var head: int = 0
var age: float = 0.0
var active: bool = false

var _fog: FogVolume
var _mat: ShaderMaterial
var _tex: ImageTexture3D
var _box: BoxShape3D
var _query: PhysicsShapeQueryParameters3D
var _dirty: bool = true
var _upl: float = 0.0
static var _noise: NoiseTexture3D


static func _noise_tex() -> NoiseTexture3D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.07
		fn.fractal_octaves = 3
		var nt := NoiseTexture3D.new()
		nt.width = 32
		nt.height = 32
		nt.depth = 32
		nt.seamless = true
		nt.noise = fn
		_noise = nt
	return _noise


const DIRS: Array = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


func start(pos: Vector3) -> void:
	add_to_group("smoke")
	origin = Vector3(pos.x - GX * VOX * 0.5, pos.y - 1.2, pos.z - GZ * VOX * 0.5)
	solid.resize(N)
	visited.resize(N)
	dens.resize(N)
	hole_until.resize(N)
	_box = BoxShape3D.new()
	_box.size = Vector3.ONE * 0.5
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _box
	_query.collision_mask = 1
	_query.collide_with_areas = false

	_fog = FogVolume.new()
	_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_fog.size = Vector3(GX, GY, GZ) * VOX
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/smoke.gdshader")
	_mat.set_shader_parameter("vol_origin", origin)
	_mat.set_shader_parameter("vol_size", _fog.size)
	_mat.set_shader_parameter("noise_tex", _noise_tex())
	_fog.material = _mat
	add_child(_fog)
	_fog.global_position = origin + _fog.size * 0.5
	_upload()

	var c := _cell_of(pos + Vector3.UP * 0.15)
	c.x = clampi(c.x, 0, GX - 1)
	c.y = clampi(c.y, 0, GY - 1)
	c.z = clampi(c.z, 0, GZ - 1)
	var i := _idx(c.x, c.y, c.z)
	visited[i] = 1
	frontier.append(i)
	active = true


func _idx(x: int, y: int, z: int) -> int:
	return x + GX * (y + GY * z)


func _cell_of(p: Vector3) -> Vector3i:
	var l := (p - origin) / VOX
	return Vector3i(floori(l.x), floori(l.y), floori(l.z))


func _center(x: int, y: int, z: int) -> Vector3:
	return origin + (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)) * VOX


func _is_free(i: int, x: int, y: int, z: int) -> bool:
	if solid[i] == 0:
		_query.transform = Transform3D(Basis.IDENTITY, _center(x, y, z))
		var hits := get_world_3d().direct_space_state.intersect_shape(_query, 1)
		solid[i] = 2 if hits.size() > 0 else 1
	return solid[i] == 1


func _physics_process(dt: float) -> void:
	if not active:
		return
	age += dt
	# ---- flood fill through open space
	var steps := 0
	while steps < PER_TICK and head < frontier.size() and cells.size() < BUDGET:
		var i := frontier[head]
		head += 1
		steps += 1
		cells.append(i)
		var x := i % GX
		var y := (i / GX) % GY
		var z := i / (GX * GY)
		for d in DIRS:
			var nx: int = x + d.x
			var ny: int = y + d.y
			var nz: int = z + d.z
			if nx < 0 or ny < 0 or nz < 0 or nx >= GX or ny >= GY or nz >= GZ:
				continue
			var ni := _idx(nx, ny, nz)
			if visited[ni] == 1:
				continue
			visited[ni] = 1
			if _is_free(ni, nx, ny, nz):
				frontier.append(ni)
	# ---- density: grow, fade, refill holes
	var now := Time.get_ticks_msec() / 1000.0
	var fade := clampf((LIFETIME - age) / FADE, 0.0, 1.0)
	for i in cells:
		var d := dens[i]
		var tgt := fade
		var rate := 2.6
		if hole_until[i] > 0.0:
			rate = 0.5
			if now < hole_until[i]:
				tgt = 0.0
		var nd := move_toward(d, tgt, rate * dt)
		if nd != d:
			dens[i] = nd
			_dirty = true
	_upl += dt
	if _dirty and _upl > 0.06:
		_upl = 0.0
		_dirty = false
		_upload()
	if age > LIFETIME:
		queue_free()


func _upload() -> void:
	var bytes := PackedByteArray()
	bytes.resize(N)
	for i in cells:
		bytes[i] = int(clampf(dens[i], 0.0, 1.0) * 255.0)
	var imgs: Array[Image] = []
	var sl := GX * GY
	for z in GZ:
		imgs.append(Image.create_from_data(GX, GY, false, Image.FORMAT_R8, bytes.slice(z * sl, (z + 1) * sl)))
	if _tex == null:
		_tex = ImageTexture3D.new()
		_tex.create(Image.FORMAT_R8, GX, GY, GZ, false, imgs)
		_mat.set_shader_parameter("density_tex", _tex)
	else:
		_tex.update(imgs)


# ------------------------------------------------------------------ interaction
func clear_segment(a: Vector3, b: Vector3) -> void:
	if not active:
		return
	var aabb := AABB(origin, Vector3(GX, GY, GZ) * VOX)
	var length := a.distance_to(b)
	var steps := mini(int(length / 0.3) + 1, 600)
	for s in steps + 1:
		var p := a.lerp(b, float(s) / float(steps))
		if aabb.has_point(p):
			_hole_at(p, 0.55, 1.8)


func _hole_at(p: Vector3, radius: float, dur: float) -> void:
	var c := _cell_of(p)
	var now := Time.get_ticks_msec() / 1000.0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				var x := c.x + dx
				var y := c.y + dy
				var z := c.z + dz
				if x < 0 or y < 0 or z < 0 or x >= GX or y >= GY or z >= GZ:
					continue
				if _center(x, y, z).distance_to(p) > radius:
					continue
				var i := _idx(x, y, z)
				if visited[i] == 1 and solid[i] == 1:
					dens[i] = 0.0
					hole_until[i] = now + dur
					_dirty = true


func clear_sphere(p: Vector3, r: float, dur: float = 4.5) -> void:
	if not active:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for i in cells:
		var x := i % GX
		var y := (i / GX) % GY
		var z := i / (GX * GY)
		if _center(x, y, z).distance_to(p) < r:
			dens[i] = 0.0
			hole_until[i] = now + dur
			_dirty = true
