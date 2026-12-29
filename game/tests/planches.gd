extends Node3D
## Planches de contrôle : godot res://tests/planches.tscn -- <station> <dossier> <préfixe> [soir]
## Range côte à côte tous les modèles dont le nom commence par le préfixe.

const TAILLES := {"filet": Vector3(5, 1, 1), "fanions": Vector3(5, 1, 1), "pont_travee": Vector3(7, 1, 5), "pont_culee": Vector3(7, 3, 1), "toit_": Vector3(9, 2.4, 8), "corps": Vector3(8, 5.8, 7), "socle": Vector3(8, 1.2, 7), "pointe": Vector3(1, 2.4, 8), "terrasson": Vector3(9, 1, 8),
	"zer_pilotis": Vector3(4.5, 1, 3.8), "balcon": Vector3(3, 1, 1), "loggia": Vector3(3, 1, 1), "couronne": Vector3(3, 1, 1), "congere": Vector3(3, 1, 1), "glacons": Vector3(3, 1, 1),
	"jac_ferme": Vector3(1, 2.4, 7), "fut_treillis": Vector3(1, 26, 1), "fut": Vector3(1, 9, 1), "tapis_bout": Vector3.ONE, "tapis": Vector3(1, 1, 5), "voie": Vector3(1, 1, 5), "viaduc": Vector3(1, 5, 5), "pile": Vector3(1, 5, 1)}


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var soir := a.size() > 3 and a[3] == "soir"
	RenderingServer.global_shader_parameter_set("night_glow", 1.0 if soir else 0.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Palette.SNOW_HALF if not soir else Palette.INK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.SNOW_SHADE
	env.ambient_light_energy = 0.75 if not soir else 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_color = Palette.station(a[0]).sun
	sun.light_energy = 1.05 if not soir else 0.15
	sun.shadow_enabled = true
	add_child(sun)
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(900, 900)
	sol.mesh = plan
	sol.position.y = -0.01
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Palette.SNOW_HALF.darkened(0.15)
	sol.material_override = sm
	add_child(sol)
	var g := Architecture.gammes(a[0])
	var mat := Modeles.matiere(g[0], g[1])
	var noms := Modeles.noms().filter(func(n: StringName) -> bool:
		return Array(a[2].split(",")).any(func(p: String) -> bool: return String(n).begins_with(p)))
	if not a[2].contains("_m"):
		noms = noms.filter(func(n: StringName) -> bool: return not String(n).ends_with("_m"))
	noms.sort()
	var aire := 0.0
	for nom: StringName in noms:
		var b := _boite(Modeles.mesh(nom), _taille(nom))
		aire += (b.size.x + 1.2) * (b.size.z * 0.62 + b.size.y * 0.78 + 1.2)
	var rangee := sqrt(aire) * 1.45
	var haut := 0.0
	var x := 0.0
	var z := 0.0
	var large := 0.0
	var rang := 0.0
	var i := 0
	for nom: StringName in noms:
		var t := _taille(nom)
		var b := _boite(Modeles.mesh(nom), t)
		if x > 0.0 and x + b.size.x > rangee:
			x = 0.0
			z += rang + 1.8
			rang = 0.0
		var lot := Modeles.Lot.new()
		var o := Vector3(x - b.position.x, maxf(0.0, -b.position.y), z - b.position.z)
		lot.pose(nom, Transform3D(Basis.from_scale(t), o), Vector2.ZERO, float(i) * 7.3, Modeles.teintes(i % 7, (i * 3) % 8, 1 + i % 2))
		lot.noeuds(self, mat, 60.0)
		var l := Label3D.new()
		l.text = nom
		l.font_size = 40
		l.pixel_size = 0.009
		l.modulate = Palette.INK
		l.rotation_degrees.x = -40
		l.position = Vector3(x + b.size.x * 0.5, 0.35, z + b.size.z + 0.7)
		add_child(l)
		x += b.size.x + 1.2
		large = maxf(large, x)
		rang = maxf(rang, b.size.z + b.size.y * 0.55)
		haut = maxf(haut, b.size.y)
		i += 1
	z += rang
	var cam := Camera3D.new()
	cam.fov = 32
	add_child(cam)
	var d := maxf(large / 16.0 * 9.0, (z + 3.0) * 0.66 + haut * 0.5) * 0.5 / tan(deg_to_rad(16)) + z * 0.4
	cam.position = Vector3(large * 0.5, haut * 0.3, z * 0.45) + Vector3(0.22, 0.55, 0.8).normalized() * d
	cam.look_at(Vector3(large * 0.5, haut * 0.3, z * 0.45))
	cam.far = 900
	for k in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/planche_%s_%s.png" % [a[1], a[2].replace(",", "_"), a[0]])
	get_tree().quit()


func _boite(m: Mesh, t: Vector3) -> AABB:
	var s := m.surface_get_arrays(0)
	var v: PackedVector3Array = s[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = s[Mesh.ARRAY_TEX_UV]
	var u2: PackedVector2Array = s[Mesh.ARRAY_TEX_UV2]
	var b := AABB(v[0] * t + Vector3(u[0].x, u[0].y, u2[0].x), Vector3.ZERO)
	for i in v.size():
		b = b.expand(v[i] * t + Vector3(u[i].x, u[i].y, u2[i].x))
	return b


func _taille(nom: StringName) -> Vector3:
	for k: String in TAILLES:
		if String(nom).contains(k):
			return TAILLES[k]
	return Vector3.ONE
