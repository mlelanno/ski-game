extends Node3D
## Chaque modèle du mobilier et de la faune, seul, sous six angles, avec un skieur de 1,80 m pour l'échelle.
## godot --path game res://tests/v3_decor_planches.tscn -- <dossier> <préfixes séparés par des virgules>

const TAILLES := {"filet": Vector3(5, 1, 1), "fanions": Vector3(5, 1, 1), "pont_travee": Vector3(3, 1, 5), "pont_culee": Vector3(3, 3, 1), "tas_pied": Vector3(2, 0.4, 2)}
const VUES := [Vector3(0, 0.12, 1), Vector3(0.75, 0.45, 0.75), Vector3(1, 0.12, 0), Vector3(-0.75, 0.45, -0.75), Vector3(0.01, 1, 0.01), Vector3(0.6, -0.7, 0.6)]

var _cam := Camera3D.new()
var _sol := MeshInstance3D.new()


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	RenderingServer.global_shader_parameter_set("night_glow", 0.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color(0.25, 0.42, 0.68)
	ciel.sky_horizon_color = Color(0.72, 0.8, 0.88)
	ciel.ground_bottom_color = Color(0.7, 0.74, 0.8)
	ciel.ground_horizon_color = Color(0.72, 0.8, 0.88)
	env.sky = Sky.new()
	env.sky.sky_material = ciel
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-38, 35, 0)
	soleil.light_color = Color(1.0, 0.95, 0.86)
	soleil.light_energy = 1.5
	soleil.shadow_enabled = true
	add_child(soleil)
	var plan := PlaneMesh.new()
	plan.size = Vector2(300, 300)
	_sol.mesh = plan
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.8, 0.82, 0.86)
	_sol.material_override = sm
	add_child(_sol)
	_cam.fov = 26
	add_child(_cam)
	var teintes := [Palette.RUNS.verte, Palette.RUNS.bleue, Palette.RUNS.rouge, Palette.RUNS.noire, Palette.RUNS.itineraire, Palette.VERMILION, Palette.YELLOW, Palette.RUNS.inconnue]
	var objets := Modeles.matiere([Palette.WOOD_NEW], teintes, Vector2(-1.0, 1e9), "objets")
	var poil := Modeles.matiere([Palette.WOOD_NEW], [Palette.WOOD_NEW], Vector2(-1.0, 1e9), "faune")
	var noms := Modeles.noms().filter(func(n: StringName) -> bool:
		return a.size() < 2 or Array(a[1].split(",")).any(func(p: String) -> bool: return String(n).begins_with(p)))
	var i := 0
	for nom: StringName in noms:
		if Volumes.DURS.has(String(nom)) or nom.begins_with("ani_") or String(nom) in Volumes.SOUPLES or nom in [&"porte", &"fanions", &"filet_m", &"pont_culee", &"tas_pied"] or nom.begins_with("signe_"):
			await _planche(nom, poil if nom.begins_with("ani_") else objets, a[0], i)
			i += 1
	print("planches : %d modèles" % i)
	get_tree().quit()


func _planche(nom: StringName, mat: ShaderMaterial, dossier: String, i: int) -> void:
	var t: Vector3 = TAILLES.get(String(nom).trim_suffix("_m"), Vector3.ONE)
	var n := Node3D.new()
	add_child(n)
	var lot := Modeles.Lot.new()
	lot.pose(nom, Transform3D(Basis.from_scale(t), Vector3.ZERO), Vector2.ZERO, 7.3, Modeles.teintes(0, [5, 6, 1, 2][i % 4]))
	lot.noeuds(n, mat, 60.0)
	if nom.begins_with("ani_"):
		(n.get_child(0) as GeometryInstance3D).set_instance_shader_parameter("taille", Faune.GARROT.get(String(nom).trim_prefix("ani_"), 0.0))
	var b := _boite(Modeles.mesh(nom), t)
	b = b.intersection(AABB(Vector3(-50, 0, -50), Vector3(100, 100, 100))) if b.position.y < 0.0 and b.end.y > 0.3 else b
	var image := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	for k in 6:
		_sol.visible = k != 5
		var d: float = b.size.length() * 0.5 / sin(deg_to_rad(13.0)) * 0.92
		_cam.position = b.get_center() + (VUES[k] as Vector3).normalized() * d
		_cam.look_at(b.get_center(), Vector3.UP if k != 4 else Vector3.FORWARD)
		_cam.near = d * 0.05
		for f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var v := get_viewport().get_texture().get_image()
		v.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		v.convert(Image.FORMAT_RGB8)
		image.blit_rect(v, Rect2i(160, 0, 640, 540), Vector2i((k % 3) * 640, k / 3 * 540))
	image.save_png("%s/modele_%s.png" % [dossier, nom])
	n.free()


func _boite(m: Mesh, t: Vector3) -> AABB:
	var s := m.surface_get_arrays(0)
	var v: PackedVector3Array = s[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = s[Mesh.ARRAY_TEX_UV]
	var w: PackedVector2Array = s[Mesh.ARRAY_TEX_UV2]
	var b := AABB(v[0] * t + Vector3(u[0].x, u[0].y, w[0].x), Vector3.ZERO)
	for i in v.size():
		b = b.expand(v[i] * t + Vector3(u[i].x, u[i].y, w[i].x))
	return b
