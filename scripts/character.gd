extends Node3D
## Персонаж со скелетом и процедурными анимациями в стиле КРМП (GTA SA):
## стойка (с дыханием и покачиванием), шаг, трусца, спринт, прыжок, падение.
## Работает с любым гуманоидным скелетом — имена костей ищутся по списку синонимов.

@export var model_path := "res://models/bomzh.glb"
@export var hunch := 0.18          # сутулость (у бомжа побольше)
@export var idle_variation := 0.0  # сдвиг фазы для NPC

var skeleton: Skeleton3D
var _b := {}                       # имя -> индекс кости
var _rest_local := {}              # индекс -> Quaternion (локальный покой)
var _rest_global := {}             # индекс -> Quaternion (глобальный покой)
var _hips_rest_pos := Vector3.ZERO
var _phase := 0.0
var _t := 0.0
var _speed_s := 0.0                # сглаженная скорость
var _air := 0.0                    # вес позы в воздухе
var _land := 0.0                   # приседание при приземлении
var _was_floor := true
var _leg_len := 0.9
var _corr := {}                    # поправка T/A-позы для рук

const ALIASES := {
	"hips": ["Hips", "mixamorig:Hips", "pelvis", "Pelvis", "hip"],
	"spine": ["Spine", "mixamorig:Spine", "spine_01", "Spine1"],
	"chest": ["Chest", "mixamorig:Spine2", "mixamorig:Spine1", "spine_03", "Spine2", "UpperChest"],
	"neck": ["Neck", "mixamorig:Neck", "neck_01"],
	"head": ["Head", "mixamorig:Head", "head"],
	"l_arm": ["LeftUpperArm", "mixamorig:LeftArm", "upperarm_l", "LeftArm"],
	"l_fore": ["LeftLowerArm", "mixamorig:LeftForeArm", "lowerarm_l", "LeftForeArm"],
	"l_hand": ["LeftHand", "mixamorig:LeftHand", "hand_l"],
	"r_arm": ["RightUpperArm", "mixamorig:RightArm", "upperarm_r", "RightArm"],
	"r_fore": ["RightLowerArm", "mixamorig:RightForeArm", "lowerarm_r", "RightForeArm"],
	"r_hand": ["RightHand", "mixamorig:RightHand", "hand_r"],
	"l_thigh": ["LeftUpperLeg", "mixamorig:LeftUpLeg", "thigh_l", "LeftUpLeg"],
	"l_shin": ["LeftLowerLeg", "mixamorig:LeftLeg", "calf_l", "LeftLeg"],
	"l_foot": ["LeftFoot", "mixamorig:LeftFoot", "foot_l"],
	"r_thigh": ["RightUpperLeg", "mixamorig:RightUpLeg", "thigh_r", "RightUpLeg"],
	"r_shin": ["RightLowerLeg", "mixamorig:RightLeg", "calf_r", "RightLeg"],
	"r_foot": ["RightFoot", "mixamorig:RightFoot", "foot_r"],
}

# Параметры походок: [каденс (циклов/с), бедро, колено, руки, локоть, наклон, подпрыгивание, поворот таза]
const GAIT_WALK := [0.95, 0.42, 0.85, 0.32, -0.28, 0.04, 0.025, 0.08]
const GAIT_JOG := [1.32, 0.68, 1.35, 0.55, -1.25, 0.14, 0.055, 0.12]
const GAIT_SPRINT := [1.6, 0.95, 1.7, 0.85, -1.45, 0.3, 0.07, 0.14]


func _ready() -> void:
	var ps: PackedScene = load(model_path)
	if ps == null:
		push_warning("Модель не найдена: " + model_path)
		return
	var inst := ps.instantiate()
	add_child(inst)
	skeleton = _find_skeleton(inst)
	if skeleton == null:
		return
	for key in ALIASES:
		for n in ALIASES[key]:
			var i := skeleton.find_bone(n)
			if i != -1:
				_b[key] = i
				break
	for key in _b:
		var i: int = _b[key]
		_rest_local[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
		_rest_global[i] = skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
	if _b.has("hips"):
		_hips_rest_pos = skeleton.get_bone_rest(_b.hips).origin
		_leg_len = max(0.3, skeleton.get_bone_global_rest(_b.hips).origin.y)
	# если руки в покое разведены (T/A-поза) — опускаем их вдоль тела
	for side in [["l_arm", "l_fore"], ["r_arm", "r_fore"]]:
		if _b.has(side[0]) and _b.has(side[1]):
			var d: Vector3 = skeleton.get_bone_global_rest(_b[side[1]]).origin - skeleton.get_bone_global_rest(_b[side[0]]).origin
			var ang := atan2(d.x, -d.y)
			_corr[side[0]] = Quaternion(Vector3(0, 0, 1), -ang)
	_phase = idle_variation * TAU
	_t = idle_variation * 10.0


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null


## Поворот кости вокруг осей пространства модели (x — тангаж, y — рысканье, z — крен).
func _rot(key: String, e: Vector3) -> void:
	if not _b.has(key):
		return
	var i: int = _b[key]
	var q := Quaternion.from_euler(e)
	if _corr.has(key):
		q = q * _corr[key]
	var g: Quaternion = _rest_global[i]
	skeleton.set_bone_pose_rotation(i, _rest_local[i] * (g.inverse() * q * g))


func _gait(speed: float) -> Array:
	var out := []
	var a: Array
	var b: Array
	var t: float
	if speed < 1.75:
		a = GAIT_WALK; b = GAIT_WALK; t = 0.0
	elif speed < 4.2:
		a = GAIT_WALK; b = GAIT_JOG; t = (speed - 1.75) / (4.2 - 1.75)
	else:
		a = GAIT_JOG; b = GAIT_SPRINT; t = clamp((speed - 4.2) / (7.0 - 4.2), 0.0, 1.0)
	for k in a.size():
		out.append(lerp(float(a[k]), float(b[k]), t))
	return out


func update_anim(delta: float, speed: float, on_floor: bool, vy: float, _sprint: bool) -> void:
	if skeleton == null:
		return
	_t += delta
	_speed_s = lerp(_speed_s, speed, clamp(delta * 8.0, 0.0, 1.0))
	_air = move_toward(_air, 0.0 if on_floor else 1.0, delta * 6.0)
	if on_floor and not _was_floor:
		_land = 1.0
	_was_floor = on_floor
	_land = move_toward(_land, 0.0, delta * 4.0)

	var g := _gait(_speed_s)
	var move_w: float = clamp(_speed_s / 1.2, 0.0, 1.0)   # 0 — стоит, 1 — идёт
	_phase = fmod(_phase + delta * g[0] * TAU * max(move_w, 0.0001), TAU)
	var s := sin(_phase)
	var c := cos(_phase)
	var idle_w := 1.0 - move_w

	# --- стойка бомжа: дыхание, покачивание, осматривается ---
	var breath := sin(_t * 1.6) * 0.025
	var sway := sin(_t * 0.55) * 0.035
	var look := sin(_t * 0.33) * 0.45 + sin(_t * 0.91) * 0.12

	# --- ноги ---
	var th: float = g[1] * move_w
	var kn: float = g[2] * move_w
	var lth := -th * s
	var rth := th * s
	var lkn: float = 0.08 + kn * max(0.0, c) + 0.12 * move_w
	var rkn: float = 0.08 + kn * max(0.0, -c) + 0.12 * move_w
	# воздух: одна нога вперёд, другая поджата
	lth = lerp(lth, -0.75, _air)
	rth = lerp(rth, 0.25, _air)
	lkn = lerp(lkn, 1.1, _air)
	rkn = lerp(rkn, 0.7, _air)
	# приземление — присед
	lth -= _land * 0.45
	rth -= _land * 0.45
	lkn += _land * 0.9
	rkn += _land * 0.9

	_rot("l_thigh", Vector3(lth, 0, -sway * idle_w * 0.5))
	_rot("r_thigh", Vector3(rth, 0, -sway * idle_w * 0.5))
	_rot("l_shin", Vector3(lkn, 0, 0))
	_rot("r_shin", Vector3(rkn, 0, 0))
	_rot("l_foot", Vector3(-(lth + lkn) * 0.6 - 0.1 * move_w * max(0.0, -s), 0, 0))
	_rot("r_foot", Vector3(-(rth + rkn) * 0.6 - 0.1 * move_w * max(0.0, s), 0, 0))

	# --- таз ---
	var bob: float = -g[6] * move_w * absf(c) - _land * 0.18 - 0.03 * move_w
	var hip_drop := -(1.0 - cos(_land * 0.5)) * 0.0
	if _b.has("hips"):
		skeleton.set_bone_pose_position(_b.hips, _hips_rest_pos + Vector3(sway * 0.04 * idle_w, (bob + hip_drop) * _leg_len / 0.95, 0))
	_rot("hips", Vector3(0, g[7] * move_w * s, sway * idle_w))

	# --- корпус ---
	var lean: float = g[5] * move_w + hunch + _land * 0.25 + _air * 0.1
	_rot("spine", Vector3(lean * 0.5 + breath * 0.5, -g[7] * move_w * s * 0.7, -sway * idle_w * 0.6))
	_rot("chest", Vector3(lean * 0.5 + breath, -g[7] * move_w * s * 0.6, 0))
	_rot("neck", Vector3(-lean * 0.35, look * idle_w * 0.5, 0))
	_rot("head", Vector3(-lean * 0.3 + 0.08 * idle_w, look * idle_w * 0.5, 0))

	# --- руки (против ног, как в GTA SA) ---
	var arm: float = g[3] * move_w
	var elbow: float = g[4] * move_w - 0.18 * idle_w
	var spread := 0.12 + 0.05 * move_w
	var la := arm * s + 0.08 * idle_w
	var ra := -arm * s + 0.08 * idle_w
	la = lerp(la, -0.5, _air)
	ra = lerp(ra, 0.3, _air)
	spread = lerp(spread, 0.7, _air)
	_rot("l_arm", Vector3(la, 0, spread + breath))
	_rot("r_arm", Vector3(ra, 0, -spread - breath))
	_rot("l_fore", Vector3(elbow - max(0.0, -s) * 0.25 * move_w, 0, 0))
	_rot("r_fore", Vector3(elbow - max(0.0, s) * 0.25 * move_w, 0, 0))
	_rot("l_hand", Vector3(0, 0, 0.1))
	_rot("r_hand", Vector3(0, 0, -0.1))
