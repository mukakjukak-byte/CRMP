extends CharacterBody3D
## Игрок: движение как в КРМП (джойстик — шаг/трусца, кнопка «Бег» — спринт),
## камера от третьего лица, прыжок. На ПК: WASD, Shift — бег, Пробел — прыжок, мышь — обзор.

const WALK_SPEED := 1.75
const JOG_SPEED := 4.2
const SPRINT_SPEED := 7.0
const JUMP_VELOCITY := 4.6
const GRAVITY := 14.0
const TURN_SPEED := 9.0

var hud: Node
var model: Node3D            # узел модели с методом update_anim()
var cam_yaw := 0.0
var cam_pitch := -0.25

var _yaw_node: Node3D
var _pitch_node: Node3D
var _spring: SpringArm3D
var camera: Camera3D
var _jumping := false
var scooter := false          # едет на самокате из проката
const SCOOTER_SPEED := 9.0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.875
	add_child(col)
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50)

	_yaw_node = Node3D.new()
	_yaw_node.top_level = true
	add_child(_yaw_node)
	_pitch_node = Node3D.new()
	_yaw_node.add_child(_pitch_node)
	_spring = SpringArm3D.new()
	_spring.spring_length = 3.6
	_spring.margin = 0.2
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	_spring.shape = sph
	_spring.add_excluded_object(get_rid())
	_pitch_node.add_child(_spring)
	camera = Camera3D.new()
	camera.fov = 70
	camera.far = 600
	_spring.add_child(camera)
	camera.current = true


func _unhandled_input(event: InputEvent) -> void:
	# обзор мышью на ПК (правая кнопка зажата)
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		cam_yaw -= event.relative.x * 0.005
		cam_pitch = clamp(cam_pitch - event.relative.y * 0.004, -1.2, 0.6)


func _physics_process(delta: float) -> void:
	# --- ввод ---
	var mv := Vector2.ZERO
	var run := false
	var jump := false
	if hud:
		mv = hud.move_vec
		run = hud.run_held
		jump = hud.jump_requested
		hud.jump_requested = false
		var ld: Vector2 = hud.look_delta
		hud.look_delta = Vector2.ZERO
		cam_yaw -= ld.x * 0.006
		cam_pitch = clamp(cam_pitch - ld.y * 0.005, -1.2, 0.6)
	var kb := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	if kb != Vector2.ZERO:
		mv = kb.normalized() * (0.5 if Input.is_key_pressed(KEY_ALT) else 1.0)
	if Input.is_key_pressed(KEY_SHIFT):
		run = true
	if Input.is_key_pressed(KEY_SPACE):
		jump = true
	if Input.is_key_pressed(KEY_LEFT):
		cam_yaw += 2.0 * delta
	if Input.is_key_pressed(KEY_RIGHT):
		cam_yaw -= 2.0 * delta

	# --- направление относительно камеры ---
	var fwd := Vector3(-sin(cam_yaw), 0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0, -sin(cam_yaw))
	var amount: float = clamp(mv.length(), 0.0, 1.0)
	var dir := (right * mv.x + fwd * mv.y)
	if dir.length() > 0.001:
		dir = dir.normalized()

	var target_speed := 0.0
	if amount > 0.08 and scooter:
		target_speed = SCOOTER_SPEED * amount
	elif amount > 0.08:
		if run:
			target_speed = SPRINT_SPEED
		elif amount < 0.6:
			target_speed = WALK_SPEED
		else:
			target_speed = JOG_SPEED

	var hv := Vector3(velocity.x, 0, velocity.z)
	var accel := 10.0 if is_on_floor() else 2.5
	hv = hv.lerp(dir * target_speed, clamp(accel * delta, 0, 1))
	velocity.x = hv.x
	velocity.z = hv.z

	if is_on_floor():
		_jumping = false
		if jump:
			velocity.y = JUMP_VELOCITY
			_jumping = true
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()

	# --- поворот модели по движению ---
	if model and hv.length() > 0.2:
		var target_yaw := atan2(hv.x, hv.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clamp(TURN_SPEED * delta, 0, 1))

	if model and model.has_method("update_anim"):
		var sp := 0.0 if scooter else Vector3(velocity.x, 0, velocity.z).length()
		model.update_anim(delta, sp, is_on_floor(), velocity.y, run and amount > 0.08)


func _process(_delta: float) -> void:
	_yaw_node.global_position = global_position + Vector3(0, 1.55, 0)
	_yaw_node.rotation = Vector3(0, cam_yaw, 0)
	_pitch_node.rotation = Vector3(cam_pitch, 0, 0)
