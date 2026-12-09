extends Node3D
## Персонаж: модель со скелетом и готовыми анимациями (ключевые кадры из Blender,
## см. tools/blender/animate.py). Здесь анимации только переключаются и смешиваются:
## Idle / Walk / Run / Sprint по скорости, Fall в воздухе, Jump и Land разово.

@export var model_path := "res://models/bomzh.glb"

const WALK_SPEED := 1.75
const RUN_SPEED := 4.2
const SPRINT_SPEED := 7.0

var tree: AnimationTree
var _speed_s := 0.0
var _air := 0.0
var _was_floor := true
var _air_time := 0.0


func _ready() -> void:
	var inst: Node3D = (load(model_path) as PackedScene).instantiate()
	add_child(inst)
	var player: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
	if player == null:
		push_warning("В модели нет анимаций: " + model_path)
		return
	for n: String in ["Idle", "Walk", "Run", "Sprint", "Fall"]:
		if player.has_animation(n):
			player.get_animation(n).loop_mode = Animation.LOOP_LINEAR

	var bt := AnimationNodeBlendTree.new()
	var move := AnimationNodeBlendSpace1D.new()
	move.min_space = 0.0
	move.max_space = SPRINT_SPEED
	move.sync = true
	var names: Array[String] = ["Idle", "Walk", "Run", "Sprint"]
	var points: Array[float] = [0.0, WALK_SPEED, RUN_SPEED, SPRINT_SPEED]
	for i in names.size():
		var an := AnimationNodeAnimation.new()
		an.animation = StringName(names[i])
		move.add_blend_point(an, points[i])
	bt.add_node("move", move, Vector2(0, 0))

	var fall := AnimationNodeAnimation.new()
	fall.animation = &"Fall"
	bt.add_node("fall", fall, Vector2(0, 200))
	bt.add_node("air", AnimationNodeBlend2.new(), Vector2(250, 0))

	var jump := AnimationNodeAnimation.new()
	jump.animation = &"Jump"
	bt.add_node("jump_anim", jump, Vector2(250, 200))
	var jump_shot := AnimationNodeOneShot.new()
	jump_shot.fadein_time = 0.06
	jump_shot.fadeout_time = 0.15
	bt.add_node("jump", jump_shot, Vector2(500, 0))

	var land := AnimationNodeAnimation.new()
	land.animation = &"Land"
	bt.add_node("land_anim", land, Vector2(500, 200))
	var land_shot := AnimationNodeOneShot.new()
	land_shot.fadein_time = 0.05
	land_shot.fadeout_time = 0.2
	bt.add_node("land", land_shot, Vector2(750, 0))

	bt.connect_node("air", 0, "move")
	bt.connect_node("air", 1, "fall")
	bt.connect_node("jump", 0, "air")
	bt.connect_node("jump", 1, "jump_anim")
	bt.connect_node("land", 0, "jump")
	bt.connect_node("land", 1, "land_anim")
	bt.connect_node("output", 0, "land")

	tree = AnimationTree.new()
	tree.tree_root = bt
	inst.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true


## speed — горизонтальная скорость, vy — вертикальная скорость.
func update_anim(delta: float, speed: float, on_floor: bool, vy: float, _sprint: bool) -> void:
	if tree == null:
		return
	_speed_s = lerpf(_speed_s, speed, clampf(delta * 8.0, 0.0, 1.0))
	tree.set("parameters/move/blend_position", _speed_s)

	if on_floor:
		_air_time = 0.0
	else:
		_air_time += delta
	# короткие отрывы (ступеньки) не считаем прыжком
	var in_air := not on_floor and (_air_time > 0.15 or vy > 0.5)
	_air = move_toward(_air, 1.0 if in_air else 0.0, delta * 6.0)
	tree.set("parameters/air/blend_amount", _air)

	if _was_floor and not on_floor and vy > 0.5:
		tree.set("parameters/jump/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if not _was_floor and on_floor and _air > 0.5:
		tree.set("parameters/jump/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		tree.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_was_floor = on_floor
