extends Node
## Тест анимации: шаг, трусца, бег — снимки сбоку.
var m
func _ready():
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.player.global_position = Vector3(-20, 0.2, 5)
	m.player.cam_yaw = PI / 2
	m.player.cam_pitch = -0.1
	for st in [[0.4, false, "shag"], [1.0, false, "trusca"], [1.0, true, "beg"]]:
		m.hud.move_vec = Vector2(0, st[0])
		m.hud.run_held = st[1]
		for k in 3:
			await get_tree().create_timer(0.23).timeout
			m.player.cam_yaw = m.player.model.rotation.y - PI / 2
			get_viewport().get_texture().get_image().save_png("/tmp/claude-0/s/965701162363/scratchpad/walk_%s_%d.png" % [st[2], k])
	get_tree().quit()
