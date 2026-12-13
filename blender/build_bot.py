"""Third-person bot ("TERRORIST"-style silhouette: wide stance, forward-leaning) with node-based rig.
Pivot hierarchy (all empties; meshes parented to pivots, animated in Blender, exported as glTF nodes):
  Body(feet) > Hips > { Spine > Head, LegL > KneeL, LegR > KneeR }
Clips: idle (2 s loop), walk (1 s loop, 8 keys), death (1.4 s, falls backwards).
Forward = +Y in Blender (-Z in Godot)."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bl_lib import *

ROOT = os.path.normpath(os.path.join(HERE, ".."))
sc = reset_scene()

cloth = pbr_material("BotCloth", "cloth")
vest_m = pbr_material("BotVest", color=(0.07, 0.075, 0.07, 1), rough=0.8)
skin = pbr_material("BotSkin", color=(0.50, 0.36, 0.28, 1), rough=0.6)
boot_m = pbr_material("BotBoot", color=(0.04, 0.035, 0.03, 1), rough=0.7)
cap_m = pbr_material("BotCap", color=(0.10, 0.10, 0.11, 1), rough=0.85)
metal = pbr_material("BotGunMetal", "metal")
wood = pbr_material("BotWood", "wood")

world = {}


def node(name, wpos, parent=None):
    """Empty pivot placed at world pos; local loc is relative to parent (parents are translation-only)."""
    pw = world[parent.name] if parent else Vector((0, 0, 0))
    e = empty(name, Vector(wpos) - pw, parent, size=0.08)
    world[name] = Vector(wpos)
    return e


def mesh_on(ob, pivot):
    """Attach a mesh (modelled in world space) to pivot empty; geometry stays where it is."""
    pw = world[pivot.name]
    set_pivot(ob, pw)
    ob.parent = pivot
    ob.location = Vector((0, 0, 0))
    return ob


body = node("Body", (0, 0, 0))
hips = node("Hips", (0, 0, 0.94), body)
spine = node("Spine", (0, 0, 1.08), hips)
head = node("Head", (0, 0.02, 1.54), spine)
legL = node("LegL", (-0.115, 0, 0.92), hips)
kneeL = node("KneeL", (-0.115, 0.03, 0.50), legL)
legR = node("LegR", (0.115, 0, 0.92), hips)
kneeR = node("KneeR", (0.115, 0.03, 0.50), legR)

# pelvis (hips)
mesh_on(Parts().box((0.36, 0.22, 0.20), (0, 0, 0.92), bevel=0.02).build("Pelvis", cloth, tpm=2.0), hips)

# torso + arms (clothed), vest plates, rifle, hands, head - all rigid on Spine, slight forward lean modelled in
tp = Parts()
tp.box((0.40, 0.25, 0.46), (0, 0, 1.30), rot=(-4, 0, 0), bevel=0.03)
for sx in (-1, 1):   # arms holding rifle: shoulder -> elbow -> hand
    sh = (sx * 0.235, 0.0, 1.46); el = (sx * 0.29, 0.09, 1.21)
    hand = (0.06 if sx < 0 else 0.07, 0.34 if sx < 0 else 0.10, 1.31 if sx < 0 else 1.25)
    tp.limb(sh, el, 0.065, 0.052).limb(el, hand, 0.052, 0.042)
torso = mesh_on(tp.build("Torso", cloth, tpm=2.0), spine)

vp = Parts()
vp.box((0.42, 0.27, 0.32), (0, 0.01, 1.33), rot=(-4, 0, 0), bevel=0.03)
vp.box((0.08, 0.06, 0.10), (-0.10, 0.15, 1.30), bevel=0.01).box((0.08, 0.06, 0.10), (0.10, 0.15, 1.30), bevel=0.01)  # mag pouches
mesh_on(vp.build("Vest", vest_m, tpm=2.0), spine)

hp = Parts()
hp.ell((0.045, 0.05, 0.045), (0.06, 0.34, 1.31)).ell((0.045, 0.05, 0.045), (0.07, 0.10, 1.25))
mesh_on(hp.build("Hands", boot_m, tpm=2.0), spine)

rm = Parts()     # rifle (metal)
rm.box((0.05, 0.36, 0.075), (0.07, 0.24, 1.30), bevel=0.006)
rm.cyl(0.011, 0.34, (0.07, 0.58, 1.32), axis='Y', seg=10)
rm.box((0.04, 0.05, 0.16), (0.07, 0.30, 1.19), rot=(10, 0, 0), bevel=0.005)   # banana mag
mesh_on(rm.build("RifleMetal", metal, tpm=3), spine)
rw = Parts()
rw.box((0.055, 0.20, 0.06), (0.07, 0.40, 1.285), bevel=0.008).box((0.05, 0.30, 0.09), (0.07, -0.10, 1.30), rot=(-4, 0, 0), bevel=0.01)
mesh_on(rw.build("RifleWood", wood, tpm=3), spine)

# head + cap
mesh_on(Parts().ell((0.095, 0.11, 0.125), (0, 0.02, 1.64)).build("HeadMesh", skin, tpm=2.0), head)
cp = Parts().ell((0.108, 0.12, 0.09), (0, 0.015, 1.70)).box((0.20, 0.10, 0.014), (0, 0.11, 1.67), bevel=0.004)
mesh_on(cp.build("Cap", cap_m, tpm=2.0), head)
mesh_on(Parts().box((0.15, 0.03, 0.04), (0, 0.115, 1.635), bevel=0.01).build("Goggles", vest_m, tpm=2), head)
mesh_on(Parts().cyl(0.05, 0.08, (0, 0, 1.50), axis='Z', seg=10).build("Neck", skin, tpm=2), spine)

# legs
for s, leg, knee in ((-1, legL, kneeL), (1, legR, kneeR)):
    x = s * 0.115
    mesh_on(Parts().limb((x, 0.0, 0.92), (x, 0.03, 0.50), 0.092, 0.07).build(f"Thigh{'L' if s < 0 else 'R'}", cloth, tpm=2.0), leg)
    sp = Parts().limb((x, 0.03, 0.50), (x, 0.0, 0.10), 0.068, 0.055)
    sp.ell((0.065, 0.065, 0.065), (x, 0.03, 0.50))
    mesh_on(sp.build(f"Shin{'L' if s < 0 else 'R'}", cloth, tpm=2.0), knee)
    mesh_on(Parts().box((0.105, 0.27, 0.11), (x, 0.065, 0.055), bevel=0.02).build(f"Boot{'L' if s < 0 else 'R'}", boot_m, tpm=2), knee)

# ------------------------------------------------------------------ animation
rest = {o: Vector(o.location) for o in (body, hips, spine, head, legL, kneeL, legR, kneeR)}
P2 = 2 * math.pi

# idle
c = Clip("idle", 2.0)
c.key(hips, 0).key(hips, 1.0, (0, 0, -0.006)).key(hips, 2.0)
c.key(spine, 0, r=(0, 0, 0)).key(spine, 1.0, r=(-2.0, 0, 1.5)).key(spine, 2.0, r=(0, 0, 0))
c.key(head, 0).key(head, 0.7, r=(0, 0, 9)).key(head, 1.4, r=(0, 0, -9)).key(head, 2.0)
c.key(legL, 0).key(legL, 1.0, r=(0.8, 0, 0)).key(legL, 2.0)
c.key(legR, 0).key(legR, 1.0, r=(-0.8, 0, 0)).key(legR, 2.0)
c.key(kneeL, 0).key(kneeL, 1.0, r=(-1.5, 0, 0)).key(kneeL, 2.0)
c.key(kneeR, 0).key(kneeR, 1.0, r=(-1.5, 0, 0)).key(kneeR, 2.0)
c.key(body, 0).key(body, 1.0, r=(0.3, 0, 0)).key(body, 2.0)
idle = c

# walk (8 keys/cycle)
c = Clip("walk", 1.0)
N = 8
for i in range(N + 1):
    t = i / N
    s = math.sin(P2 * t)
    sr = math.sin(P2 * (t + 0.5))
    fl = 8 + 36 * max(0.0, math.cos(P2 * t))
    fr = 8 + 36 * max(0.0, math.cos(P2 * (t + 0.5)))
    c.key(legL, t, r=(32 * s, 0, 0)).key(legR, t, r=(32 * sr, 0, 0))
    c.key(kneeL, t, r=(-fl, 0, 0)).key(kneeR, t, r=(-fr, 0, 0))
    c.key(hips, t, (0, 0, 0.022 * math.cos(2 * P2 * t) - 0.01), (0, 0, 3 * s))
    c.key(spine, t, r=(-3 + 1.5 * math.cos(2 * P2 * t), 0, -4 * s))
    c.key(head, t, r=(0, 0, 3 * s))
    c.key(body, t)
walk = c

# death: falls backwards about the feet
c = Clip("death", 1.4)
c.key(body, 0.0).key(body, 0.55, (0, -0.05, 0.05), (40, 0, 0)).key(body, 0.95, (0, -0.12, 0.12), (84, 0, 0)) \
    .key(body, 1.1, (0, -0.12, 0.12), (88.5, 0, 0)).key(body, 1.4, (0, -0.12, 0.12), (87, 0, 0))
c.key(hips, 0.0).key(hips, 0.5, (0, 0.0, -0.1), (-10, 0, 0)).key(hips, 1.4, (0, 0, -0.04), (-6, 0, 0))
c.key(spine, 0.0).key(spine, 0.6, r=(8, 0, 6)).key(spine, 1.4, r=(3, 0, 4))
c.key(head, 0.0).key(head, 0.6, r=(-20, 0, 10)).key(head, 1.4, r=(-8, 0, 20))
c.key(legL, 0.0).key(legL, 0.5, r=(25, 0, 6)).key(legL, 1.4, r=(8, 0, 12))
c.key(legR, 0.0).key(legR, 0.5, r=(-10, 0, -6)).key(legR, 1.4, r=(-4, 0, -14))
c.key(kneeL, 0.0).key(kneeL, 0.5, r=(-30, 0, 0)).key(kneeL, 1.4, r=(-12, 0, 0))
c.key(kneeR, 0.0).key(kneeR, 0.5, r=(-18, 0, 0)).key(kneeR, 1.4, r=(-8, 0, 0))
death = c

for clip in (idle, walk, death):
    clip.bake(rest)

export_glb(os.path.join(ROOT, "assets", "models", "bot.glb"))
preview(os.path.join(HERE, "preview_bot.png"), (1.6, 2.2, 1.5), (0, 0.15, 0.95), lens=40, res=(600, 800))
pose_preview("walk", 0.25, os.path.join(HERE, "preview_bot_walk.png"), (2.4, 0.6, 1.2), (0, 0.1, 0.9), lens=40, res=(700, 800))
pose_preview("death", 1.1, os.path.join(HERE, "preview_bot_death.png"), (2.4, 1.2, 1.4), (0, -0.4, 0.4), lens=40, res=(800, 600))
