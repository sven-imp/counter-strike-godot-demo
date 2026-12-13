"""First-person grenade viewmodels (HE, smoke, molotov) + the molotov world prop.

Nodes (each GLB): ViewRoot > Grenade, Pin (HE/smoke), ArmR (holds the grenade), ArmL (pulls the pin / lights the rag),
Wick (empty at the molotov rag tip). Clip `throw` 0.95 s: raise (0-0.28), pin pull / light (0.28-0.50),
wind-up (0.50-0.68), RELEASE at 0.68 s (game spawns the projectile), follow-through, drop.
Blender axes as in build_weapon.py: +Y forward, +Z up, +X right.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_lib import *

ROOT = os.path.normpath(os.path.join(HERE, ".."))
GC = Vector((0.045, 0.17, -0.070))        # grenade centre in the right hand


def finger(parts, pts, radii):
    for i in range(len(pts) - 1):
        parts.limb(pts[i], pts[i + 1], radii[i], radii[i + 1], seg=10)
    for p, r in zip(pts, radii):
        parts.ell((r, r, r), p, seg=10, rings=6)


def grenade_mesh(kind, centre, mats):
    """Returns the grenade body+fittings as one object (and the pin object for HE/smoke)."""
    c = Vector(centre)
    p = Parts(); q = Parts(); extra = None
    if kind == "he":
        p.ell((0.033, 0.033, 0.045), c, seg=18, rings=12)
        for k in range(-2, 3):                                            # segmented "pineapple" ridges
            p.cyl(0.0345, 0.004, c + Vector((0, 0, k * 0.017)), axis='Z', seg=18)
        q.cyl(0.012, 0.022, c + Vector((0, 0, 0.050)), axis='Z', seg=12)  # fuse head
        q.box((0.009, 0.014, 0.080), c + Vector((0.032, 0, 0.012)), rot=(0, -6, 0), bevel=0.001)   # spoon
        q.cyl(0.0035, 0.034, c + Vector((0, 0, 0.045)), axis='X', seg=8)  # pin shaft through the head
    elif kind == "smoke":
        p.cyl(0.028, 0.118, c, axis='Z', seg=24, bevel=0.002)
        p.cyl(0.0295, 0.022, c + Vector((0, 0, 0.018)), axis='Z', seg=24)  # painted band
        q.cyl(0.015, 0.026, c + Vector((0, 0, 0.070)), axis='Z', seg=12)
        q.box((0.009, 0.014, 0.085), c + Vector((0.030, 0, 0.026)), bevel=0.001)
        q.cyl(0.0035, 0.034, c + Vector((0, 0, 0.070)), axis='X', seg=8)
    else:   # molotov: glass bottle, rag stuffed in the neck
        p.cyl(0.029, 0.110, c, axis='Z', seg=20, bevel=0.003)
        p.cyl(0.029, 0.020, c + Vector((0, 0, 0.060)), axis='Z', r2=0.012, seg=20)     # shoulder
        p.cyl(0.012, 0.070, c + Vector((0, 0, 0.100)), axis='Z', seg=14)               # neck
        p.cyl(0.0140, 0.008, c + Vector((0, 0, 0.138)), axis='Z', seg=14)              # lip
        q.cyl(0.0085, 0.060, c + Vector((0, 0, 0.158)), axis='Z', r2=0.0045, seg=10)   # rag
        q.cyl(0.0125, 0.020, c + Vector((0, 0, 0.100)), axis='Z', seg=12)              # label band
    body = p.build("GBody", mats["body"], tpm=6)
    fit = q.build("GFit", mats["fit"], tpm=6)
    ob = join([body, fit], "Grenade")
    pin = None
    if kind != "molotov":
        top = Vector((0, 0, 0.050 if kind == "he" else 0.070))
        r = Parts()
        r.cyl(0.013, 0.003, c + top + Vector((-0.024, 0, 0)), axis='Y', seg=14)        # pull ring
        r.cyl(0.0065, 0.004, c + top + Vector((-0.024, 0, 0)), axis='Y', seg=10)
        r.cyl(0.0030, 0.030, c + top + Vector((-0.006, 0, 0)), axis='X', seg=8)        # pin
        pin = r.build("Pin", mats["fit"], tpm=6)
    return ob, pin


def build(kind, out_name):
    reset_scene()
    glove = pbr_material("Glove", "glove")
    sleeve = pbr_material("Sleeve", "cloth")
    steel = pbr_material("GrenadeSteel", "metal")
    if kind == "he":
        mats = dict(body=pbr_material("HEBody", color=(0.11, 0.16, 0.08, 1), rough=0.45, metal=0.35), fit=steel)
    elif kind == "smoke":
        mats = dict(body=pbr_material("SmokeBody", color=(0.58, 0.60, 0.62, 1), rough=0.45, metal=0.45), fit=steel)
    else:
        mats = dict(body=pbr_material("Glass", color=(0.10, 0.30, 0.13, 1), rough=0.10, metal=0.0),
                    fit=pbr_material("Rag", "cloth"))
    grenade, pin = grenade_mesh(kind, GC, mats)

    # right hand cradles the grenade from below/behind, fingers wrap over the body
    rh = Parts()
    rh.ell((0.030, 0.036, 0.022), (0.040, 0.128, -0.100), rot=(-15, 0, 0))                        # palm
    rh.ell((0.022, 0.026, 0.018), (0.034, 0.100, -0.105))                                         # heel
    for i in range(4):
        y = 0.140 + i * 0.0165
        finger(rh, [(0.072, y, -0.105), (0.080, y, -0.068), (0.064, y, -0.030), (0.040, y, -0.022)],
               [0.0096 - i * 0.0004, 0.0090 - i * 0.0004, 0.0083 - i * 0.0004, 0.0076 - i * 0.0004])
    finger(rh, [(0.012, 0.130, -0.100), (0.008, 0.150, -0.070), (0.020, 0.170, -0.040)], [0.0112, 0.0100, 0.0088])
    hand_r = rh.build("HandR_mesh", glove, tpm=4)
    rs = Parts().limb((0.040, 0.100, -0.110), (0.140, -0.360, -0.360), 0.024, 0.042)
    rs.limb((0.040, 0.096, -0.108), (0.040, 0.075, -0.112), 0.029, 0.029)
    arm_r = join([hand_r, rs.build("SleeveR_mesh", sleeve, tpm=2.5)], "ArmR")
    set_pivot(arm_r, (0.14, -0.36, -0.36))

    # left hand: pinches the pull ring (HE/smoke) or holds the rag out (molotov)
    target = GC + (Vector((-0.024, 0, 0.050 if kind == "he" else 0.070)) if kind != "molotov" else Vector((-0.04, 0, 0.12)))
    lh = Parts()
    lh.ell((0.020, 0.026, 0.018), target + Vector((-0.032, -0.010, -0.018)), rot=(0, 0, 20))
    finger(lh, [target + Vector((-0.040, 0.010, -0.010)), target + Vector((-0.020, 0.016, -0.004)), target + Vector((-0.008, 0.008, 0.0))],
           [0.0085, 0.0076, 0.0068])                                                               # index hooks the ring
    finger(lh, [target + Vector((-0.040, -0.010, -0.014)), target + Vector((-0.022, -0.006, -0.010)), target + Vector((-0.010, -0.002, -0.002))],
           [0.0098, 0.0085, 0.0075])                                                               # thumb
    for k in range(3):
        finger(lh, [target + Vector((-0.044, 0.0 + k * 0.012, -0.024)), target + Vector((-0.030, 0.006 + k * 0.012, -0.034)), target + Vector((-0.020, 0.008 + k * 0.012, -0.030))],
               [0.0090, 0.0082, 0.0074])                                                           # curled fingers
    hand_l = lh.build("HandL_mesh", glove, tpm=4)
    ls = Parts().limb(tuple(target + Vector((-0.050, -0.020, -0.030))), (-0.200, -0.320, -0.330), 0.024, 0.042)
    arm_l = join([hand_l, ls.build("SleeveL_mesh", sleeve, tpm=2.5)], "ArmL")
    set_pivot(arm_l, (-0.20, -0.32, -0.33))

    root = empty("ViewRoot", (0, 0, 0), size=0.05)
    objs = [grenade, arm_r, arm_l] + ([pin] if pin else [])
    for ob in objs:
        ob.parent = root
    empty("Wick", tuple(GC + Vector((0, 0, 0.190))), parent=root)
    rest = {root: Vector((0, 0, 0)), grenade: Vector(grenade.location), arm_r: Vector(arm_r.location), arm_l: Vector(arm_l.location)}
    if pin:
        rest[pin] = Vector(pin.location)

    # ---------------------------------------------------------------- throw (0.95 s)
    c = Clip("throw", 0.95)
    def gk(t, d, r=(0, 0, 0)):                 # grenade + throwing hand always move together
        c.key(grenade, t, d, r); c.key(arm_r, t, d, r)
    gk(0.0, (0.02, -0.05, -0.32))
    gk(0.20, (0.0, 0.005, 0.012)); gk(0.28, (0.0, 0.0, 0.0))
    gk(0.50, (0.0, 0.0, 0.0))
    gk(0.60, (0.03, -0.075, 0.035)); gk(0.68, (0.045, -0.130, 0.060))                 # wind-up
    gk(0.74, (0.0, 0.230, 0.070)); gk(0.80, (-0.01, 0.250, 0.0))                       # release + follow-through
    gk(0.95, (-0.02, 0.18, -0.34))
    c.key(root, 0.0, (0, 0, 0), (-18, 5, 6)); c.key(root, 0.28, (0, 0, 0), (2, 0, 0)); c.key(root, 0.52)
    c.key(root, 0.68, (0, -0.012, 0.004), (7, 5, -6)); c.key(root, 0.74, (0, 0.012, 0.0), (-9, -4, 5)); c.key(root, 0.95)
    if kind == "molotov":
        c.key(arm_l, 0.0, (-0.06, -0.10, -0.30)); c.key(arm_l, 0.25, (-0.01, -0.02, -0.02))
        c.key(arm_l, 0.40, (0.0, 0.0, 0.0)); c.key(arm_l, 0.52, (0.0, 0.0, 0.0))
    else:
        c.key(arm_l, 0.0, (-0.06, -0.10, -0.30)); c.key(arm_l, 0.28, (0.0, 0.0, 0.0))
        c.key(arm_l, 0.34, (0.0, 0.0, 0.0)); c.key(arm_l, 0.44, (-0.075, 0.005, 0.01))
        pass
    c.key(arm_l, 0.54, (-0.09, -0.01, -0.06) if kind != "molotov" else (0.0, 0.0, 0.0))
    c.key(arm_l, 0.70, (-0.10, -0.06, -0.40)); c.key(arm_l, 0.95, (-0.10, -0.06, -0.40))
    if pin:       # the pin rides with the pulling hand then falls away
        c.key(pin, 0.34); c.key(pin, 0.44, (-0.075, 0.005, 0.01)); c.key(pin, 0.54, (-0.09, -0.01, -0.06))
        c.key(pin, 0.70, (-0.10, -0.06, -0.40)); c.key(pin, 0.95, (-0.10, -0.06, -0.40))
    c.bake(rest)

    export_glb(os.path.join(ROOT, "assets", "models", out_name))
    preview(os.path.join(HERE, f"preview_vm_{kind}.png"), (0.45, -0.35, 0.25), (0.03, 0.14, -0.05), lens=40, res=(600, 500))
    pose_preview("throw", 0.40, os.path.join(HERE, f"preview_vm_{kind}_pin.png"), (0.45, -0.35, 0.25), (0.0, 0.14, -0.04), lens=40, res=(600, 500))


for k in ("he", "smoke", "molotov"):
    build(k, f"vm_{k}.glb")

# ---------------------------------------------------------------- molotov world prop (origin at centre)
reset_scene()
glass = pbr_material("Glass", color=(0.10, 0.30, 0.13, 1), rough=0.10)
rag = pbr_material("Rag", "cloth")
g, _ = grenade_mesh("molotov", (0, 0, -0.05), dict(body=glass, fit=rag))
g.scale = (1.3, 1.3, 1.3)
bpy.context.view_layer.objects.active = g
g.select_set(True)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
export_glb(os.path.join(ROOT, "assets", "models", "grenade_molotov.glb"), dict(export_animations=False))
preview(os.path.join(HERE, "preview_molotov.png"), (0.25, -0.3, 0.12), (0, 0, 0.0), lens=60, res=(400, 400))
