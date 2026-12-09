extends Node
## Вид сверху на площадь (для разметки). Не входит в APK.
func _ready():
	var m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 90
	cam.position = Vector3(3, 80, -12)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.far = 200
	m.add_child(cam)
	cam.current = true
	m.hud.visible = false
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/claude-0/s/965701162363/scratchpad/top.png")
	get_tree().quit()
