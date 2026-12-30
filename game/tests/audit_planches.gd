extends Node3D
## Planches de tous les modèles, chacun sous quatre angles, à sa taille usuelle.
## godot res://tests/audit_planches.tscn -- <dossier> [famille] [motif]
## Familles : bati, remontees, objets, faune, nature, eau, skieur. Le plan gris est le sol (y = 0) ;
## la vue 4 est prise d'en dessous, sol masqué.

const VUES := [Vector3(0.6, 0.45, 0.9), Vector3(-0.8, 0.3, -0.8), Vector3(1.0, 0.05, 0.02), Vector3(0.5, -0.7, 0.7)]
const CASE := Vector2i(330, 300)

var grille := Vector2i(1, 4)
var tailles: Dictionary = load("res://tests/planches.gd").TAILLES
var cam := Camera3D.new()
var sol := MeshInstance3D.new()
var feuille: Image
var ecriteau := Label.new()


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(a[0])
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = CASE
	_decor()
	for famille: String in (a[1].split(",") if a.size() > 1 else ["bati", "remontees", "objets", "faune", "nature", "eau", "skieur"]):
		grille = Vector2i(2 if famille in ["nature", "eau"] else 1, 4)
		var i := 0
		for paire: Array in _modeles(famille, a[2] if a.size() > 2 else ""):
			var k := i % (grille.x * grille.y)
			if k == 0:
				feuille = Image.create(CASE.x * VUES.size() * grille.x, CASE.y * grille.y, false, Image.FORMAT_RGB8)
			await _tirer(paire[0], paire[1], paire[2], Vector2i(k % grille.x, k / grille.x))
			i += 1
			if k == grille.x * grille.y - 1:
				_ecrire(a[0], famille, i)
		if i % (grille.x * grille.y) != 0:
			_ecrire(a[0], famille, i)
		print("AUDIT planches %s : %d modèles" % [famille, i])
	get_tree().quit()


func _ecrire(dossier: String, famille: String, i: int) -> void:
	feuille.save_jpg("%s/%s_%02d.jpg" % [dossier, famille, ceili(float(i) / (grille.x * grille.y))], 0.88)


## [nom, nœud, boîte] ; chaque nœud est créé au moment de la photo.
func _modeles(famille: String, motif: String) -> Array:
	var r := []
	if famille in ["bati", "remontees", "objets", "faune"]:
		var racine: Node = (load("res://assets/models/%s/modules.glb" % famille) as PackedScene).instantiate()
		var station := "zermatt"
		for n: Node in racine.find_children("*", "MeshInstance3D", true, false):
			if (motif.is_empty() or motif in String(n.name)) and not String(n.name).ends_with("_m"):
				for s: String in ["zermatt", "niseko", "jackson_hole", "poiana_brasov", "markstein", "tignes_val_disere"]:
					if String(n.name).begins_with(s.left(3) + "_"):
						station = s
				r.append([String(n.name), _module.bind((n as MeshInstance3D).mesh, String(n.name), station), _boite((n as MeshInstance3D).mesh, _taille(n.name))])
		racine.free()
	else:
		for f in DirAccess.get_files_at("res://assets/models/" + famille):
			f = f.trim_suffix(".import")
			if f.ends_with(".glb") and (motif.is_empty() or motif in f) and not r.any(func(q: Array) -> bool: return q[0] == f.get_basename()):
				var n: Node3D = (load("res://assets/models/%s/%s" % [famille, f]) as PackedScene).instantiate()
				var m: Mesh = Models.mesh(f.get_basename(), 0) if famille == "nature" else (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
				r.append([f.get_basename(), _simple.bind(m, famille, f), _tout(n) if famille == "skieur" else m.get_aabb()])
				n.free()
	r.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	return r


func _module(m: Mesh, nom: String, station: String) -> Node3D:
	var g := Architecture.gammes(station)
	var racine := Node3D.new()
	var lot := Modeles.Lot.new()
	lot.pose(StringName(nom), Transform3D(Basis.from_scale(_taille(nom))), Vector2.ZERO, 11.0, Modeles.teintes(2, 3, 1))
	lot.noeuds(racine, Modeles.matiere(g[0], g[1]), 60.0)
	assert(m != null)
	return racine


func _simple(m: Mesh, famille: String, fichier: String) -> Node3D:
	if famille == "skieur":
		return (load("res://assets/models/skieur/" + fichier) as PackedScene).instantiate()
	var n := MeshInstance3D.new()
	n.mesh = m
	if famille == "nature":
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/tree.gdshader")
		mat.set_shader_parameter("hug", 0.0)
		mat.set_shader_parameter("snow_col", Palette.SNOW_LIT)
		mat.set_shader_parameter("rock_a", Palette.station("zermatt").rock_a)
		mat.set_shader_parameter("rock_b", Palette.station("zermatt").rock_b)
		mat.set_shader_parameter("band", Vector4(-2, -1, 5000, 6000))
		n.material_override = mat
	else:
		var gris := StandardMaterial3D.new()
		gris.albedo_color = Color(0.55, 0.62, 0.7)
		n.material_override = gris
	return n


func _tirer(nom: String, fabrique: Callable, b: AABB, ou: Vector2i) -> void:
	var n: Node3D = fabrique.call()
	add_child(n)
	var c := b.get_center()
	var r := maxf(b.size.length() * 0.5, 0.05)
	cam.size = r * 1.9
	cam.near = 0.01
	cam.far = r * 12.0
	ecriteau.text = "%s\n%.2f x %.2f x %.2f m, bas %.2f" % [nom, b.size.x, b.size.y, b.size.z, b.position.y]
	for i in VUES.size():
		var d: Vector3 = VUES[i].normalized()
		cam.position = c + d * r * 5.0
		cam.look_at(c)
		sol.visible = d.y > 0.0 and b.position.y > -1.0   # rien à cacher sous un véhicule suspendu
		ecriteau.visible = i == 0
		for k in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(CASE.x, CASE.y)
		feuille.blit_rect(im, Rect2i(Vector2i.ZERO, CASE - Vector2i(2, 2)), Vector2i((ou.x * VUES.size() + i) * CASE.x, ou.y * CASE.y))
	n.queue_free()


func _decor() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.72, 0.84)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-42, 30, 0)
	soleil.shadow_enabled = true
	add_child(soleil)
	var plan := PlaneMesh.new()
	plan.size = Vector2(400, 400)
	sol.mesh = plan
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.6, 0.62, 0.66)
	sol.material_override = gris
	add_child(sol)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	add_child(cam)
	cam.make_current()
	ecriteau.add_theme_font_size_override("font_size", 17)
	ecriteau.add_theme_color_override("font_color", Color.BLACK)
	ecriteau.position = Vector2(4, 2)
	var couche := CanvasLayer.new()
	couche.add_child(ecriteau)
	add_child(couche)


func _taille(nom: String) -> Vector3:
	for k: String in tailles:
		if nom.contains(k):
			return tailles[k]
	return Vector3.ONE


## Boîte réelle : l'écart rangé dans les UV ne suit pas l'étirement.
func _boite(m: Mesh, t: Vector3) -> AABB:
	var s := m.surface_get_arrays(0)
	var v: PackedVector3Array = s[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = s[Mesh.ARRAY_TEX_UV]
	var u2: PackedVector2Array = s[Mesh.ARRAY_TEX_UV2]
	var b := AABB(v[0] * t + Vector3(u[0].x, u[0].y, u2[0].x), Vector3.ZERO)
	for i in v.size():
		b = b.expand(v[i] * t + Vector3(u[i].x, u[i].y, u2[i].x))
	return b


## Boîte de toutes les pièces d'une scène.
func _tout(n: Node3D) -> AABB:
	var b := AABB()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var pose := Transform3D.IDENTITY
		var p: Node3D = m
		while p != null and p != n:
			pose = p.transform * pose
			p = p.get_parent() as Node3D
		var q := pose * m.mesh.get_aabb()
		b = q if b.size == Vector3.ZERO else b.merge(q)
	return b
