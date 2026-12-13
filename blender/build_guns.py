"""Pistol, SMG, pump shotgun and bolt-action sniper viewmodels (original designs, procedural Blender).

Same conventions as build_weapon.py: +Y forward / +Z up / +X right, mirrored layout (action on the LEFT),
nodes ViewRoot, Bolt (moving part: slide / charging handle / pump / bolt), Mag (not on the shotgun),
ArmR, ArmL, Muzzle, EjectPort.  Clips (60 fps): idle 3 s loop, draw, fire (= cycle time), reload.
Output: assets/models/wp_{pistol,smg,shotgun,sniper}.glb
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_lib import *

ROOT = os.path.normpath(os.path.join(HERE, ".."))
V = Vector


def finger(parts, pts, radii):
    for i in range(len(pts) - 1):
        parts.limb(pts[i], pts[i + 1], radii[i], radii[i + 1], seg=10)
    for p, r in zip(pts, radii):
        parts.ell((r, r, r), p, seg=10, rings=6)


def mats():
    return dict(
        park=pbr_material("Parkerized", "park"), blued=pbr_material("BluedSteel", "blued"),
        wood=pbr_material("Wood", "wood"), sleeve=pbr_material("Sleeve", "cloth"), glove=pbr_material("Glove", "glove"),
        poly=pbr_material("Polymer", color=(0.035, 0.037, 0.04, 1), rough=0.55),
        olive=pbr_material("Olive", color=(0.13, 0.16, 0.10, 1), rough=0.6),
        dark=pbr_material("PortDark", color=(0.01, 0.01, 0.012, 1), rough=0.9),
        lens=pbr_material("Lens", color=(0.02, 0.05, 0.10, 1), rough=0.05, metal=0.3))


def right_hand(M, o):
    """Right hand on a pistol grip (AK grip layout shifted by o)."""
    o = V(o)
    rh = Parts()
    rh.ell((0.019, 0.032, 0.040), V((0.016, -0.082, -0.074)) + o, rot=(-20, 0, 0))
    rh.ell((0.017, 0.026, 0.020), V((0.010, -0.100, -0.050)) + o, rot=(-20, 0, 0))
    for i in range(4):
        z = -0.058 - i * 0.0185
        pts = [V(p) + o for p in [(0.022, -0.076, z), (0.021, -0.052, z - 0.002), (0.002, -0.044, z - 0.004), (-0.011, -0.056, z - 0.006)]]
        finger(rh, pts, [0.0098 - i * 0.0004, 0.0090 - i * 0.0004, 0.0082 - i * 0.0004, 0.0072 - i * 0.0004])
    finger(rh, [V(p) + o for p in [(0.012, -0.100, -0.042), (0.020, -0.084, -0.030), (0.016, -0.066, -0.020)]], [0.0108, 0.0098, 0.0085])
    hand = rh.build("HandR_mesh", M["glove"], tpm=4)
    far = V((0.13, -0.46, -0.35)) + o
    rs = Parts().limb(V((0.020, -0.100, -0.095)) + o, far, 0.024, 0.040)
    rs.limb(V((0.021, -0.090, -0.090)) + o, V((0.026, -0.112, -0.105)) + o, 0.028, 0.028)
    arm = join([hand, rs.build("SleeveR_mesh", M["sleeve"], tpm=2.5)], "ArmR")
    set_pivot(arm, far)
    return arm


def left_hand(M, o):
    """Left hand cupping under the front furniture (AK layout shifted by o)."""
    o = V(o)
    lh = Parts()
    lh.ell((0.030, 0.040, 0.019), V((0.004, 0.245, -0.050)) + o)
    lh.ell((0.020, 0.030, 0.016), V((0.000, 0.210, -0.056)) + o)
    for i in range(4):
        y = 0.225 + i * 0.0185
        pts = [V(p) + o for p in [(-0.012, y, -0.054), (0.022, y, -0.052), (0.034, y, -0.032), (0.028, y, -0.010), (0.016, y, 0.0)]]
        finger(lh, pts, [0.0102 - i * 0.0004, 0.0096 - i * 0.0004, 0.0090 - i * 0.0004, 0.0082 - i * 0.0004, 0.0074 - i * 0.0004])
    finger(lh, [V(p) + o for p in [(-0.012, 0.212, -0.046), (-0.026, 0.232, -0.026), (-0.024, 0.262, -0.008)]], [0.0115, 0.0100, 0.0085])
    hand = lh.build("HandL_mesh", M["glove"], tpm=4)
    far = V((-0.18, -0.43, -0.33)) + o
    ls = Parts().limb(V((-0.006, 0.195, -0.060)) + o, far, 0.024, 0.042)
    ls.limb(V((-0.007, 0.205, -0.058)) + o, V((-0.010, 0.175, -0.067)) + o, 0.029, 0.029)
    arm = join([hand, ls.build("SleeveL_mesh", M["sleeve"], tpm=2.5)], "ArmL")
    set_pivot(arm, far)
    return arm


def grip_box(p, mat, tpm=3.5):
    p.box((0.034, 0.045, 0.100), (0, -0.074, -0.082), rot=(-20, 0, 0), bevel=0.008)
    p.ell((0.018, 0.030, 0.040), (0, -0.074, -0.078), rot=(-20, 0, 0))


# ================================================================== gun geometry
def g_pistol(M):
    fr = Parts()
    fr.box((0.030, 0.19, 0.026), (0, -0.005, -0.020), bevel=0.004)
    fr.box((0.032, 0.05, 0.008), (0, 0.06, -0.040), bevel=0.002)                       # accessory rail
    fr.box((0.026, 0.060, 0.006), (0, 0.030, -0.054), bevel=0.0015)                    # trigger guard bottom
    fr.box((0.026, 0.006, 0.030), (0, 0.060, -0.040), bevel=0.0015)                    # guard front
    fr.box((0.006, 0.006, 0.022), (0, 0.012, -0.042), rot=(-15, 0, 0), bevel=0.001)    # trigger
    grip_box(fr, None)
    fr.box((0.036, 0.052, 0.008), (0, -0.088, -0.140), rot=(-20, 0, 0), bevel=0.002)   # butt plate
    frame = fr.build("fr", M["poly"], tpm=4)
    bl = Parts()
    bl.cyl(0.0078, 0.016, (0, 0.108, 0.012), axis='Y', seg=14)                           # muzzle
    bl.box((0.003, 0.003, 0.012), (0, 0.095, 0.036), bevel=0.0005)
    barrel = bl.build("bar", M["blued"], tpm=4)
    port = Parts().box((0.004, 0.05, 0.012), (-0.0145, -0.005, 0.024), bevel=0.001).build("port", M["dark"], tpm=1)
    rec = join([frame, barrel, port], "Receiver")
    sl = Parts()
    sl.box((0.028, 0.215, 0.034), (0, 0.004, 0.012), bevel=0.005)
    for i in range(6):                                                                    # rear serrations
        sl.box((0.030, 0.003, 0.028), (0, -0.075 + i * 0.007, 0.014), bevel=0.0005)
    sl.box((0.012, 0.010, 0.009), (0, -0.098, 0.034), bevel=0.001)                         # rear sight
    sl.box((0.004, 0.006, 0.008), (0, 0.108, 0.034), bevel=0.0005)                         # front sight
    slide = sl.build("Bolt", M["park"], tpm=4)
    mg = Parts().box((0.024, 0.042, 0.085), (0, -0.064, -0.128), rot=(-3, 0, 0), bevel=0.003)
    mg.box((0.028, 0.048, 0.008), (0, -0.066, -0.172), bevel=0.002)
    mag = mg.build("Mag", M["blued"], tpm=4)
    set_pivot(mag, (0, -0.064, -0.090))
    return dict(rec=rec, bolt=slide, mag=mag, muzzle=(0, 0.116, 0.012), eject=(-0.014, -0.02, 0.024),
                rh=(0, 0.009, -0.004), lh=(-0.008, -0.233, -0.040), bolt_travel=0.060)


def g_smg(M):
    rp = Parts()
    rp.box((0.036, 0.26, 0.044), (0, 0, 0), bevel=0.004)
    rp.box((0.030, 0.20, 0.010), (0, 0.0, 0.026), bevel=0.003)
    rp.box((0.032, 0.070, 0.040), (0, 0.060, -0.040), bevel=0.003)                        # mag housing
    rp.box((0.008, 0.070, 0.006), (0, -0.040, -0.052), bevel=0.001)
    rp.box((0.006, 0.006, 0.022), (0, -0.015, -0.042), rot=(-18, 0, 0), bevel=0.001)
    rp.box((0.016, 0.030, 0.016), (0, -0.115, 0.036), bevel=0.003)                        # drum rear sight
    rp.cyl(0.011, 0.016, (0, -0.115, 0.050), axis='Y', seg=12)
    for sx in (-0.012, 0.012):                                                            # wire stock
        rp.box((0.005, 0.255, 0.005), (sx, -0.255, 0.004), bevel=0.001)
        rp.box((0.005, 0.255, 0.005), (sx, -0.255, -0.040), bevel=0.001)
    rp.box((0.005, 0.005, 0.048), (0.012, -0.382, -0.018), bevel=0.001)
    rp.box((0.005, 0.005, 0.048), (-0.012, -0.382, -0.018), bevel=0.001)
    rp.box((0.032, 0.014, 0.080), (0, -0.392, -0.020), rot=(-6, 0, 0), bevel=0.003)
    rec = rp.build("r1", M["park"], tpm=3.5)
    hg = Parts()
    hg.box((0.044, 0.150, 0.042), (0, 0.200, -0.004), bevel=0.012)
    for i in range(4):
        hg.box((0.046, 0.006, 0.020), (0, 0.150 + i * 0.030, -0.018), bevel=0.002)
    hg.box((0.034, 0.050, 0.096), (0, -0.074, -0.082), rot=(-20, 0, 0), bevel=0.010)
    hg.ell((0.018, 0.030, 0.040), (0, -0.074, -0.078), rot=(-20, 0, 0))
    hand = hg.build("r2", M["poly"], tpm=3.5)
    bp = Parts()
    bp.cyl(0.0075, 0.140, (0, 0.320, 0.004), axis='Y', seg=14)
    bp.cyl(0.0140, 0.020, (0, 0.368, 0.004), axis='Y', seg=16, bevel=0.001)
    bp.box((0.004, 0.006, 0.020), (0, 0.368, 0.026), bevel=0.0005)
    barrel = bp.build("r3", M["blued"], tpm=3.5)
    port = Parts().box((0.004, 0.06, 0.014), (-0.0185, 0.02, 0.010), bevel=0.001).build("r4", M["dark"], tpm=1)
    rec = join([rec, hand, barrel, port], "Receiver")
    bh = Parts()
    bh.box((0.008, 0.055, 0.012), (-0.022, 0.050, 0.014), bevel=0.002)
    bh.cyl(0.0075, 0.050, (-0.034, 0.060, 0.016), axis='Y', seg=10)
    bh.ell((0.011, 0.011, 0.011), (-0.034, 0.088, 0.016))
    bolt = bh.build("Bolt", M["park"], tpm=3.5)
    mg = Parts()
    for i in range(5):
        mg.box((0.024, 0.040, 0.034), (0, 0.050 + 0.0030 * i * i, -0.050 - i * 0.030), rot=(4.0 * i, 0, 0), bevel=0.003)
    mg.box((0.028, 0.044, 0.008), (0, 0.050 + 0.0030 * 25, -0.050 - 5 * 0.030 + 0.012), rot=(20, 0, 0), bevel=0.002)
    mag = mg.build("Mag", M["blued"], tpm=3.5)
    set_pivot(mag, (0, 0.050, -0.035))
    return dict(rec=rec, bolt=bolt, mag=mag, muzzle=(0, 0.382, 0.004), eject=(-0.020, 0.02, 0.012),
                rh=(0, 0, 0), lh=(0, -0.040, 0.012), bolt_travel=0.070)


def g_shotgun(M):
    rp = Parts()
    rp.box((0.038, 0.20, 0.052), (0, 0, 0), bevel=0.005)
    rp.box((0.030, 0.07, 0.004), (0, 0.020, 0.028), bevel=0.001)
    rp.box((0.008, 0.070, 0.006), (0, -0.040, -0.052), bevel=0.001)                      # trigger guard
    rp.box((0.006, 0.006, 0.022), (0, -0.015, -0.042), rot=(-18, 0, 0), bevel=0.001)
    rp.box((0.032, 0.040, 0.006), (0, 0.040, -0.030), bevel=0.001)                        # loading gate
    rp.box((0.004, 0.012, 0.012), (0.020, -0.030, 0.0), bevel=0.001)                      # safety
    rec = rp.build("r1", M["blued"], tpm=3.5)
    bp = Parts()
    bp.cyl(0.0125, 0.50, (0, 0.350, 0.012), axis='Y', seg=18)
    bp.cyl(0.0115, 0.40, (0, 0.320, -0.020), axis='Y', seg=16)                            # magazine tube
    bp.cyl(0.0135, 0.014, (0, 0.520, -0.020), axis='Y', seg=14)                           # tube cap
    bp.box((0.004, 0.006, 0.014), (0, 0.598, 0.030), bevel=0.0005)                        # bead
    bp.box((0.014, 0.42, 0.004), (0, 0.330, 0.027), bevel=0.0008)                         # vent rib
    barrel = bp.build("r2", M["park"], tpm=3.5)
    wp = Parts()
    wp.box((0.036, 0.240, 0.064), (0, -0.220, -0.020), rot=(-7, 0, 0), bevel=0.010)
    wp.box((0.034, 0.070, 0.092), (0, -0.340, -0.034), rot=(-8, 0, 0), bevel=0.010)
    wp.box((0.034, 0.045, 0.100), (0, -0.074, -0.082), rot=(-20, 0, 0), bevel=0.009)
    wp.ell((0.018, 0.030, 0.040), (0, -0.074, -0.078), rot=(-20, 0, 0))
    wood = wp.build("r3", M["wood"], tpm=3.5)
    port = Parts().box((0.004, 0.060, 0.016), (-0.0195, 0.010, 0.010), bevel=0.001).build("r4", M["dark"], tpm=1)
    rec = join([rec, barrel, wood, port], "Receiver")
    pm = Parts()
    pm.box((0.044, 0.150, 0.040), (0, 0.255, -0.024), bevel=0.011)
    for i in range(6):
        pm.box((0.046, 0.005, 0.030), (0, 0.205 + i * 0.020, -0.026), bevel=0.001)
    pump = pm.build("Bolt", M["wood"], tpm=3.5)
    return dict(rec=rec, bolt=pump, mag=None, muzzle=(0, 0.605, 0.012), eject=(-0.020, 0.01, 0.010),
                rh=(0, 0, 0), lh=(0, 0.015, -0.006), bolt_travel=0.095)


def g_sniper(M):
    rp = Parts()
    rp.box((0.040, 0.280, 0.052), (0, 0.0, -0.004), bevel=0.006)
    rp.box((0.036, 0.20, 0.010), (0, 0.04, 0.030), bevel=0.003)                           # scope rail
    rp.box((0.007, 0.080, 0.008), (0, -0.050, -0.062), bevel=0.001)
    rp.box((0.006, 0.006, 0.022), (0, -0.040, -0.048), rot=(-18, 0, 0), bevel=0.001)
    rec = rp.build("r1", M["olive"], tpm=3.5)
    st = Parts()
    st.box((0.040, 0.300, 0.066), (0, -0.270, -0.022), rot=(-4, 0, 0), bevel=0.012)
    st.box((0.036, 0.130, 0.020), (0, -0.230, 0.020), rot=(-4, 0, 0), bevel=0.008)       # cheek piece
    st.box((0.036, 0.016, 0.100), (0, -0.430, -0.030), rot=(-7, 0, 0), bevel=0.004)
    st.box((0.036, 0.070, 0.050), (0, 0.140, -0.010), bevel=0.010)
    st.box((0.034, 0.045, 0.100), (0, -0.074, -0.082), rot=(-20, 0, 0), bevel=0.009)
    st.ell((0.018, 0.030, 0.040), (0, -0.074, -0.078), rot=(-20, 0, 0))
    stock = st.build("r2", M["olive"], tpm=3.5)
    bp = Parts()
    bp.cyl(0.0105, 0.52, (0, 0.400, 0.006), axis='Y', seg=20)
    bp.cyl(0.0150, 0.060, (0, 0.665, 0.006), axis='Y', seg=20, bevel=0.002)               # muzzle brake
    for k in range(3):
        bp.box((0.0045, 0.008, 0.018), (0.0152, 0.650 + k * 0.016, 0.006), bevel=0.0005)
        bp.box((0.0045, 0.008, 0.018), (-0.0152, 0.650 + k * 0.016, 0.006), bevel=0.0005)
    barrel = bp.build("r3", M["blued"], tpm=3.5)
    sp = Parts()
    sp.cyl(0.0255, 0.300, (0, 0.020, 0.066), axis='Y', seg=24)                            # scope tube
    sp.cyl(0.036, 0.070, (0, 0.185, 0.066), axis='Y', r2=0.0255, seg=24)                  # objective bell
    sp.cyl(0.031, 0.050, (0, -0.150, 0.066), axis='Y', r2=0.0255, seg=24)                 # eyepiece
    sp.cyl(0.0125, 0.020, (0, 0.040, 0.098), axis='Z', seg=14)                            # elevation turret
    sp.cyl(0.0125, 0.020, (0.034, 0.040, 0.066), axis='X', seg=14)                        # windage turret
    for y in (-0.040, 0.100):
        sp.box((0.020, 0.016, 0.044), (0, y, 0.045), bevel=0.002)                          # rings
    scope = sp.build("r4", M["park"], tpm=3.5)
    ln = Parts()
    ln.cyl(0.033, 0.003, (0, 0.2205, 0.066), axis='Y', seg=24)
    ln.cyl(0.027, 0.003, (0, -0.1765, 0.066), axis='Y', seg=24)
    lens = ln.build("r5", M["lens"], tpm=3)
    port = Parts().box((0.004, 0.070, 0.016), (-0.0205, 0.020, 0.012), bevel=0.001).build("r6", M["dark"], tpm=1)
    rec = join([rec, stock, barrel, scope, lens, port], "Receiver")
    bh = Parts()
    bh.cyl(0.0095, 0.100, (0, -0.040, 0.010), axis='Y', seg=14)
    bh.cyl(0.0048, 0.052, (-0.032, -0.070, 0.010), axis='X', seg=10)
    bh.ell((0.0115, 0.0115, 0.0115), (-0.062, -0.070, 0.004))
    bolt = bh.build("Bolt", M["park"], tpm=3.5)
    set_pivot(bolt, (0, -0.040, 0.010))
    mg = Parts().box((0.030, 0.062, 0.070), (0, 0.040, -0.062), bevel=0.003)
    mg.box((0.034, 0.066, 0.008), (0, 0.040, -0.100), bevel=0.002)
    mag = mg.build("Mag", M["blued"], tpm=3.5)
    set_pivot(mag, (0, 0.040, -0.035))
    return dict(rec=rec, bolt=bolt, mag=mag, muzzle=(0, 0.700, 0.006), eject=(-0.022, 0.03, 0.014),
                rh=(0, 0, 0), lh=(0, -0.070, 0.0), bolt_travel=0.085)


# ================================================================== animation
def kt(c, ob, pairs):
    for t, d, r in pairs:
        c.key(ob, t, d, r)


def build(name, geo, spec):
    reset_scene()
    M = mats()
    g = geo(M)
    arm_r = right_hand(M, g["rh"])
    arm_l = left_hand(M, g["lh"])
    root = empty("ViewRoot", (0, 0, 0), size=0.05)
    rec, bolt, mag = g["rec"], g["bolt"], g["mag"]
    for ob in (rec, bolt, mag, arm_r, arm_l):
        if ob is not None:
            ob.parent = root
    empty("Muzzle", g["muzzle"], parent=root)
    empty("EjectPort", g["eject"], parent=root)
    rest = {root: V((0, 0, 0)), bolt: V(bolt.location), arm_r: V(arm_r.location), arm_l: V(arm_l.location)}
    if mag is not None:
        rest[mag] = V(mag.location)
    T = g["bolt_travel"]
    kind = spec["kind"]

    # ---- idle
    c = Clip("idle", 3.0)
    c.key(root, 0.0).key(root, 1.5, (0.0, -0.002, 0.0015), (0.45, 0.0, 0.15)).key(root, 3.0)
    c.key(arm_l, 0.0).key(arm_l, 1.5, (0, -0.001, 0.001)).key(arm_l, 3.0)
    clips = [c]

    # ---- draw
    D = spec["draw"]
    c = Clip("draw", D)
    c.key(root, 0.0, (0.02, -0.05, -0.30), (-52, 6, 10)).key(root, D * 0.40, (0, 0, 0.012), (7, -1, -2))
    c.key(root, D * 0.70, (0, 0, -0.004), (-1.5, 0, 0.3)).key(root, D)
    c.key(arm_l, 0.0, (0.01, -0.07, -0.10)).key(arm_l, D * 0.6).key(arm_l, D)
    c.key(arm_r, 0.0, (0, -0.02, -0.03)).key(arm_r, D * 0.6).key(arm_r, D)
    clips.append(c)

    # ---- fire
    F = spec["fire"]
    c = Clip("fire", F)
    kd, kr = spec["kick"]
    c.key(root, 0.0).key(root, 0.017, kd, kr).key(root, min(F, spec.get("recover", 0.1)))
    if kind in ("slide", "handle"):
        c.key(bolt, 0.0).key(bolt, F * 0.33, (0, -T, 0)).key(bolt, F * 0.83, (0, 0, 0))
    elif kind == "pump":
        for ob in (bolt, arm_l):
            c.key(ob, 0.0).key(ob, 0.30, (0, 0, 0)).key(ob, 0.46, (0, -T, 0)).key(ob, 0.60, (0, -T, 0)).key(ob, 0.76, (0, 0, 0))
    elif kind == "bolt":
        c.key(bolt, 0.0).key(bolt, 0.30, (0, 0, 0), (0, 0, 0)).key(bolt, 0.42, (0, 0, 0), (0, 72, 0))
        c.key(bolt, 0.58, (0, -T, 0), (0, 72, 0)).key(bolt, 0.88, (0, -T, 0), (0, 72, 0)).key(bolt, 1.02, (0, 0, 0), (0, 72, 0)).key(bolt, 1.16, (0, 0, 0), (0, 0, 0))
        c.key(arm_r, 0.0).key(arm_r, 0.30).key(arm_r, 0.44, (0.0, 0.0, 0.0), (0, 0, 0))
    if mag is not None and kind != "bolt":
        c.key(mag, 0.0).key(mag, 0.025, (0, 0, 0.002), (0.4, 0, 0)).key(mag, F)
    c.key(arm_l, 0.0).key(arm_l, 0.02, (0, -0.005, 0.002)).key(arm_l, F) if kind != "pump" else None
    c.key(arm_r, 0.0).key(arm_r, 0.02, (0, -0.004, 0.0)).key(arm_r, F) if kind != "bolt" else None
    clips.append(c)

    # ---- reload
    R = spec["reload"]
    s = R / 2.45
    c = Clip("reload", R)
    tk = lambda t: round(t * s, 4)
    if kind == "pump":
        # shells go into the loading gate under the receiver, four of them, then rack the pump
        c.key(root, 0.0).key(root, 0.30, (0, -0.02, -0.01), (4, 22, -14)).key(root, R * 0.78, (0, -0.02, -0.012), (5, 24, -16))
        c.key(root, R * 0.90, (0, -0.012, 0), (2, 8, -4)).key(root, R)
        gate = (0.0, -0.20, -0.055)
        c.key(arm_l, 0.0).key(arm_l, 0.30, gate)
        n = 4
        for i in range(n):
            t0 = 0.45 + i * (R * 0.62 / n)
            c.key(arm_l, t0, tuple(V(gate) + V((0.02, 0.0, -0.05)))).key(arm_l, t0 + R * 0.62 / n * 0.5, gate)
            c.key(root, t0 + R * 0.62 / n * 0.5, (0, -0.02, -0.016), (7, 22, -14)).key(root, t0 + R * 0.62 / n * 0.8, (0, -0.02, -0.010), (4, 22, -14))
        c.key(arm_l, R * 0.80, gate).key(arm_l, R * 0.90, (0, -T * 0.0, 0)).key(arm_l, R)
        for ob in (bolt,):
            c.key(ob, 0.0).key(ob, R * 0.82).key(ob, R * 0.88, (0, -T, 0)).key(ob, R * 0.95, (0, 0, 0)).key(ob, R)
        c.key(arm_r, 0.0).key(arm_r, R)
    else:
        G = V(spec["G"])
        c.key(root, 0.0)
        c.key(root, tk(0.30), (0, -0.020, -0.010), (6, 13, -4)).key(root, tk(1.30), (0, -0.020, -0.012), (7, 15, -5))
        c.key(root, tk(1.50), (0, -0.016, -0.008), (5, 10, -3)).key(root, tk(1.78), (0, -0.020, -0.020), (2, 5, -1))
        c.key(root, tk(1.86), (0, -0.012, -0.008), (5, 8, -3)).key(root, tk(2.00), (0, -0.010, 0), (4, 8, -4))
        c.key(root, tk(2.22), (0, -0.020, 0), (3, 3, -1)).key(root, R)
        c.key(mag, 0.0).key(mag, tk(0.45)).key(mag, tk(0.60), (0, 0, 0), (12, 0, 0))
        c.key(mag, tk(0.80), (-0.06, 0.05, -0.32), (24, 0, 12)).key(mag, tk(0.95), (-0.12, 0.06, -0.55), (30, 0, 15))
        c.key(mag, tk(1.00), (-0.12, 0.06, -0.55), (30, 0, 15)).key(mag, tk(1.017), (-0.10, 0.14, -0.55), (30, 0, 10))
        c.key(mag, tk(1.35), (-0.02, 0.10, -0.10), (30, 0, 4)).key(mag, tk(1.50), (0, 0.01, 0), (18, 0, 0))
        c.key(mag, tk(1.70), (0, 0, 0), (-3, 0, 0)).key(mag, tk(1.80)).key(mag, R)
        H = V(spec["H"])
        c.key(arm_l, 0.0).key(arm_l, tk(0.45), tuple(G)).key(arm_l, tk(0.60), tuple(G))
        c.key(arm_l, tk(0.80), tuple(G + V((-0.06, 0.05, -0.32)))).key(arm_l, tk(0.95), tuple(G + V((-0.10, 0.06, -0.38))))
        c.key(arm_l, tk(1.00), tuple(G + V((-0.10, 0.06, -0.38)))).key(arm_l, tk(1.017), tuple(G + V((-0.09, 0.12, -0.38))))
        c.key(arm_l, tk(1.35), tuple(G + V((-0.02, 0.10, -0.10)))).key(arm_l, tk(1.50), tuple(G)).key(arm_l, tk(1.70), tuple(G))
        c.key(arm_l, tk(1.80), tuple(G + V((0, 0, 0.012)))).key(arm_l, tk(1.92), tuple(G))
        c.key(arm_l, tk(2.00), tuple(H)).key(arm_l, tk(2.14), tuple(H + V((0, -spec["pull"], 0))))
        c.key(arm_l, tk(2.22), tuple(H)).key(arm_l, R)
        c.key(arm_r, 0.0).key(arm_r, tk(1.76)).key(arm_r, tk(1.80), (0, 0, -0.004)).key(arm_r, tk(1.9)).key(arm_r, R)
        if kind == "bolt":
            c.key(bolt, 0.0).key(bolt, tk(2.00)).key(bolt, tk(2.06), (0, 0, 0), (0, 72, 0)).key(bolt, tk(2.14), (0, -T, 0), (0, 72, 0))
            c.key(bolt, tk(2.19), (0, -T, 0), (0, 72, 0)).key(bolt, tk(2.25), (0, 0, 0), (0, 72, 0)).key(bolt, tk(2.34), (0, 0, 0), (0, 0, 0)).key(bolt, R)
        else:
            c.key(bolt, 0.0).key(bolt, tk(2.00)).key(bolt, tk(2.14), (0, -T, 0)).key(bolt, tk(2.19), (0, -T, 0))
            c.key(bolt, tk(2.23), (0, 0.002, 0)).key(bolt, tk(2.30), (0, 0, 0)).key(bolt, R)
    clips.append(c)

    for cl in clips:
        cl.bake(rest)
    out = os.path.join(ROOT, "assets", "models", f"wp_{name}.glb")
    export_glb(out)
    preview(os.path.join(HERE, f"preview_wp_{name}.png"), (0.9, 0.15, 0.15), (0, 0.10, -0.02), lens=42)


build("pistol", g_pistol, dict(kind="slide", draw=0.9, fire=0.15, recover=0.14, kick=((0, -0.016, 0.003), (3.4, 0, 0.4)),
                              reload=2.2, G=(0.0, -0.03, -0.075), H=(0.0, -0.01, 0.075), pull=0.05))
build("smg", g_smg, dict(kind="handle", draw=1.0, fire=5 / 60, recover=0.08, kick=((0, -0.011, 0.002), (1.5, 0, 0.25)),
                         reload=2.6, G=(0.0, 0.0, -0.095), H=(-0.052, -0.060, 0.070), pull=0.06))
build("shotgun", g_shotgun, dict(kind="pump", draw=1.0, fire=53 / 60, recover=0.35, kick=((0, -0.040, 0.008), (7.0, 0, 0.8)),
                                 reload=2.4))
build("sniper", g_sniper, dict(kind="bolt", draw=1.45, fire=1.45, recover=0.5, kick=((0, -0.045, 0.010), (7.5, 0, 0.9)),
                               reload=3.7, G=(0.0, -0.10, -0.04), H=(-0.052, -0.260, 0.060), pull=0.0))
