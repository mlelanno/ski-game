class_name SkierGear
extends RefCounted
## Vestiaire du skieur : lit game/data/materiel.json et règle maillages, teintes, dessus de skis et marques.
## Modèles : outils/blender/skieur.py. Dessus et noms : outils/decors_materiel.py.

const CATALOGUE := "res://data/materiel.json"
const DECORS := "res://assets/models/skieur/decors/"
const SLOTS := ["veste", "empiecement", "pantalon", "genou", "casque", "monture", "ecran", "peau", "chaussure", "gant", "ski", "decor",
	"metal", "sac", "foulard", "encre", "levres", "cheveux", "mousse", "boucle", "semelle", "fixation", "collier"]
## Teintes sans marque : tissu sombre, acier, peau.
const COMMUN := {"empiecement": "26282c", "monture": "17181a", "peau": "d9a283", "gant": "1d1e21", "metal": "a9adb2", "foulard": "2c3036", "encre": "16171a",
	"levres": "b06a5e", "cheveux": "3b2a20", "mousse": "3a3d41", "boucle": "75797e", "semelle": "191a1c", "decor": "33363b"}
## Lignes de decors/marques.png, dans l'ordre de NOMS (outils/decors_materiel.py).
const MARQUES := ["Rossignol", "Norrøna", "Arc'teryx", "Picture", "Dynafit", "Smith", "Atomic", "Oakley", "Salomon", "Tecnica", "Deuter", "Leki", "Look", "Black Diamond", "Burton", "Jones",
	"Head", "Nordica", "K2", "Marker", "Scott", "Lib Tech", "Capita", "Nitro", "POC", "Giro", "Anon", "Julbo", "Lange", "Dalbello", "Hestra", "Reusch", "Ortovox", "Evoc", "Mammut"]
## Où chaque pièce porte son nom, au repos : centre, hauteur de ligne, sens de lecture, haut des lettres.
const PLACES := {
	"Veste": [[Vector3(-0.066, 1.296, -0.13), 0.014, Vector3.LEFT, Vector3.UP], [Vector3(0, 1.262, 0.14), 0.024, Vector3.RIGHT, Vector3.UP]],
	"Pantalon": [[Vector3(-0.105, 0.745, -0.11), 0.015, Vector3.LEFT, Vector3.UP]],
	"Casque": [[Vector3(0.120, 1.700, -0.005), 0.022, Vector3.FORWARD, Vector3.UP], [Vector3(-0.120, 1.700, -0.005), 0.022, Vector3.BACK, Vector3.UP]],
	"Masque": [[Vector3(0.130, 1.647, 0.045), 0.029, Vector3.FORWARD, Vector3.UP], [Vector3(-0.130, 1.647, 0.045), 0.029, Vector3.BACK, Vector3.UP]],
	"Chaussures": [[Vector3(0.170, 0.078, -0.045), 0.030, Vector3.FORWARD, Vector3.UP], [Vector3(-0.170, 0.078, -0.045), 0.030, Vector3.BACK, Vector3.UP]],
	"Sac": [[Vector3(0, 1.225, 0.27), 0.030, Vector3.RIGHT, Vector3.UP]],
	"SacCourt": [[Vector3(0, 1.262, 0.26), 0.026, Vector3.RIGHT, Vector3.UP]],
	"SacEtroit": [[Vector3(0, 1.293, 0.26), 0.024, Vector3.RIGHT, Vector3.UP]],
	"SacGonflable": [[Vector3(0, 1.250, 0.29), 0.028, Vector3.RIGHT, Vector3.UP]],
	"Baton": [[Vector3(0, -0.36, 0.009), 0.017, Vector3.UP, Vector3.LEFT], [Vector3(0, -0.36, -0.009), 0.017, Vector3.UP, Vector3.RIGHT]],
}

static var _donnees := {}
static var _articles := {}      ## « famille/article/coloris » -> article aux couleurs du coloris


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE))
	return _donnees


static func articles(famille: String) -> Array:
	for f: Dictionary in donnees().familles:
		if f.id == famille:
			return f.articles
	return []


## `choix` : « article » ou « article/coloris ». Rend une fiche vide si l'article n'existe pas.
static func article(famille: String, choix: String) -> Dictionary:
	var cle := famille + "/" + choix
	if not _articles.has(cle):
		var id := choix.get_slice("/", 0)
		var voulu := choix.get_slice("/", 1) if "/" in choix else ""
		_articles[cle] = {}
		for f: Dictionary in donnees().familles:
			if f.id == famille:
				for a: Dictionary in f.articles:
					if a.id == id:
						_articles[cle] = a.duplicate()
						for c: Dictionary in a.get("coloris", []):
							if c.id == voulu:
								_articles[cle].couleurs = c.couleurs
								_articles[cle].decor = c.get("decor", a.id)
	return _articles[cle]


## Ensembles tout faits : nom et trois couleurs pour le menu, choix complet pour le modèle.
static func tenues() -> Array:
	var out := []
	for t: Dictionary in donnees().tenues:
		var c: Dictionary = t.choix
		out.append({"name": t.nom, "choix": c, "hat": teinte("casque", c.casque), "coat": teinte("veste", c.veste), "pants": teinte("pantalon", c.pantalon)})
	return out


static func teinte(famille: String, id: String) -> Color:
	return Color(str(article(famille, id).couleurs[0]))


## Colorie une pièce : `zones` donne les teintes propres à la pièce, le reste vient de COMMUN.
static func colorie(m: ShaderMaterial, zones: Dictionary, a := {}, place := "") -> void:
	var table := PackedColorArray()
	for s: String in SLOTS:
		table.append(Color(str(zones.get(s, COMMUN.get(s, "808080")))))
	m.set_shader_parameter("slots", table)
	var lignes := PackedFloat32Array([-1.0, -1.0, -1.0])
	var ou := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	var sens := PackedVector3Array([Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT])
	var haut := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var encre := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	var ligne := MARQUES.find(a.get("marque", ""))
	if ligne >= 0 and PLACES.has(place):
		var fond := Color(str(zones.get("fond", a.couleurs[0])))
		for i: int in (PLACES[place] as Array).size():
			var p: Array = PLACES[place][i]
			lignes[i] = ligne
			ou[i] = Vector4(p[0].x, p[0].y, p[0].z, p[1])
			sens[i] = p[2]
			haut[i] = p[3]
			encre[i] = Color(str(zones.lettres)) if zones.has("lettres") else (Color("17181b") if fond.get_luminance() > 0.25 else Color("e8e8e4"))
	m.set_shader_parameter("marque_ligne", lignes)
	m.set_shader_parameter("marque_ou", ou)
	m.set_shader_parameter("marque_sens", sens)
	m.set_shader_parameter("marque_haut", haut)
	m.set_shader_parameter("marque_teinte", encre)
	m.set_shader_parameter("marques", load(DECORS + "marques.png"))


static func veste(m: ShaderMaterial, a: Dictionary) -> void:
	var c: Array = a.couleurs
	colorie(m, {"veste": c[0], "encre": c[2] if int(a.coupe) == 0 else "16171a", "decor": c[2], "fond": c[1] if int(a.coupe) == 2 else c[0]}, a, "Veste")
	m.set_shader_parameter("coupe", int(a.coupe))
	m.set_shader_parameter("teinte2", Color(str(c[1])))
	m.set_shader_parameter("teinte3", Color(str(c[2])))


const PEAUX := ["f0c8a8", "d9a283", "c08259", "99623f", "6e432b", "472a1d"]
const CHEVEUX := ["17130f", "3b2a20", "6b4528", "a8743c", "d9b56a", "a4472a", "a9a9a6"]
const SILHOUETTES := ["Fine", "Moyenne", "Large", "Cintrée"]
## Largeur du corps par hauteur au repos : jambes, hanches, taille, épaules.
const CARRURES := [[0.90, 0.90, 0.90, 0.93], [], [1.07, 1.05, 1.07, 1.12], [0.97, 1.04, 0.88, 0.95]]

static var _tailles := {}       ## « pièce/silhouette » -> maillage ; silhouette 1 : celui d'origine


## Peau, cheveux et silhouette du joueur, une fois le skieur habillé.
static func corps(model: SkierModel, joueur: Dictionary) -> void:
	colorie(model._mat("Tete"), {"peau": PEAUX[clampi(int(joueur.peau), 0, PEAUX.size() - 1)],
		"cheveux": CHEVEUX[clampi(int(joueur.cheveux), 0, CHEVEUX.size() - 1)]})
	var s := clampi(int(joueur.silhouette), 0, SILHOUETTES.size() - 1)
	for n: String in model._parts:
		if ["Veste", "Pantalon", "Sac", "TourDeCou"].any(func(d: String) -> bool: return n.begins_with(d)):
			var piece: MeshInstance3D = model._parts[n]
			if not _tailles.has(n + "/1"):
				_tailles[n + "/1"] = piece.mesh
			piece.mesh = _tailler(n, s)


static func _tailler(n: String, s: int) -> Mesh:
	var cle := "%s/%d" % [n, s]
	if not _tailles.has(cle):
		var source: Mesh = _tailles[n + "/1"]
		var m := ArrayMesh.new()
		for i in source.get_surface_count():
			var a := source.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			for k in v.size():
				v[k] = _large(v[k], CARRURES[s])
			a[Mesh.ARRAY_VERTEX] = v
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, source.surface_get_format(i) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		_tailles[cle] = m
	return _tailles[cle]


## Élargit ou resserre un point du corps au repos. Les bras suivent les flancs, le sac suit le dos.
static func _large(p: Vector3, k: Array) -> Vector3:
	var haut := lerpf(k[1], k[2], smoothstep(0.92, 1.06, p.y))
	haut = lerpf(haut, k[3], smoothstep(1.10, 1.34, p.y))
	haut = lerpf(haut, 1.0, smoothstep(1.40, 1.50, p.y))
	var tronc := clampf(p.x, -0.21, 0.21) * (haut - 1.0)
	var axe := 0.1 * signf(p.x) * smoothstep(0.0, 0.05, absf(p.x))
	var jambe := (p.x - axe) * (float(k[0]) - 1.0)
	var t := smoothstep(0.78, 0.94, p.y)
	return p + Vector3(lerpf(jambe, tronc, t), 0.0, clampf(p.z, -0.16, 0.16) * (lerpf(k[0], haut, t) - 1.0))


## Peint une pièce d'après sa fiche. `peau` : ski équipé pour la montée.
static func peindre(m: ShaderMaterial, famille: String, a: Dictionary, peau := false) -> void:
	var c: Array = a.couleurs
	match famille:
		"veste": veste(m, a)
		"pantalon": colorie(m, {"pantalon": c[0], "genou": c[1]}, a, "Pantalon")
		"casque": colorie(m, {"casque": c[0], "decor": c[1]}, a, "Casque")
		"masque": colorie(m, {"decor": c[0], "ecran": c[1], "lettres": c[2]}, a, "Masque")
		"chaussure": colorie(m, {"chaussure": c[0], "collier": c[1], "decor": c[2], "semelle": c[0] if a.usage == "randonnee" else "#1a1b1d"}, a, "Chaussures")
		"gant": colorie(m, {"gant": c[0], "decor": c[1], "encre": c[2]})
		"sac": colorie(m, {"sac": c[0], "decor": c[1]}, a, str(a.forme) if PLACES.has(a.get("forme", "")) else "Sac")
		"baton": colorie(m, {"ski": c[0], "decor": c[1]}, a, "Baton")
		"fixation": colorie(m, {"fixation": c[0], "decor": c[1]})
		"ski", "snowboard": dessus(m, a, peau)


## Dessus d'un ski ou d'une planche ; la semelle prend la couleur de la peau en montée.
static func dessus(m: ShaderMaterial, a: Dictionary, peau := false) -> void:
	colorie(m, {"semelle": a.get("peau", "#c97a3c") if peau else "#17181b"})
	m.set_shader_parameter("dessus", load(DECORS + str(a.get("decor", a.id)) + ".png"))
	var planche: bool = a.dimensions.has("entraxe")
	m.set_shader_parameter("dessus_cadre", Vector3(float(a.dimensions.longueur) / 100.0, 0.32 if planche else 0.15,
		{"piste": -0.045, "freeride": -0.05, "randonnee": -0.05}.get(a.usage, 0.0) if not planche else 0.0))
