"""AK-style assault rifle viewmodel, original design, built procedurally in Blender.

* Weapon is deliberately MIRRORED like the 2004 viewmodel: charging handle, bolt carrier and
  ejection port sit on the LEFT side of the receiver (Blender -X), brass flies across the screen.
* Blender axes: +Y = barrel direction, +Z = up, +X = right (exports to Godot -Z / +Y / +X).
* Clips (60 fps): idle 3.0s loop, draw 1.0s, fire 0.1s (600 rpm cycle), reload 2.45s.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_lib import *

ROOT = os.path.normpath(os.path.join(HERE, ".."))
sc = reset_scene()

metal = pbr_material("GunMetal", "metal")
park = pbr_material("Parkerized", "park")
blued = pbr_material("BluedSteel", "blued")
wood = pbr_material("Wood", "wood")
sleeve = pbr_material("Sleeve", "cloth")
glove = pbr_material("Glove", "glove")
dark = pbr_material("PortDark", color=(0.01, 0.01, 0.012, 1), rough=0.9)

# ------------------------------------------------------------------ receiver (parkerized steel)
rp = Parts()
rp.box((0.036, 0.27, 0.046), (0, 0.00, 0.0), bevel=0.004)                         # lower receiver
rp.box((0.034, 0.25, 0.016), (0, 0.00, 0.030), bevel=0.006)                       # dust cover
for i in range(7):                                                                  # stamped ribs on the cover
    rp.box((0.030, 0.006, 0.0035), (0, -0.095 + i * 0.030, 0.0405), bevel=0.0012)
rp.box((0.030, 0.02, 0.02), (0, -0.135, 0.028), bevel=0.004)                      # rear trunnion cap
rp.box((0.039, 0.030, 0.050), (0, 0.140, 0.0), bevel=0.004)                       # front trunnion block
rp.box((0.032, 0.070, 0.040), (0, 0.085, -0.040), bevel=0.003)                    # magwell
rp.box((0.036, 0.074, 0.006), (0, 0.085, -0.062), bevel=0.0015)                   # magwell lip
rp.box((0.008, 0.085, 0.006), (0, -0.045, -0.052), bevel=0.001)                   # trigger guard rail
rp.box((0.008, 0.006, 0.030), (0, -0.002, -0.042), bevel=0.001)                   # guard front
rp.box((0.006, 0.006, 0.022), (0, -0.02, -0.040), rot=(-18, 0, 0), bevel=0.001)   # trigger
rp.box((0.004, 0.070, 0.012), (0.0205, -0.010, 0.000), bevel=0.001)               # selector lever (right)
rp.box((0.007, 0.012, 0.016), (0.0225, 0.020, -0.008), rot=(0, 0, 25), bevel=0.001)
rp.box((0.016, 0.050, 0.012), (0, 0.168, 0.044), bevel=0.002)                     # rear sight base
rp.box((0.012, 0.004, 0.014), (0, 0.186, 0.058), rot=(-25, 0, 0), bevel=0.001)    # sight leaf
rp.box((0.0035, 0.004, 0.016), (0.0055, 0.186, 0.058), rot=(-25, 0, 0), bevel=0.0005)
rp.box((0.0035, 0.004, 0.016), (-0.0055, 0.186, 0.058), rot=(-25, 0, 0), bevel=0.0005)
rp.box((0.036, 0.012, 0.082), (0, -0.425, -0.025), rot=(-7, 0, 0), bevel=0.003)   # buttplate
rp.box((0.040, 0.012, 0.050), (0, 0.345, -0.002), bevel=0.003)                    # handguard retainer
rp.cyl(0.004, 0.010, (0, -0.425, -0.050), axis='X', seg=8)                          # butt screw
rec_part = rp.build("rec_park", park, tpm=3.5)

# ------------------------------------------------------------------ barrel group (blued steel)
bp_ = Parts()
bp_.cyl(0.0078, 0.38, (0, 0.33, 0.004), axis='Y', seg=20)                          # barrel
bp_.cyl(0.0095, 0.20, (0, 0.27, 0.030), axis='Y', seg=20)                          # gas tube
bp_.cyl(0.0125, 0.040, (0, 0.385, 0.004), axis='Y', seg=20, bevel=0.002)            # gas block collar
bp_.box((0.018, 0.030, 0.030), (0, 0.385, 0.020), bevel=0.003)
bp_.cyl(0.0042, 0.34, (0.0, 0.31, -0.013), axis='Y', seg=10)                        # cleaning rod
bp_.box((0.006, 0.010, 0.032), (0, 0.475, 0.030), bevel=0.001)                      # front post
bp_.cyl(0.0125, 0.012, (0, 0.475, 0.004), axis='Y', seg=16, bevel=0.0015)           # sight base ring
bp_.box((0.020, 0.012, 0.004), (0, 0.475, 0.047), bevel=0.001)                      # hood top
bp_.box((0.003, 0.012, 0.016), (0.0085, 0.475, 0.040), bevel=0.0005)
bp_.box((0.003, 0.012, 0.016), (-0.0085, 0.475, 0.040), bevel=0.0005)
bp_.cyl(0.0112, 0.058, (0, 0.510, 0.004), axis='Y', seg=20, bevel=0.0015)           # muzzle brake
bp_.cyl(0.0125, 0.006, (0, 0.536, 0.004), axis='Y', seg=20)                         # brake lip
for k in range(3):
    bp_.box((0.0045, 0.010, 0.016), (0.0115, 0.497 + k * 0.014, 0.004), bevel=0.0005)  # brake slots
    bp_.box((0.0045, 0.010, 0.016), (-0.0115, 0.497 + k * 0.014, 0.004), bevel=0.0005)
barrel_part = bp_.build("rec_blued", blued, tpm=3.5)

# ------------------------------------------------------------------ furniture (wood, finger grooves, shaped stock)
wood_p = Parts()
wood_p.box((0.042, 0.19, 0.036), (0, 0.250, -0.010), bevel=0.009)                  # lower handguard
wood_p.box((0.038, 0.17, 0.020), (0, 0.255, 0.026), bevel=0.008)                   # upper handguard
for i in range(5):                                                                  # carved grip ridges
    wood_p.box((0.044, 0.008, 0.012), (0, 0.195 + i * 0.025, -0.026), bevel=0.003)
wood_p.box((0.036, 0.230, 0.060), (0, -0.265, -0.020), rot=(-6, 0, 0), bevel=0.010)   # stock body
wood_p.box((0.034, 0.080, 0.090), (0, -0.375, -0.034), rot=(-8, 0, 0), bevel=0.010)   # stock heel
wood_p.ell((0.018, 0.030, 0.040), (0, -0.074, -0.078), rot=(-20, 0, 0))               # rounded pistol grip
wood_p.box((0.034, 0.040, 0.075), (0, -0.074, -0.082), rot=(-20, 0, 0), bevel=0.008)
wood_p.cyl(0.006, 0.004, (0.0185, -0.074, -0.046), axis='X', seg=10)                 # grip screw cap
wood_part = wood_p.build("rec_wood", wood, tpm=3.5)

port = Parts().box((0.006, 0.075, 0.020), (-0.0175, 0.040, 0.008), bevel=0.001).build("rec_port", dark, tpm=1)

receiver = join([rec_part, barrel_part, wood_part, port], "Receiver")

# ------------------------------------------------------------------ bolt carrier + charging handle (LEFT)
bp = Parts()
bp.box((0.007, 0.048, 0.018), (-0.0145, 0.035, 0.010), bevel=0.0012)               # carrier in the port
bp.box((0.014, 0.030, 0.012), (-0.030, 0.040, 0.014), bevel=0.0025)                # handle arm
bp.cyl(0.0085, 0.016, (-0.043, 0.044, 0.016), axis='X', seg=10, bevel=0.0015)      # handle knob
bolt = bp.build("Bolt", metal, tpm=3.5)
bolt_rest = Vector((0, 0, 0))

# ------------------------------------------------------------------ banana magazine (pivot at top)
mp = Parts()
segs = 6
for i in range(segs):
    z = -0.050 - i * 0.030
    y = 0.085 + 0.0016 * i * i
    mp.box((0.027, 0.052, 0.036), (0, y, z), rot=(3.2 * i, 0, 0), bevel=0.003)
mp.box((0.031, 0.058, 0.008), (0, 0.085 + 0.0016 * segs * segs, -0.050 - segs * 0.030 + 0.018), rot=(3.2 * segs, 0, 0), bevel=0.002)
mag = mp.build("Mag", metal, tpm=3.5)
mag_pivot = Vector((0, 0.085, -0.035))
set_pivot(mag, mag_pivot)

# ------------------------------------------------------------------ hands & sleeves
def finger(parts, pts, radii):
    """Articulated finger/thumb: capsule segments with a round knuckle at every joint."""
    for i in range(len(pts) - 1):
        parts.limb(pts[i], pts[i + 1], radii[i], radii[i + 1], seg=10)
    for p, r in zip(pts, radii):
        parts.ell((r, r, r), p, seg=10, rings=6)

# Right hand: wraps the pistol grip
rh = Parts()
rh.ell((0.019, 0.032, 0.040), (0.016, -0.082, -0.074), rot=(-20, 0, 0))                      # palm
rh.ell((0.017, 0.026, 0.020), (0.010, -0.100, -0.050), rot=(-20, 0, 0))                      # heel of hand
for i in range(4):
    z = -0.058 - i * 0.0185
    finger(rh, [(0.022, -0.076, z), (0.021, -0.052, z - 0.002), (0.002, -0.044, z - 0.004), (-0.011, -0.056, z - 0.006)],
           [0.0098 - i * 0.0004, 0.0090 - i * 0.0004, 0.0082 - i * 0.0004, 0.0072 - i * 0.0004])
finger(rh, [(0.012, -0.100, -0.042), (0.020, -0.084, -0.030), (0.016, -0.066, -0.020)], [0.0108, 0.0098, 0.0085])   # thumb over the top
hand_r = rh.build("HandR_mesh", glove, tpm=4)
rs = Parts().limb((0.020, -0.100, -0.095), (0.130, -0.460, -0.350), 0.024, 0.040)
rs.limb((0.021, -0.090, -0.090), (0.026, -0.112, -0.105), 0.028, 0.028)                      # cuff
sleeve_r = rs.build("SleeveR_mesh", sleeve, tpm=2.5)
arm_r = join([hand_r, sleeve_r], "ArmR")
set_pivot(arm_r, (0.13, -0.46, -0.35))

# Left hand: cups the handguard from below, fingers wrap up the +X side, thumb on the left
lh = Parts()
lh.ell((0.030, 0.040, 0.019), (0.004, 0.245, -0.050))                                       # palm under handguard
lh.ell((0.020, 0.030, 0.016), (0.000, 0.210, -0.056))                                       # heel
for i in range(4):
    y = 0.225 + i * 0.0185
    finger(lh, [(-0.012, y, -0.054), (0.022, y, -0.052), (0.034, y, -0.032), (0.028, y, -0.010), (0.016, y, 0.0)],
           [0.0102 - i * 0.0004, 0.0096 - i * 0.0004, 0.0090 - i * 0.0004, 0.0082 - i * 0.0004, 0.0074 - i * 0.0004])
finger(lh, [(-0.012, 0.212, -0.046), (-0.026, 0.232, -0.026), (-0.024, 0.262, -0.008)], [0.0115, 0.0100, 0.0085])  # thumb
hand_l = lh.build("HandL_mesh", glove, tpm=4)
ls = Parts().limb((-0.006, 0.195, -0.060), (-0.180, -0.430, -0.330), 0.024, 0.042)
ls.limb((-0.007, 0.205, -0.058), (-0.010, 0.175, -0.067), 0.029, 0.029)                      # cuff
sleeve_l = ls.build("SleeveL_mesh", sleeve, tpm=2.5)
arm_l = join([hand_l, sleeve_l], "ArmL")
set_pivot(arm_l, (-0.18, -0.43, -0.33))

# ------------------------------------------------------------------ rig: animated root + attachment points
view_root = empty("ViewRoot", (0, 0, 0), size=0.05)
for ob in (receiver, bolt, mag, arm_r, arm_l):
    ob.parent = view_root
empty("Muzzle", (0, 0.540, 0.004), parent=view_root)
empty("EjectPort", (-0.022, 0.040, 0.012), parent=view_root)

rest = {view_root: Vector((0, 0, 0)), bolt: Vector(bolt.location), mag: Vector(mag.location),
        arm_r: Vector(arm_r.location), arm_l: Vector(arm_l.location)}
G = Vector((0.0, -0.145, -0.090))       # left hand offset (from handguard) to the magazine grip

# ---- idle (3 s, loop)
c = Clip("idle", 3.0)
c.key(view_root, 0.0).key(view_root, 1.5, (0.0, -0.002, 0.0015), (0.45, 0.0, 0.15)).key(view_root, 3.0)
c.key(arm_l, 0.0).key(arm_l, 1.5, (0, -0.001, 0.001)).key(arm_l, 3.0)
idle = c

# ---- inspect (4.0 s): roll the rifle toward the camera, look it over, return
c = Clip("inspect", 4.0)
c.key(view_root, 0.0)
c.key(view_root, 0.55, (-0.03, -0.02, 0.01), (-8, -28, 18))
c.key(view_root, 1.40, (-0.05, -0.03, 0.02), (-12, -62, 34))
c.key(view_root, 2.30, (-0.04, -0.02, 0.015), (-6, -48, -22))
c.key(view_root, 3.20, (-0.01, -0.01, 0.0), (-2, -14, 6))
c.key(view_root, 4.0)
c.key(arm_l, 0.0).key(arm_l, 0.55, (0.0, -0.02, -0.01)).key(arm_l, 1.40, (-0.01, -0.03, -0.02)).key(arm_l, 2.30, (0.01, -0.02, -0.015)).key(arm_l, 3.2, (0, -0.005, 0)).key(arm_l, 4.0)
c.key(bolt, 0.0).key(bolt, 2.4).key(bolt, 2.55, (0, -0.066, 0)).key(bolt, 2.75, (0, 0.0, 0)).key(bolt, 4.0)
inspect = c

# ---- draw (1.0 s)
c = Clip("draw", 1.0)
c.key(view_root, 0.0, (0.02, -0.05, -0.30), (-52, 6, 10))
c.key(view_root, 0.40, (0.0, 0.0, 0.012), (7, -1, -2))
c.key(view_root, 0.70, (0.0, 0.0, -0.004), (-1.5, 0, 0.3))
c.key(view_root, 1.0)
c.key(arm_l, 0.0, (0.01, -0.07, -0.10), (0, 0, 0)).key(arm_l, 0.60, (0, 0.005, 0.004)).key(arm_l, 1.0)
c.key(arm_r, 0.0, (0, -0.02, -0.03)).key(arm_r, 0.6).key(arm_r, 1.0)
c.key(bolt, 0.0).key(bolt, 0.45).key(bolt, 1.0)
draw = c

# ---- fire (0.1 s) ; bolt carrier cycles with the shot
c = Clip("fire", 0.1)
c.key(view_root, 0.0).key(view_root, 0.017, (0.0, -0.020, 0.0025), (2.4, 0.0, 0.35)).key(view_root, 0.1)
c.key(bolt, 0.0).key(bolt, 0.033, (0, -0.066, 0)).key(bolt, 0.083, (0, 0.0, 0)).key(bolt, 0.1)
c.key(mag, 0.0).key(mag, 0.025, (0, 0, 0.002), (0.4, 0, 0)).key(mag, 0.1)
c.key(arm_l, 0.0).key(arm_l, 0.02, (0, -0.005, 0.002)).key(arm_l, 0.1)
c.key(arm_r, 0.0).key(arm_r, 0.02, (0, -0.004, 0.0)).key(arm_r, 0.1)
fire = c

# ---- reload (2.45 s): tilt, mag out, new mag in (rock back), charging handle pull on LEFT side
c = Clip("reload", 2.45)
c.key(view_root, 0.0)
c.key(view_root, 0.30, (0.0, -0.020, -0.010), (6, 13, -4))
c.key(view_root, 1.30, (0.0, -0.020, -0.012), (7, 15, -5))
c.key(view_root, 1.50, (0.0, -0.016, -0.008), (5, 10, -3))
c.key(view_root, 1.78, (0.0, -0.020, -0.020), (2, 5, -1))     # mag slap
c.key(view_root, 1.86, (0.0, -0.012, -0.008), (5, 8, -3))
c.key(view_root, 2.00, (0.0, -0.010, 0.0), (4, 8, -4))
c.key(view_root, 2.22, (0.0, -0.020, 0.0), (3, 3, -1))        # bolt release kick
c.key(view_root, 2.45)
# magazine
c.key(mag, 0.0).key(mag, 0.45).key(mag, 0.60, (0, 0.0, 0.0), (12, 0, 0))
c.key(mag, 0.80, (-0.06, 0.05, -0.32), (24, 0, 12)).key(mag, 0.95, (-0.12, 0.06, -0.55), (30, 0, 15))
c.key(mag, 1.00, (-0.12, 0.06, -0.55), (30, 0, 15))
c.key(mag, 1.017, (-0.10, 0.14, -0.55), (30, 0, 10))          # fresh mag appears below frame
c.key(mag, 1.35, (-0.02, 0.10, -0.10), (30, 0, 4))
c.key(mag, 1.50, (0.0, 0.01, 0.0), (18, 0, 0))                # front lip hooks in
c.key(mag, 1.70, (0, 0, 0), (-3, 0, 0)).key(mag, 1.80, (0, 0, 0), (0, 0, 0)).key(mag, 2.45)
# support hand (left): grabs mag, carries it, then reaches left side for charging handle
c.key(arm_l, 0.0).key(arm_l, 0.45, tuple(G)).key(arm_l, 0.60, tuple(G))
c.key(arm_l, 0.80, tuple(G + Vector((-0.06, 0.05, -0.32)))).key(arm_l, 0.95, tuple(G + Vector((-0.10, 0.06, -0.38))))
c.key(arm_l, 1.00, tuple(G + Vector((-0.10, 0.06, -0.38)))).key(arm_l, 1.017, tuple(G + Vector((-0.09, 0.12, -0.38))))
c.key(arm_l, 1.35, tuple(G + Vector((-0.02, 0.10, -0.10)))).key(arm_l, 1.50, tuple(G)).key(arm_l, 1.70, tuple(G))
c.key(arm_l, 1.80, tuple(G + Vector((0, 0, 0.012)))).key(arm_l, 1.92, tuple(G + Vector((0, 0.01, 0.0))))
c.key(arm_l, 2.00, (-0.052, -0.188, 0.070)).key(arm_l, 2.14, (-0.052, -0.262, 0.070))
c.key(arm_l, 2.22, (-0.052, -0.190, 0.070)).key(arm_l, 2.45)
c.key(arm_r, 0.0).key(arm_r, 1.76).key(arm_r, 1.80, (0, 0, -0.004)).key(arm_r, 1.9).key(arm_r, 2.45)
# bolt carrier / charging handle (LEFT): pull back, snap forward
c.key(bolt, 0.0).key(bolt, 2.00).key(bolt, 2.14, (0, -0.070, 0)).key(bolt, 2.19, (0, -0.070, 0))
c.key(bolt, 2.23, (0, 0.002, 0)).key(bolt, 2.30, (0, 0, 0)).key(bolt, 2.45)
reload = c

for clip in (idle, draw, fire, reload, inspect):
    clip.bake(rest)

# ------------------------------------------------------------------ export + preview
export_glb(os.path.join(ROOT, "assets", "models", "ak47.glb"))

# preview needs lights-from-studio only; keyframe at rest pose for the still
pose_preview("inspect", 1.4, os.path.join(HERE, "preview_ak_inspect.png"), (0.55, -0.55, 0.35), (0, 0.10, -0.08), lens=38, res=(700, 560))
preview(os.path.join(HERE, "preview_ak_side.png"), (0.9, 0.2, 0.15), (0, 0.1, -0.02), lens=45)
preview(os.path.join(HERE, "preview_ak_view.png"), (0.05, -0.75, 0.22), (0, 0.15, -0.06), lens=40)
for nm, t in (("reload_0.45", 0.45), ("reload_0.95", 1.35), ("reload_2.10", 2.10)):
    pose_preview("reload", t, os.path.join(HERE, f"preview_ak_{nm}.png"), (0.55, -0.55, 0.35), (0, 0.10, -0.08), lens=38, res=(700, 560))
