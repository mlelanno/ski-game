extends Node3D
## Chaque modèle des remontées, seul, sous quatre angles : deux modèles par planche.
## godot --path game res://tests/v3_remontees_planches.tscn -- <dossier> [préfixes séparés par des virgules]

const TAILLES := {"fut": Vector3(1, 11, 1), "fut_treillis": Vector3(1, 28, 1), "socle": Vector3(2, 1.6, 2), "soubassement": Vector3(14, 3, 18),
	"tapis": Vector3(1, 1, 5), "voie": Vector3(1, 1, 5), "viaduc": Vector3(1, 1, 5), "pile": Vector3(1, 6, 1)}
const VUES := [Vector3(0.75, 0.35, -0.75), Vector3(1, 0.05, 0.02), Vector3(-0.6, 0.5, 0.8), Vector3(0.5, -0.55, -0.7)]

var _cam := Camera3D.new()


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	RenderingServer.global_shader_parameter_set("night_glow", 0.0)
	RenderingServer.global_shader_parameter_set("snow_cover", 0.35)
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
	soleil.rotation_degrees = Vector3(-38, 145, 0)
	soleil.light_color = Color(1.0, 0.95, 0.86)
	soleil.light_energy = 1.5
	soleil.shadow_enabled = true
	add_child(soleil)
	_cam.fov = 26
	add_child(_cam)
	var noms: Array = []
	var racine: Node = (load("res://assets/models/remontees/modules.glb") as PackedScene).instantiate()
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		if a.size() < 2 or Array(a[1].split(",")).any(func(p: String) -> bool: return String(n.name).begins_with(p)):
			noms.append(StringName(n.name))
	racine.free()
	var mat := Modeles.matiere([Palette.PAPER, Palette.WOOD_NEW.lerp(Palette.WOOD_OLD, 0.45), Color(0.72, 0.74, 0.76), Palette.WOOD_OLD, Palette.STONE],
		[Palette.VERMILION, Palette.SNOW_DEEP, Palette.SPRUCE_LIT, Palette.YELLOW], Vector2(-1.0, 1e9), "remontees")
	var image := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	for i in noms.size():
		await _rang(noms[i], mat, image, i)
		if i % 2 == 1 or i == noms.size() - 1:
			image.save_png("%s/planche_%02d.png" % [a[0], i / 2])
			image.fill(Color.BLACK)
	print("planches : ", noms)
	get_tree().quit()


func _rang(nom: StringName, mat: ShaderMaterial, image: Image, i: int) -> void:
	var court := String(nom).trim_suffix("_m")
	var t: Vector3 = TAILLES.get(court, TAILLES.fut if court.begins_with("fut_") else Vector3.ONE)
	var n := Node3D.new()
	add_child(n)
	var lot := Modeles.Lot.new()
	var bois := court.begins_with("gare_") and court not in ["gare_siege", "gare_ouverte"] or court == "cabane"
	lot.pose(nom, Transform3D(Basis.from_scale(t), Vector3.ZERO), Vector2.ZERO, 7.3, Modeles.teintes(1 if bois else 0, (i / 2) % 4, 2 if bois else 0))
	lot.noeuds(n, mat, 60.0)
	var b := _boite(Modeles.mesh(nom), t)
	for k in 4:
		var d := b.size.length() * 0.5 / sin(atan(tan(deg_to_rad(13.0)) * 0.889)) * 0.9
		_cam.position = b.get_center() + (VUES[k] as Vector3).normalized() * d
		_cam.look_at(b.get_center())
		_cam.near = d * 0.05
		for f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var v := get_viewport().get_texture().get_image()
		v.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		v.convert(Image.FORMAT_RGB8)
		image.blit_rect(v, Rect2i(240, 0, 480, 540), Vector2i(k * 480, (i % 2) * 540))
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
