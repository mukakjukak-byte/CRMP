extends Node
## Тест: делает скриншоты локации с разных ракурсов (не входит в APK).
var main: Node3D
var cams := []
var i := 0
var t := 0.0

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)

func _process(delta: float) -> void:
	t += delta
	if t < 1.5:
		return
	var p: CharacterBody3D = main.player
	var shots := [
		[Vector3(0, 0, 34), 0.0, -0.08, "1_ot_dorozhki"],
		[Vector3(-30, 0, -10), -1.25, -0.05, "2_sboku"],
		[Vector3(14, 0, -6), -1.57, -0.1, "3_magazin"],
		[Vector3(2, 0, 2), 0.15, 0.05, "4_navec"],
	]
	if i >= shots.size():
		get_tree().quit()
		return
	if t < 1.5 + i * 1.0 + 0.9:
		var s = shots[i]
		p.global_position = s[0] + Vector3(0, 0.2, 0)
		p.cam_yaw = s[1]
		p.cam_pitch = s[2]
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/claude-0/s/965701162363/scratchpad/shot_%s.png" % shots[i][3])
	i += 1
