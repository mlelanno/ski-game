class_name Dossard
extends RefCounted
## Dossards de l'épreuve : couleurs du pays, drapeau et grand numéro, devant et derrière. Tous sont dessinés sur
## une seule planche ; la toile épouse la veste portée et suit le buste.

const CASE := Vector2i(192, 256)
const LARGE := 0.29
const HAUT := 0.31
const BAS := 1.075
const GRILLE := Vector2i(5, 7)

static var _formes := {}

var _vue := SubViewport.new()
var _planche := Planche.new()
var _poses: Array[Node] = []
var _matiere := StandardMaterial3D.new()


func _init(parent: Node) -> void:
	_vue.size = CASE * Vector2i(4, 3)
	_vue.disable_3d = true
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	_planche.size = _vue.size
	_vue.add_child(_planche)
	parent.add_child(_vue)
	_matiere.albedo_texture = _vue.get_texture()
	_matiere.roughness = 0.85
	_matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_matiere.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func mettre(m: SkierModel, numero: int, pays: String, couleur := "") -> void:
	var i := _planche.gens.size()
	if i >= 12:
		return
	_planche.gens.append([numero, pays, couleur])
	_planche.queue_redraw()
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	var os := BoneAttachment3D.new()
	os.bone_name = "buste"
	m._skeleton.add_child(os)
	var n := MeshInstance3D.new()
	n.mesh = _forme(m, i)
	n.material_override = _matiere
	n.transform = (m._bone["buste"][1] as Transform3D).affine_inverse()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_end = 160.0
	os.add_child(n)
	_poses.append(os)


func retirer() -> void:
	for n in _poses:
		if is_instance_valid(n):
			n.queue_free()
	_poses.clear()
	if is_instance_valid(_vue):
		_vue.queue_free()


## Profondeur de ce que porte le buste, à la verticale de chaque point de la toile.
static func _releve(m: SkierModel) -> Array:
	var portes: Array[Mesh] = []
	var cle := ""
	for famille: String in ["veste", "sac"]:
		var x: Variant = m._worn.get(famille)
		if x is Dictionary and m._parts.has(x.get("forme", "")):
			portes.append((m._parts[x.forme] as MeshInstance3D).mesh)
			cle += str(x.forme)
	if _formes.has(cle):
		return _formes[cle]
	var points := PackedVector3Array()
	for g in portes:
		for s in g.get_surface_count():
			points.append_array(g.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	var out := []
	for sens: float in [-1.0, 1.0]:
		var c := PackedFloat32Array()
		for j in GRILLE.y:
			for i in GRILLE.x:
				var x := (float(i) / (GRILLE.x - 1) - 0.5) * LARGE
				var y := BAS + HAUT * j / (GRILLE.y - 1)
				var z := 0.10
				for p in points:
					if absf(p.x - x) < 0.045 and absf(p.y - y) < 0.045:
						z = maxf(z, p.z * sens)
				c.append(z + 0.010)
		out.append(c)
	_formes[cle] = out
	return out


static func _forme(m: SkierModel, i: int) -> ArrayMesh:
	var profil := _releve(m)
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coin := Vector2(i % 4, i / 4)
	for f in 2:
		var sens := -1.0 if f == 0 else 1.0
		for j in GRILLE.y - 1:
			for k in GRILLE.x - 1:
				for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var a := k + q.x
					var b := j + q.y
					var u := float(a) / (GRILLE.x - 1)
					var v := float(b) / (GRILLE.y - 1)
					var x := (u - 0.5) * LARGE
					s.set_normal(Vector3(x * 2.0, 0, sens).normalized())
					s.set_uv((coin + Vector2(u if sens > 0.0 else 1.0 - u, 1.0 - v)) / Vector2(4, 3))
					s.add_vertex(Vector3(x, BAS + HAUT * v, profil[f][b * GRILLE.x + a] * sens))
	return s.commit()


class Planche extends Control:
	var gens: Array = []

	func _draw() -> void:
		for i in gens.size():
			var o := Vector2(i % 4 * CASE.x, i / 4 * CASE.y)
			var t: PackedStringArray = str(Identites.TEINTES.get(gens[i][1], "2347a0 d23a3a")).split(" ")
			var fort := Color(t[0]) if Color(t[0]).get_luminance() < 0.75 else Color(t[1])
			if gens[i][2]:                    # leader ou couloir du skicross
				fort = Color(gens[i][2])
			draw_rect(Rect2(o, CASE), Color("f6f7fa"))
			draw_rect(Rect2(o, Vector2(CASE.x, 74)), fort)
			draw_rect(Rect2(o + Vector2(0, 74), Vector2(CASE.x, 7)), Color(t[1]) if fort == Color(t[0]) else Color(t[0]))
			draw_rect(Rect2(o + Vector2(0, CASE.y - 16), Vector2(CASE.x, 16)), fort)
			var im := Drapeaux.texture(gens[i][1])
			if im:
				draw_rect(Rect2(o + Vector2(56, 9), Vector2(80, 58)), Color.WHITE)
				draw_texture_rect(im, Rect2(o + Vector2(59, 12), Vector2(74, 52)), false)
			var t2 := 156
			while UiKit.font(700).get_string_size(str(gens[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, t2).x > CASE.x - 14:
				t2 -= 4
			draw_string(UiKit.font(700), o + Vector2(0, 162 + t2 * 0.36), str(gens[i][0]), HORIZONTAL_ALIGNMENT_CENTER, CASE.x, t2, Color("101a30"))
