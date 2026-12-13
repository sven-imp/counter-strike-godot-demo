"""Physics props + grenades. All origins at the geometric centre so they drop straight into RigidBody3D."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_lib import *

ROOT = os.path.normpath(os.path.join(HERE, ".."))
MODELS = os.path.join(ROOT, "assets", "models")


def fresh():
    return reset_scene()


# ------------------------------------------------------------------ oil barrel (0.58 dia x 0.88 tall)
fresh()
barrel_m = pbr_material("Barrel", "barrel")
p = Parts()
p.cyl(0.285, 0.84, (0, 0, 0), axis='Z', seg=28)
for z in (-0.17, 0.17):                      # rolling hoops
    p.cyl(0.297, 0.035, (0, 0, z), axis='Z', seg=28, bevel=0.006)
for z in (-0.425, 0.425):                    # chimes
    p.cyl(0.298, 0.040, (0, 0, z), axis='Z', seg=28, bevel=0.008)
p.cyl(0.245, 0.012, (0, 0, 0.436), axis='Z', seg=28)           # lid recess ring
p.cyl(0.035, 0.030, (0.10, 0.07, 0.448), axis='Z', seg=12, bevel=0.004)   # bungs
p.cyl(0.022, 0.026, (-0.12, -0.10, 0.446), axis='Z', seg=12, bevel=0.004)
p.build("Barrel", barrel_m, tpm=1.6)
export_glb(os.path.join(MODELS, "barrel.glb"), dict(export_animations=False))
preview(os.path.join(HERE, "preview_barrel.png"), (1.3, -1.6, 0.9), (0, 0, 0), lens=45, res=(500, 500))

# ------------------------------------------------------------------ wooden crate (0.8 m)
fresh()
crate_m = pbr_material("Crate", "crate")
p = Parts()
p.box((0.78, 0.78, 0.78), (0, 0, 0), bevel=0.012)
h = 0.39
for a in (-h, h):
    for b in (-h, h):
        p.box((0.09, 0.09, 0.80), (a, b, 0), bevel=0.008)      # 4 uprights
        p.box((0.80, 0.09, 0.09), (0, a, b), bevel=0.008)      # edge battens along X
        p.box((0.09, 0.80, 0.09), (a, 0, b), bevel=0.008)      # edge battens along Y
for sgn in (-1, 1):                                              # diagonal braces on two faces
    p.box((0.075, 0.03, 1.00), (0, sgn * 0.40, 0), rot=(0, 38, 0), bevel=0.004)
p.build("Crate", crate_m, tpm=1.3)
export_glb(os.path.join(MODELS, "crate.glb"), dict(export_animations=False))
preview(os.path.join(HERE, "preview_crate.png"), (1.5, -1.8, 1.1), (0, 0, 0), lens=45, res=(500, 500))

# ------------------------------------------------------------------ filing cabinet (0.46 x 0.62 x 1.30)
fresh()
cab_m = pbr_material("Cabinet", color=(0.50, 0.53, 0.54, 1), rough=0.45, metal=0.85)
dark = pbr_material("CabinetDark", color=(0.02, 0.02, 0.025, 1), rough=0.8)
p = Parts(); p.box((0.46, 0.62, 1.30), (0, 0, 0), bevel=0.012)
body = p.build("CabBody", cab_m, tpm=2)
q = Parts()
for i in range(4):
    z = 0.47 - i * 0.31
    q.box((0.40, 0.012, 0.015), (0, -0.311, z + 0.145), bevel=0.001)      # drawer seams
    q.box((0.20, 0.022, 0.035), (0, -0.322, z), bevel=0.004)               # handles
    q.box((0.07, 0.014, 0.04), (0, -0.312, z + 0.075), bevel=0.001)        # label holders
trim = q.build("CabTrim", dark, tpm=2)
join([body, trim], "Cabinet")
export_glb(os.path.join(MODELS, "cabinet.glb"), dict(export_animations=False))
preview(os.path.join(HERE, "preview_cabinet.png"), (1.5, -2.0, 1.0), (0, 0, 0), lens=45, res=(500, 600))

# ------------------------------------------------------------------ grenades (scaled up ~1.3x for readability)
fresh()
he_m = pbr_material("HEBody", color=(0.10, 0.15, 0.07, 1), rough=0.5, metal=0.35)
steel = pbr_material("GrenadeSteel", color=(0.55, 0.55, 0.57, 1), rough=0.3, metal=1.0)
s = 1.3
p = Parts()
p.ell((0.036 * s, 0.036 * s, 0.047 * s), (0, 0, 0), seg=16, rings=10)
body = p.build("HEBody", he_m, tpm=6)
q = Parts()
q.cyl(0.012 * s, 0.020 * s, (0, 0, 0.052 * s), axis='Z', seg=10)
q.box((0.010 * s, 0.014 * s, 0.075 * s), (0.018 * s, 0, 0.040 * s), rot=(0, -8, 0), bevel=0.001)      # spoon
q.cyl(0.014 * s, 0.003 * s, (-0.02 * s, 0, 0.048 * s), axis='Y', seg=12)                               # pull ring
fit = q.build("HEFittings", steel, tpm=6)
join([body, fit], "GrenadeHE")
export_glb(os.path.join(MODELS, "grenade_he.glb"), dict(export_animations=False))

fresh()
sm_m = pbr_material("SmokeBody", color=(0.62, 0.64, 0.65, 1), rough=0.5, metal=0.4)
steel = pbr_material("GrenadeSteel", color=(0.55, 0.55, 0.57, 1), rough=0.3, metal=1.0)
band = pbr_material("SmokeBand", color=(0.55, 0.12, 0.08, 1), rough=0.6)
p = Parts(); p.cyl(0.027 * s, 0.115 * s, (0, 0, 0), axis='Z', seg=20, bevel=0.002)
body = p.build("SmokeBody", sm_m, tpm=6)
b = Parts(); b.cyl(0.0285 * s, 0.020 * s, (0, 0, 0.02 * s), axis='Z', seg=20)
bnd = b.build("SmokeBand", band, tpm=6)
q = Parts()
q.cyl(0.015 * s, 0.025 * s, (0, 0, 0.068 * s), axis='Z', seg=10)
q.box((0.010 * s, 0.014 * s, 0.080 * s), (0.019 * s, 0, 0.030 * s), bevel=0.001)
fit = q.build("SmokeFittings", steel, tpm=6)
join([body, bnd, fit], "GrenadeSmoke")
export_glb(os.path.join(MODELS, "grenade_smoke.glb"), dict(export_animations=False))
preview(os.path.join(HERE, "preview_grenade.png"), (0.25, -0.3, 0.12), (0, 0, 0), lens=60, res=(400, 400))
