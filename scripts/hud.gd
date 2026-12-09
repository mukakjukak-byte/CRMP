extends Control
## Управление с телефона: джойстик слева, обзор пальцем справа,
## кнопки «Бег» и «Прыжок». Больше ничего на экране нет.

var move_vec := Vector2.ZERO      # x — вправо, y — вперёд
var look_delta := Vector2.ZERO    # сдвиг камеры пальцем
var run_held := false
var jump_requested := false

var _joy_idx := -1
var _joy_center := Vector2.ZERO
var _joy_knob := Vector2.ZERO
var _look_idx := -1
var _run_idx := -1
var _jump_idx := -1

const JOY_R := 90.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _scr() -> Vector2:
	return get_viewport_rect().size


func _run_btn() -> Vector2:
	var s := _scr()
	return Vector2(s.x - 120, s.y - 130)


func _jump_btn() -> Vector2:
	var s := _scr()
	return Vector2(s.x - 255, s.y - 85)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.distance_to(_run_btn()) < 70:
				_run_idx = event.index
				run_held = true
			elif p.distance_to(_jump_btn()) < 55:
				_jump_idx = event.index
				jump_requested = true
			elif p.x < _scr().x * 0.42 and p.y > _scr().y * 0.3 and _joy_idx == -1:
				_joy_idx = event.index
				_joy_center = p
				_joy_knob = Vector2.ZERO
			elif _look_idx == -1:
				_look_idx = event.index
		else:
			if event.index == _joy_idx:
				_joy_idx = -1
				_joy_knob = Vector2.ZERO
				move_vec = Vector2.ZERO
			if event.index == _look_idx:
				_look_idx = -1
			if event.index == _run_idx:
				_run_idx = -1
				run_held = false
			if event.index == _jump_idx:
				_jump_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == _joy_idx:
			var v: Vector2 = event.position - _joy_center
			if v.length() > JOY_R:
				v = v.normalized() * JOY_R
			_joy_knob = v
			move_vec = Vector2(v.x, -v.y) / JOY_R
		elif event.index == _look_idx:
			look_delta += event.relative


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var s := _scr()
	# джойстик (появляется там, куда поставил палец)
	var jc := _joy_center if _joy_idx != -1 else Vector2(190, s.y - 190)
	draw_circle(jc, JOY_R, Color(0, 0, 0, 0.22))
	draw_arc(jc, JOY_R, 0, TAU, 48, Color(1, 1, 1, 0.3), 3)
	draw_circle(jc + _joy_knob, 38, Color(1, 1, 1, 0.5))

	# бег — бегущий человечек, как в КРМП
	var rb := _run_btn()
	draw_circle(rb, 62, Color(1, 1, 1, 0.4) if run_held else Color(0, 0, 0, 0.25))
	draw_arc(rb, 62, 0, TAU, 48, Color(1, 1, 1, 0.45), 3)
	_draw_runner(rb, Color(1, 1, 1, 0.9))

	# прыжок
	var jb := _jump_btn()
	draw_circle(jb, 48, Color(0, 0, 0, 0.25))
	draw_arc(jb, 48, 0, TAU, 40, Color(1, 1, 1, 0.45), 3)
	draw_colored_polygon(PackedVector2Array([jb + Vector2(0, -22), jb + Vector2(20, 4), jb + Vector2(7, 4), jb + Vector2(7, 20), jb + Vector2(-7, 20), jb + Vector2(-7, 4), jb + Vector2(-20, 4)]), Color(1, 1, 1, 0.85))


func _draw_runner(c: Vector2, col: Color) -> void:
	draw_circle(c + Vector2(6, -26), 7, col)
	draw_line(c + Vector2(4, -16), c + Vector2(-4, 6), col, 6)
	draw_line(c + Vector2(-4, 6), c + Vector2(10, 16), col, 5)
	draw_line(c + Vector2(10, 16), c + Vector2(6, 30), col, 5)
	draw_line(c + Vector2(-4, 6), c + Vector2(-14, 22), col, 5)
	draw_line(c + Vector2(-14, 22), c + Vector2(-26, 22), col, 5)
	draw_line(c + Vector2(2, -12), c + Vector2(18, -2), col, 5)
	draw_line(c + Vector2(2, -12), c + Vector2(-14, -8), col, 5)
	draw_line(c + Vector2(-14, -8), c + Vector2(-20, 2), col, 5)
