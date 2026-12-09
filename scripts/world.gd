extends Node3D
## Локация «Автовокзал» для карты КРМП.
## Здания, забор, деревья, фонари и остановка — модели из паков (models/*.glb).
## Навес с надписью, киоск «Прокат самоката», самокаты и мелочи — собраны здесь.

const M := "res://models/"

var hud: Control
var player: CharacterBody3D
var player_model: Node3D
var _mats := {}
var _font: Font
var _rng := RandomNumberGenerator.new()
var _station_aabb: AABB
var _canopy := {}                 # front, depth, width, cx — для расстановки под навесом

# Габариты площади
const PX0 := -36.0
const PX1 := 42.0
const PZ0 := -40.0
const PZ1 := 14.0


func _ready() -> void:
	_rng.seed = 2026
	_font = load("res://fonts/DejaVuSans-Bold.ttf")
	_environment()
	_ground()
	_station()
	_shop()
	_kiosk()
	_fences()
	_road()
	_trees()
	_lamps()
	_props()
	_spawn_player()
	_snowfall()


# ---------------------------------------------------------------- утилиты
func mat(c: Color, rough := 0.9, tex: Texture2D = null, tri := 0.0, alpha := false, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s|%s" % [c, rough, tex, tri, alpha, unshaded]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = 0.2
	if tex:
		m.albedo_texture = tex
		if tri > 0.0:
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3.ONE * tri
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


func box(parent: Node, size: Vector3, pos: Vector3, m: Material, collide := true, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func cyl(parent: Node, r: float, h: float, pos: Vector3, m: Material, collide := false, rot := Vector3.ZERO, r_top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0 else r_top
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func label(parent: Node, text: String, pos: Vector3, size: int, col: Color, outline := Color(1, 1, 1), pixel := 0.01, rot_y := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = col
	l.outline_modulate = outline
	l.outline_size = int(size / 8.0)
	l.position = pos
	l.rotation.y = rot_y
	l.double_sided = false
	parent.add_child(l)
	return l


## Загрузка модели из пака. collision: "trimesh", "box" или "".
func model(file: String, pos: Vector3, rot_y_deg := 0.0, collision := "trimesh", scale := 1.0, vis_range := 0.0) -> Node3D:
	var ps: PackedScene = load(M + file)
	var n: Node3D = ps.instantiate()
	n.position = pos
	n.rotation_degrees.y = rot_y_deg
	n.scale = Vector3.ONE * scale
	add_child(n)
	for mi in _meshes(n):
		if vis_range > 0.0:
			mi.visibility_range_end = vis_range
			mi.visibility_range_end_margin = 5.0
		if collision == "trimesh":
			mi.create_trimesh_collision()
	if collision == "box":
		var bb := world_aabb(n)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bb.size
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)
		sb.global_position = bb.get_center()
	return n


## Перекрасить модель (умножить цвет текстуры)
func _tint(n: Node3D, c: Color) -> void:
	for mi in _meshes(n):
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(si)
			if m is StandardMaterial3D:
				var d: StandardMaterial3D = m.duplicate()
				d.albedo_color = c
				mi.set_surface_override_material(si, d)


func _meshes(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


func world_aabb(n: Node3D) -> AABB:
	var res := AABB()
	var first := true
	for mi in _meshes(n):
		var a: AABB = mi.global_transform * mi.get_aabb()
		if first:
			res = a
			first = false
		else:
			res = res.merge(a)
	return res


func noise_tex(freq := 0.02, size := 256, lo := Color(0.86, 0.88, 0.9), hi := Color(1, 1, 1)) -> ImageTexture:
	var fn := FastNoiseLite.new()
	fn.frequency = freq * 512.0 / size
	fn.fractal_octaves = 4
	var src := fn.get_seamless_image(size, size)
	var img := Image.create(size, size, true, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, lo.lerp(hi, src.get_pixel(x, y).r))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _stripes_tex(c1: Color, c2: Color) -> ImageTexture:
	var img := Image.create(32, 4, false, Image.FORMAT_RGB8)
	for x in 32:
		var t := 0.5 + 0.5 * sin(x / 32.0 * TAU * 2.0)
		for y in 4:
			img.set_pixel(x, y, c1.lerp(c2, t))
	return ImageTexture.create_from_image(img)


func add_map(_pos: Vector3, _size: Vector2, _col: Color, _rot := 0.0) -> void:
	pass



# ---------------------------------------------------------------- окружение
func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky_krmp.gdshader")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.85
	env.tonemap_white = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.85, 0.9)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.15
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.9, 0.8)
	sun.light_energy = 0.85
	sun.rotation_degrees = Vector3(-32, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _ground() -> void:
	# снег вокруг
	var snow := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	snow.mesh = pm
	var sm := mat(Color(1, 1, 1), 0.95, noise_tex(0.05, 256, Color(0.62, 0.6, 0.58), Color(0.78, 0.77, 0.75)), 0.05)
	snow.material_override = sm
	add_child(snow)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	sb.add_child(cs)
	add_child(sb)
	# укатанный снег на площади (как на фото — бежево-серый)
	var plaza := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(PX1 - PX0, PZ1 - PZ0)
	plaza.mesh = pp
	plaza.position = Vector3((PX0 + PX1) / 2, 0.03, (PZ0 + PZ1) / 2)
	plaza.material_override = mat(Color(1, 1, 1), 0.95, noise_tex(0.06, 256, Color(0.44, 0.41, 0.37), Color(0.6, 0.56, 0.51)), 0.06)
	add_child(plaza)
	# дорожка к вокзалу
	var path := MeshInstance3D.new()
	var ppm := PlaneMesh.new()
	ppm.size = Vector2(8, 30)
	path.mesh = ppm
	path.position = Vector3(0, 0.025, PZ1 + 15)
	path.material_override = plaza.material_override
	add_child(path)
	add_map(Vector3((PX0 + PX1) / 2, 0, (PZ0 + PZ1) / 2), Vector2(PX1 - PX0, PZ1 - PZ0), Color(0.8, 0.8, 0.82))


# ---------------------------------------------------------------- вокзал
func _station() -> void:
	var st := model("vokzal.glb", Vector3(0, 0, -26), 0, "trimesh")
	_station_aabb = world_aabb(st)
	var a := _station_aabb
	add_map(a.get_center(), Vector2(a.size.x, a.size.z), Color(0.55, 0.55, 0.6))

	# --- навес перед вокзалом (синий профнастил по краю, как на фото) ---
	var front := a.end.z + 0.5
	var depth := 11.0
	var width := a.size.x + 6.0
	var h := 5.2
	var cx := a.get_center().x
	_canopy = {"front": front, "depth": depth, "width": width, "cx": cx}
	var cv := Node3D.new()
	cv.position = Vector3(cx, 0, front + depth / 2)
	add_child(cv)
	var blue := mat(Color(1, 1, 1), 0.6, _stripes_tex(Color(0.1, 0.35, 0.75), Color(0.2, 0.5, 0.9)), 2.0)
	var under := mat(Color(0.78, 0.72, 0.6), 0.9)
	var steel := mat(Color(0.55, 0.56, 0.58), 0.5)
	box(cv, Vector3(width, 0.25, depth), Vector3(0, h, 0), under, false)          # плита
	box(cv, Vector3(width + 0.2, 0.6, 0.12), Vector3(0, h + 0.1, depth / 2), blue, false)   # перед
	box(cv, Vector3(width + 0.2, 0.6, 0.12), Vector3(0, h + 0.1, -depth / 2), blue, false)
	box(cv, Vector3(0.12, 0.6, depth), Vector3(width / 2, h + 0.1, 0), blue, false)
	box(cv, Vector3(0.12, 0.6, depth), Vector3(-width / 2, h + 0.1, 0), blue, false)
	# балки
	for i in 9:
		var x: float = lerp(-width / 2 + 0.6, width / 2 - 0.6, i / 8.0)
		box(cv, Vector3(0.18, 0.3, depth), Vector3(x, h - 0.25, 0), steel, false)
	# столбы
	for row in [depth / 2 - 0.8]:
		for i in 6:
			var x: float = lerp(-width / 2 + 1.5, width / 2 - 1.5, i / 5.0)
			cyl(cv, 0.15, h, Vector3(x, h / 2, row), steel, true)
	# платформа под навесом
	box(cv, Vector3(width, 0.18, depth + 0.5), Vector3(0, 0.09, 0), mat(Color(1, 1, 1), 0.95, noise_tex(0.1, 128, Color(0.55, 0.54, 0.52), Color(0.7, 0.69, 0.66)), 0.3))
	# скамейки
	for i in 4:
		var x: float = lerp(-width / 2 + 4.0, width / 2 - 4.0, i / 3.0)
		_bench(cv, Vector3(x, 0.18, -depth / 2 + 1.6))
	add_map(cv.position, Vector2(width, depth), Color(0.25, 0.45, 0.85))


func _bench(parent: Node3D, pos: Vector3) -> void:
	var b := Node3D.new()
	b.position = pos
	parent.add_child(b)
	var wood := mat(Color(0.45, 0.3, 0.18), 0.8)
	var iron := mat(Color(0.15, 0.15, 0.16), 0.5)
	for i in 3:
		box(b, Vector3(2.0, 0.05, 0.12), Vector3(0, 0.45, -0.15 + i * 0.15), wood, false)
	for i in 2:
		box(b, Vector3(2.0, 0.1, 0.04), Vector3(0, 0.65 + i * 0.15, -0.28), wood, false, Vector3(-0.2, 0, 0))
	for x in [-0.85, 0.85]:
		box(b, Vector3(0.06, 0.45, 0.45), Vector3(x, 0.22, -0.05), iron, false)
	box(b, Vector3(2.0, 0.5, 0.5), Vector3(0, 0.25, -0.05), mat(Color(0, 0, 0, 0), 1, null, 0, true), true).visible = false


# ---------------------------------------------------------------- магазин
func _shop() -> void:
	var a := _station_aabb
	# как на фото: справа от вокзала у восточного забора, вход смотрит на площадь
	var pos := Vector3(PX1 - 8.5, 0, _canopy.front + _canopy.depth + 3.0)
	var sh := model("magazin.glb", pos, -90, "trimesh")
	var bb := world_aabb(sh)
	add_map(bb.get_center(), Vector2(bb.size.x, bb.size.z), Color(0.65, 0.35, 0.3))
	# мусорный контейнер рядом
	var green := mat(Color(0.12, 0.3, 0.14), 0.7)
	var cont := Node3D.new()
	cont.position = Vector3(bb.position.x + 2.0, 0, bb.position.z - 1.4)
	add_child(cont)
	box(cont, Vector3(1.0, 1.1, 1.8), Vector3(0, 0.65, 0), green)
	box(cont, Vector3(1.05, 0.08, 1.85), Vector3(0, 1.24, 0), mat(Color(0.12, 0.12, 0.12)), false, Vector3(0, 0, 0.08))


# ---------------------------------------------------------------- прокат самоката
func _kiosk() -> void:
	var a := _station_aabb
	var k := Node3D.new()
	# как на фото (С на разметке): в правой части под навесом, фасадом на площадь
	k.position = Vector3(_canopy.cx + _canopy.width * 0.3, 0, _canopy.front + _canopy.depth * 0.4)
	add_child(k)
	var frame := mat(Color(0.72, 0.74, 0.76), 0.4)
	var dark := mat(Color(0.2, 0.22, 0.25), 0.5)
	var glass := mat(Color(0.55, 0.75, 0.85, 0.45), 0.1, null, 0, true)
	box(k, Vector3(4.2, 0.2, 3.0), Vector3(0, 0.1, 0), dark)
	box(k, Vector3(4.6, 0.25, 3.4), Vector3(0, 2.95, 0), frame, false)
	box(k, Vector3(4.2, 2.7, 0.1), Vector3(0, 1.55, -1.45), frame, false)
	box(k, Vector3(0.1, 2.7, 3.0), Vector3(-2.05, 1.55, 0), frame, false)
	box(k, Vector3(0.1, 2.7, 3.0), Vector3(2.05, 1.55, 0), frame, false)
	box(k, Vector3(4.2, 2.7, 3.0), Vector3(0, 1.55, 0), glass, true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-1.4, 0.0, 1.4]:
		box(k, Vector3(0.08, 2.7, 0.08), Vector3(x, 1.55, 1.5), frame, false)
	box(k, Vector3(4.2, 0.9, 0.2), Vector3(0, 0.65, 1.45), frame, false)
	# вывеска
	box(k, Vector3(4.4, 0.6, 0.12), Vector3(0, 3.4, 1.5), mat(Color(0.95, 0.45, 0.1), 0.5), false)
	label(k, "ПРОКАТ САМОКАТА", Vector3(0, 3.4, 1.58), 64, Color(1, 1, 1), Color(0.6, 0.25, 0.05), 0.0085)
	# самокаты у киоска
	for i in 5:
		_scooter(k, Vector3(-2.2 + i * 1.1, 0.18, 2.6), 0.2)
	add_map(k.position, Vector2(4.2, 3.0), Color(0.95, 0.5, 0.1))


func _scooter(parent: Node3D, pos: Vector3, rot := 0.0) -> Node3D:
	var s := Node3D.new()
	s.position = pos
	s.rotation.y = rot
	parent.add_child(s)
	var body := mat(Color(0.15, 0.75, 0.35), 0.4)
	var black := mat(Color(0.08, 0.08, 0.08), 0.6)
	box(s, Vector3(0.16, 0.06, 0.85), Vector3(0, 0.14, 0), body, false)
	cyl(s, 0.1, 0.05, Vector3(0, 0.1, 0.45), black, false, Vector3(0, 0, PI / 2))
	cyl(s, 0.1, 0.05, Vector3(0, 0.1, -0.42), black, false, Vector3(0, 0, PI / 2))
	cyl(s, 0.025, 1.05, Vector3(0, 0.65, 0.47), body, false, Vector3(-0.12, 0, 0))
	cyl(s, 0.02, 0.5, Vector3(0, 1.17, 0.53), black, false, Vector3(0, 0, PI / 2))
	return s


# ---------------------------------------------------------------- забор
func _fences() -> void:
	var seg := 2.0
	_fence_line(Vector3(PX0, 0, PZ0), Vector3(PX0, 0, PZ1), seg)
	_fence_line(Vector3(PX1, 0, PZ0), Vector3(PX1, 0, PZ1), seg)
	_fence_line(Vector3(PX0, 0, PZ0), Vector3(PX1, 0, PZ0), seg)
	_fence_line(Vector3(PX0, 0, PZ1), Vector3(-4, 0, PZ1), seg)
	_fence_line(Vector3(4, 0, PZ1), Vector3(PX1, 0, PZ1), seg)
	# забор вдоль дорожки к вокзалу (как на фото)
	_fence_line(Vector3(-4, 0, PZ1), Vector3(-4, 0, PZ1 + 26), seg)
	_fence_line(Vector3(4, 0, PZ1), Vector3(4, 0, PZ1 + 26), seg)


func _fence_line(a: Vector3, b: Vector3, seg: float) -> void:
	var d := b - a
	var n := int(round(d.length() / seg))
	var yaw := atan2(d.x, d.z) + PI / 2
	for i in n:
		var p := a + d * ((i + 0.5) / n)
		model("zabor.glb", p, rad_to_deg(yaw), "", 1.0, 90.0)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.25, 1.4, d.length())
	cs.shape = sh
	sb.add_child(cs)
	sb.position = (a + b) / 2 + Vector3(0, 0.7, 0)
	sb.rotation.y = atan2(d.x, d.z)
	add_child(sb)
	add_map((a + b) / 2, Vector2(0.6, d.length()), Color(0.15, 0.15, 0.15), -atan2(d.x, d.z))


# ---------------------------------------------------------------- дорога
func _road() -> void:
	var rx := PX1 + 9.0
	for i in 12:
		model("doroga.glb", Vector3(rx, -0.44, -70 + i * 12), 90, "", 1.0, 120.0)
	add_map(Vector3(rx, 0, 0), Vector2(6, 150), Color(0.35, 0.35, 0.38))
	# остановки у дороги
	model("ostanovka.glb", Vector3(rx - 5.0, 0, -10), -90, "trimesh")
	model("ostanovka.glb", Vector3(rx - 5.0, 0, 6), -90, "trimesh")


# ---------------------------------------------------------------- деревья и кусты
func _trees() -> void:
	var spots := []
	# ряд за вокзалом
	for i in 9:
		spots.append(Vector3(lerp(PX0 + 4, PX1 - 4, i / 8.0) + _rng.randf_range(-2, 2), 0, PZ0 - 6 + _rng.randf_range(-2, 2)))
	# вдоль боковых заборов (внутри и снаружи)
	for i in 6:
		var z: float = lerp(PZ0 + 6, PZ1 - 4, i / 5.0)
		spots.append(Vector3(PX0 - 5 + _rng.randf_range(-1.5, 1.5), 0, z))
		spots.append(Vector3(PX0 + 4 + _rng.randf_range(-1, 1), 0, z + 2))
	# у дорожки
	for i in 4:
		spots.append(Vector3(-9, 0, PZ1 + 5 + i * 6))
		spots.append(Vector3(9, 0, PZ1 + 5 + i * 6))
	# дальний фон
	for i in 18:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(70, 110)
		spots.append(Vector3(cos(ang) * r, 0, sin(ang) * r))
	for p in spots:
		var t := model("bereza.glb", p, _rng.randf_range(0, 360), "", _rng.randf_range(0.8, 1.15), 160.0)
		cyl(self, 0.25, 3.0, p + Vector3(0, 1.5, 0), mat(Color(0, 0, 0, 0), 1, null, 0, true), true).visible = false
		add_map(p, Vector2(3, 3), Color(0.55, 0.7, 0.55))
	# кусты у фасада вокзала
	var a := _station_aabb
	for x in [a.position.x + 2, a.position.x + 6, a.end.x - 6, a.end.x - 2]:
		var k := model("kusty.glb", Vector3(x, 0, a.end.z + 12.5), 0, "box")
		_tint(k, Color(0.42, 0.3, 0.36))


# ---------------------------------------------------------------- фонари
func _lamps() -> void:
	var pts := [Vector3(-6, 0, PZ1 + 8), Vector3(6, 0, PZ1 + 20), Vector3(-6, 0, PZ1 + 24),
		Vector3(PX0 + 2, 0, -8), Vector3(PX1 - 2, 0, -14), Vector3(PX0 + 2, 0, 8), Vector3(PX1 - 2, 0, 8),
		Vector3(-14, 0, 10), Vector3(14, 0, 10)]
	for p in pts:
		model("fonar.glb", p, _rng.randf_range(0, 360), "box", 1.0, 120.0)


# ---------------------------------------------------------------- мелочи
func _props() -> void:
	var a := _station_aabb
	# биотуалеты за киоском
	var pt := mat(Color(0.45, 0.55, 0.62), 0.6)
	for i in 2:
		var p := Vector3(a.end.x + 7.2 + i * 1.4, 0, a.end.z - 2.5)
		box(self, Vector3(1.2, 2.3, 1.2), p + Vector3(0, 1.15, 0), pt)
		box(self, Vector3(1.25, 0.1, 1.25), p + Vector3(0, 2.35, 0), mat(Color(0.3, 0.38, 0.45), 0.6), false)
	# урны
	for x in [-8.0, 8.0]:
		cyl(self, 0.25, 0.7, Vector3(x, 0.35, a.end.z + 12.0), mat(Color(0.2, 0.25, 0.22), 0.6), true)


# ---------------------------------------------------------------- игрок и NPC
func _spawn_player() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	hud = Control.new()
	hud.set_script(load("res://scripts/hud.gd"))
	cl.add_child(hud)

	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/player.gd"))
	player.position = Vector3(0, 0.2, PZ1 + 20)
	add_child(player)
	player_model = Node3D.new()
	player_model.set_script(load("res://scripts/character.gd"))
	player_model.set("model_path", "res://models/igrok.glb")
	player_model.rotation.y = PI
	player.add_child(player_model)
	player.model = player_model
	player.hud = hud
	player.cam_yaw = 0.0


func _snowfall() -> void:
	var p := CPUParticles3D.new()
	p.amount = 500
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 0.5, 22)
	p.direction = Vector3(0.2, -1, 0.1)
	p.spread = 15
	p.gravity = Vector3(0, -0.6, 0)
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.0
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	p.position = Vector3(0, 12, 0)
	p.local_coords = false
	player.add_child(p)
