# Анимации бомжа ключевыми кадрами (в стиле КРМП / GTA SA).
# Запуск: python3 -I animate.py -- in_rigged.glb out.glb [palm_twist_deg] [render_dir]
# Позы задаются в осях персонажа: x — наклон вперёд/назад, y — поворот, z — в сторону.
# Персонаж смотрит вперёд, левая сторона — +X (как в Godot).
import bpy, sys, math, mathutils, os
from mathutils import Quaternion, Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
palm_twist = math.radians(float(a[2])) if len(a) > 2 else 0.0
render_dir = a[3] if len(a) > 3 else ""
FPS = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.context.scene.objects if o.type == 'ARMATURE'][0]
sc = bpy.context.scene
sc.render.fps = FPS
pb = arm.pose.bones

# Оси персонажа (Godot: Y вверх, вперёд +Z) -> оси Blender (Z вверх, вперёд -Y)
def g2b(v):
    return Vector((v[0], -v[2], v[1]))

def q_axis(axis_g, ang):
    return Quaternion(g2b(axis_g), ang)

def q_euler(e):
    # как Quaternion.from_euler в Godot (порядок YXZ)
    return q_axis((0, 1, 0), e[1]) @ q_axis((1, 0, 0), e[0]) @ q_axis((0, 0, 1), e[2])

REST = {b.name: (arm.matrix_world.to_quaternion() @ b.bone.matrix_local.to_quaternion()) for b in pb}

# Поправка T-позы: опустить руки вдоль тела и развернуть ладони к бёдрам
CORR = {}
for side, sgn in (("Left", 1), ("Right", -1)):
    ua = arm.data.bones[side + "UpperArm"]
    d = arm.matrix_world.to_3x3() @ (ua.tail_local - ua.head_local)
    dg = Vector((d.x, d.z, -d.y))
    ang = math.atan2(dg.x, -dg.y)
    down = q_axis((0, 0, 1), -ang)
    twist = q_axis((1, 0, 0), sgn * palm_twist)  # вокруг оси руки в T-позе
    CORR[side + "UpperArm"] = down @ twist

def set_pose(pose):
    for b in pb:
        b.rotation_mode = 'QUATERNION'
        b.rotation_quaternion = Quaternion()
        b.location = Vector()
    for name, e in pose.items():
        if name == "hips_pos":
            continue
        b = pb.get(name)
        if not b:
            continue
        q = q_euler(e)
        if name in CORR:
            q = q @ CORR[name]
        R = REST[name]
        b.rotation_quaternion = R.inverted() @ q @ R
    if "hips_pos" in pose:
        v = g2b(pose["hips_pos"])
        R = REST["Hips"]
        b = pb["Hips"]
        b.location = R.inverted() @ v

def key_all(frame):
    for b in pb:
        b.keyframe_insert("rotation_quaternion", frame=frame)
        if b.name == "Hips":
            b.keyframe_insert("location", frame=frame)

def mirror(pose):
    out = {}
    for k, v in pose.items():
        if k == "hips_pos":
            out[k] = (-v[0], v[1], v[2]); continue
        n = k.replace("Left", "#").replace("Right", "Left").replace("#", "Right")
        out[n] = (v[0], -v[1], -v[2])
    return out

# ---- базовая стойка бомжа (сутулый, руки висят чуть впереди, колени мягкие)
def base(lean=0.0):
    return {
        "Hips": (0, 0, 0), "Spine": (0.08 + lean * 0.5, 0, 0), "Chest": (0.1 + lean * 0.5, 0, 0),
        "Neck": (-0.08 - lean * 0.4, 0, 0), "Head": (0.04 - lean * 0.3, 0, 0),
        "LeftUpperArm": (-0.06, 0, 0.1), "RightUpperArm": (-0.06, 0, -0.1),
        "LeftLowerArm": (-0.18, 0, 0), "RightLowerArm": (-0.18, 0, 0),
        "LeftHand": (0.05, 0, 0.05), "RightHand": (0.05, 0, -0.05),
        "LeftUpperLeg": (-0.04, 0, 0.02), "RightUpperLeg": (-0.04, 0, -0.02),
        "LeftLowerLeg": (0.08, 0, 0), "RightLowerLeg": (0.08, 0, 0),
        "LeftFoot": (-0.04, 0, 0), "RightFoot": (-0.04, 0, 0),
        "hips_pos": (0, -0.01, 0),
    }

def merge(p, **kw):
    q = dict(p)
    for k, v in kw.items():
        q[k] = v
    return q

# ---- шаг: контакт, опускание, проход, подъём (левая нога впереди), дальше зеркально
def gait(th, kn, arm_sw, elbow, lean, bob, twist, foot):
    def P(lt, lk, lf, rt, rk, rf, la, ra, le, re, hy, hrot):
        p = base(lean)
        p.update({
            "LeftUpperLeg": (lt, 0, 0.02), "LeftLowerLeg": (lk, 0, 0), "LeftFoot": (lf, 0, 0),
            "RightUpperLeg": (rt, 0, -0.02), "RightLowerLeg": (rk, 0, 0), "RightFoot": (rf, 0, 0),
            "LeftUpperArm": (la, 0, 0.12), "RightUpperArm": (ra, 0, -0.12),
            "LeftLowerArm": (le, 0, 0), "RightLowerArm": (re, 0, 0),
            "Hips": (0, hrot, 0),
            "Spine": (0.08 + lean * 0.5, -hrot * 0.6, 0), "Chest": (0.1 + lean * 0.5, -hrot * 0.6, 0),
            "hips_pos": (0, hy, 0),
        })
        return p
    contact = P(-th, kn * 0.05, -foot, th * 0.75, kn * 0.3, foot * 1.2, arm_sw, -arm_sw, elbow * 0.8, elbow * 1.2, -bob * 0.4, twist)
    down = P(-th * 0.8, kn * 0.3, 0.0, th * 0.45, kn * 0.65, foot * 0.8, arm_sw * 0.7, -arm_sw * 0.7, elbow * 0.9, elbow * 1.1, -bob, twist * 0.6)
    passing = P(-th * 0.15, kn * 0.12, 0.05, -th * 0.5, kn * 1.0, foot * 0.4, 0.0, 0.0, elbow, elbow, -bob * 0.2, 0.0)
    up = P(th * 0.35, kn * 0.08, foot * 0.4, -th * 0.95, kn * 0.6, -foot * 0.2, -arm_sw * 0.55, arm_sw * 0.55, elbow * 1.1, elbow * 0.9, bob * 0.35, -twist * 0.6)
    return [contact, down, passing, up]

def make_cycle(name, keys, frames):
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    n = len(keys)
    half = frames / 2
    seq = keys + [mirror(k) for k in keys] + [keys[0]]
    for i, p in enumerate(seq):
        set_pose(p)
        key_all(round(i * half / n))
    act.use_fake_user = True
    return act

def make_keys(name, timed):
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    for f, p in timed:
        set_pose(p)
        key_all(f)
    act.use_fake_user = True
    return act

# ---- клипы
b0 = base()
idle = make_keys("Idle", [
    (0, b0),
    (20, merge(b0, Chest=(0.13, 0, 0), Neck=(-0.08, 0.25, 0), Head=(0.06, 0.2, 0), Hips=(0, 0, 0.03), hips_pos=(0.015, -0.012, 0))),
    (45, merge(b0, Chest=(0.1, 0, 0), Neck=(-0.05, 0.35, 0), Head=(0.1, 0.3, 0.05), Hips=(0, 0, 0.035), hips_pos=(0.02, -0.01, 0),
              RightUpperArm=(-0.1, 0, -0.08), RightLowerArm=(-0.3, 0, 0))),
    (70, merge(b0, Chest=(0.13, 0, 0), Neck=(-0.08, 0.0, 0), Head=(0.04, 0, 0))),
    (95, merge(b0, Chest=(0.1, 0, 0), Neck=(-0.06, -0.3, 0), Head=(0.08, -0.25, -0.04), Hips=(0, 0, -0.03), hips_pos=(-0.015, -0.012, 0),
              LeftUpperArm=(-0.1, 0, 0.08), LeftLowerArm=(-0.28, 0, 0))),
    (120, b0),
])
walk = make_cycle("Walk", gait(th=0.3, kn=0.85, arm_sw=0.2, elbow=-0.28, lean=0.05, bob=0.025, twist=0.06, foot=0.2), 32)
run = make_cycle("Run", gait(th=0.55, kn=1.45, arm_sw=0.45, elbow=-1.2, lean=0.16, bob=0.06, twist=0.12, foot=0.35), 24)
sprint = make_cycle("Sprint", gait(th=0.8, kn=1.8, arm_sw=0.7, elbow=-1.45, lean=0.3, bob=0.07, twist=0.15, foot=0.45), 20)
air = merge(base(0.1), LeftUpperLeg=(-0.75, 0, 0.05), LeftLowerLeg=(1.1, 0, 0), RightUpperLeg=(0.2, 0, -0.05), RightLowerLeg=(0.7, 0, 0),
            LeftUpperArm=(-0.45, 0, 0.6), RightUpperArm=(-0.2, 0, -0.65), LeftLowerArm=(-0.5, 0, 0), RightLowerArm=(-0.4, 0, 0))
air2 = merge(air, LeftUpperArm=(-0.35, 0, 0.7), RightUpperArm=(-0.3, 0, -0.75))
fall = make_keys("Fall", [(0, air), (15, air2), (30, air)])
jump = make_keys("Jump", [
    (0, merge(base(0.25), LeftUpperLeg=(-0.5, 0, 0), RightUpperLeg=(-0.5, 0, 0), LeftLowerLeg=(0.9, 0, 0), RightLowerLeg=(0.9, 0, 0),
              LeftFoot=(-0.4, 0, 0), RightFoot=(-0.4, 0, 0), hips_pos=(0, -0.2, 0), LeftUpperArm=(0.4, 0, 0.15), RightUpperArm=(0.4, 0, -0.15))),
    (6, merge(base(0.0), LeftUpperLeg=(-0.2, 0, 0), RightUpperLeg=(0.1, 0, 0), LeftFoot=(0.4, 0, 0), RightFoot=(0.4, 0, 0),
              LeftUpperArm=(-0.9, 0, 0.3), RightUpperArm=(-0.7, 0, -0.3))),
    (14, air),
])
land = make_keys("Land", [
    (0, air),
    (4, merge(base(0.3), LeftUpperLeg=(-0.6, 0, 0.03), RightUpperLeg=(-0.6, 0, -0.03), LeftLowerLeg=(1.1, 0, 0), RightLowerLeg=(1.1, 0, 0),
              LeftFoot=(-0.5, 0, 0), RightFoot=(-0.5, 0, 0), hips_pos=(0, -0.25, 0), LeftUpperArm=(-0.3, 0, 0.3), RightUpperArm=(-0.3, 0, -0.3))),
    (14, b0),
])

# NLA-дорожки, чтобы экспортер увидел все клипы
arm.animation_data.action = None
for act in (idle, walk, run, sprint, fall, jump, land):
    tr = arm.animation_data.nla_tracks.new()
    tr.name = act.name
    tr.strips.new(act.name, int(act.frame_range[0]), act)

if render_dir:
    os.makedirs(render_dir, exist_ok=True)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN')); sun.data.energy = 3; sc.collection.objects.link(sun)
    sun.rotation_euler = (0.6, 0.2, -0.4)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 8
    sc.render.resolution_x = 360; sc.render.resolution_y = 480
    shots = [("idle_front", idle, 0, (0, -3.2, 1.0), (math.radians(90), 0, 0)),
             ("idle_hand", idle, 0, (0.9, -1.4, 0.9), (math.radians(90), 0, math.radians(35))),
             ("walk_side", walk, 0, (3.2, 0, 1.0), (math.radians(90), 0, math.radians(90))),
             ("walk_side2", walk, 8, (3.2, 0, 1.0), (math.radians(90), 0, math.radians(90))),
             ("run_side", run, 0, (3.2, 0, 1.0), (math.radians(90), 0, math.radians(90))),
             ("sprint_side", sprint, 9, (3.2, 0, 1.0), (math.radians(90), 0, math.radians(90)))]
    for nm, act, fr, loc, rot in shots:
        for t in arm.animation_data.nla_tracks:
            t.mute = True
        arm.animation_data.action = act
        sc.frame_set(fr)
        cam.location = loc; cam.rotation_euler = rot
        sc.render.filepath = os.path.join(render_dir, nm + ".png")
        bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None
    for t in arm.animation_data.nla_tracks:
        t.mute = False

print("ANIMS", [x.name for x in bpy.data.actions], flush=True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88,
                          export_skins=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_force_sampling=True, export_yup=True)
