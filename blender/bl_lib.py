"""Small modelling / material / animation helpers for the CS:G demo (runs inside Blender / bpy)."""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.normpath(os.path.join(HERE, "..", "assets", "textures_src"))
FPS = 60


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.unit_settings.system = 'METRIC'
    return sc


# ------------------------------------------------------------------ materials
def _img(nodes, name, colorspace):
    n = nodes.new("ShaderNodeTexImage")
    n.image = bpy.data.images.load(os.path.join(TEX, name), check_existing=True)
    n.image.colorspace_settings.name = colorspace
    return n


def pbr_material(name, tex=None, color=(0.5, 0.5, 0.5, 1.0), rough=0.5, metal=0.0):
    """Principled material. With `tex` it wires albedo/normal/ORM image sets (exports cleanly to glTF)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    m.diffuse_color = color if tex is None else (0.25, 0.25, 0.25, 1)   # viewport/workbench preview colour
    if tex is None:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        return m
    a = _img(nt.nodes, f"{tex}_albedo.png", "sRGB")
    nrm = _img(nt.nodes, f"{tex}_normal.png", "Non-Color")
    orm = _img(nt.nodes, f"{tex}_orm.png", "Non-Color")
    nt.links.new(a.outputs["Color"], bsdf.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    return m


# ------------------------------------------------------------------ geometry
def _finish(name, bm, mat, tpm, smooth_angle=35.0, collection=None):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(ob)
    if mat is not None:
        me.materials.append(mat)
    box_uv(ob, tpm)
    smooth(ob, smooth_angle)
    return ob


def box_uv(ob, tpm):
    """Box-project UVs in the object's *current world* space so textures run continuously across parts."""
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    uvl = bm.loops.layers.uv.verify()
    mw = ob.matrix_world
    m3 = mw.to_3x3()
    for f in bm.faces:
        n = m3 @ f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            p = mw @ l.vert.co
            u, v = ((p.y, p.z), (p.x, p.z), (p.x, p.y))[ax]
            l[uvl].uv = (u * tpm, v * tpm)
    bm.to_mesh(me); bm.free()


def smooth(ob, angle=35.0):
    for p in ob.data.polygons:
        p.use_smooth = True
    try:
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.selected_objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    except Exception as e:  # older/newer API: fall back to flat shading (still looks fine for hard-surface)
        print("smooth_by_angle unavailable:", e)
        for p in ob.data.polygons:
            p.use_smooth = False


def _xf(bm, verts, loc, rot):
    if rot != (0, 0, 0):
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler([math.radians(a) for a in rot], 'XYZ').to_matrix(), verts=verts)
    bmesh.ops.translate(bm, vec=loc, verts=verts)


def _bevel(bm, verts, w):
    if w <= 0:
        return
    edges = list({e for v in verts for e in v.link_edges})
    bmesh.ops.bevel(bm, geom=edges, offset=w, segments=2, affect='EDGES', profile=0.6, clamp_overlap=True)


class Parts:
    """Accumulate primitives into ONE mesh object (single material)."""

    def __init__(self):
        self.bm = bmesh.new()

    def box(self, size, loc, rot=(0, 0, 0), bevel=0.003):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = r["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=vs)
        _xf(self.bm, vs, loc, rot)
        _bevel(self.bm, vs, bevel)
        return self

    def cyl(self, r, length, loc, axis='Y', r2=None, seg=14, rot=(0, 0, 0), bevel=0.0):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg,
                                    radius1=r, radius2=(r if r2 is None else r2), depth=length)
        vs = res["verts"]
        if axis == 'Y':
            bmesh.ops.rotate(self.bm, cent=(0, 0, 0), matrix=Euler((math.radians(-90), 0, 0)).to_matrix(), verts=vs)
        elif axis == 'X':
            bmesh.ops.rotate(self.bm, cent=(0, 0, 0), matrix=Euler((0, math.radians(90), 0)).to_matrix(), verts=vs)
        _xf(self.bm, vs, loc, rot)
        _bevel(self.bm, vs, bevel)
        return self

    def ell(self, radii, loc, rot=(0, 0, 0), seg=12, rings=8):
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=rings, radius=1.0)
        vs = res["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(radii), verts=vs)
        _xf(self.bm, vs, loc, rot)
        return self

    def limb(self, p0, p1, r0, r1, seg=12):
        """Tapered cylinder between two points (forearms, arms, legs)."""
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg,
                                    radius1=r0, radius2=r1, depth=d.length)
        vs = res["verts"]
        # cone axis is +Z, base at -Z -> rotate to d, move base to p0
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        bmesh.ops.rotate(self.bm, cent=(0, 0, 0), matrix=q.to_matrix(), verts=vs)
        bmesh.ops.translate(self.bm, vec=(p0 + p1) * 0.5, verts=vs)
        return self

    def build(self, name, mat, tpm=3.0, smooth_angle=35.0, collection=None):
        return _finish(name, self.bm, mat, tpm, smooth_angle, collection)


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def set_pivot(ob, pivot):
    """Move the object's origin to `pivot` (world) without moving the geometry."""
    pivot = Vector(pivot)
    ob.data.transform(Matrix.Translation(-pivot))
    ob.location = pivot


def empty(name, loc=(0, 0, 0), parent=None, size=0.02):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'PLAIN_AXES'
    e.empty_display_size = size
    e.location = loc
    bpy.context.scene.collection.objects.link(e)
    if parent:
        e.parent = parent
    return e


# ------------------------------------------------------------------ animation
class Clip:
    """Keyframes (seconds) for a set of objects, pushed to one NLA track named `name`.
    The glTF exporter (NLA_TRACKS mode) merges same-named tracks of all objects into ONE animation."""

    def __init__(self, name, duration):
        self.name = name
        self.duration = duration
        self.keys = {}   # obj -> [(t, d, r)]

    def key(self, ob, t, d=(0, 0, 0), r=(0, 0, 0)):
        self.keys.setdefault(ob, []).append((t, d, r))
        return self

    def bake(self, rest):
        """rest: dict obj -> rest location (Vector). Objects not keyed get rest keys at both ends."""
        f = lambda t: int(round(t * FPS))
        for ob in list(rest.keys()):
            ks = self.keys.get(ob, [])
            if not ks or ks[0][0] > 0:
                ks.insert(0, (0.0, (0, 0, 0), (0, 0, 0)))
            if ks[-1][0] < self.duration:
                ks.append((self.duration, (0, 0, 0), (0, 0, 0)))
            self.keys[ob] = ks
        for ob, ks in self.keys.items():
            ad = ob.animation_data_create()
            act = bpy.data.actions.new(f"{self.name}__{ob.name}")
            ad.action = act
            base = rest.get(ob, Vector(ob.location))
            for (t, d, r) in sorted(ks, key=lambda k: k[0]):
                ob.location = base + Vector(d)
                ob.rotation_euler = Euler([math.radians(a) for a in r], 'XYZ')
                ob.keyframe_insert("location", frame=f(t))
                ob.keyframe_insert("rotation_euler", frame=f(t))
            tr = ad.nla_tracks.new()
            tr.name = self.name
            st = tr.strips.new(self.name, 0, act)
            st.name = self.name
            ad.action = None
            ob.location = base
            ob.rotation_euler = (0, 0, 0)
        return self


def export_glb(path, extra=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    kw = dict(filepath=path, export_format='GLB', export_apply=True, export_yup=True,
              export_cameras=False, export_lights=False, export_image_format='AUTO',
              export_animations=True, export_animation_mode='NLA_TRACKS',
              export_force_sampling=True, export_optimize_animation_size=False)
    if extra:
        kw.update(extra)
    bpy.ops.export_scene.gltf(**kw)
    print("exported", path, os.path.getsize(path) // 1024, "KB")


def preview(path, loc, target, lens=50, res=(900, 700), size=None):
    """Quick Workbench render (textured) so models can be eyeballed without a GPU."""
    sc = bpy.context.scene
    cam = bpy.data.objects.new("PCam", bpy.data.cameras.new("PCam"))
    sc.collection.objects.link(cam)
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    sc.camera = cam
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'TEXTURE'
    sc.display.shading.show_cavity = False
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    sc.world = bpy.data.worlds.new("W") if sc.world is None else sc.world
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def pose_preview(clip_name, t, path, loc, target, lens=40, res=(900, 700)):
    """Mute all NLA tracks except `clip_name`, jump to time t, render a still."""
    sc = bpy.context.scene
    for ob in bpy.data.objects:
        if ob.animation_data:
            for tr in ob.animation_data.nla_tracks:
                tr.mute = (tr.name != clip_name)
    sc.frame_set(int(round(t * FPS)))
    preview(path, loc, target, lens=lens, res=res)
    for ob in bpy.data.objects:
        if ob.animation_data:
            for tr in ob.animation_data.nla_tracks:
                tr.mute = False
    sc.frame_set(0)
