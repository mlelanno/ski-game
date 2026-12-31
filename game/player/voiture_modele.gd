class_name VoitureModele
extends Node3D
## Corps, roues, feux et voix de la Logan. Maillage : outils/voiture/modele.py ; sons : outils/voiture/sons.py.

const MODELE := "res://assets/models/voiture/logan.glb"
const VOLANT := Vector3(-0.37, 0.955, -0.335)
const PENCHE := -0.44
const PLAQUE := Color("1b1d22")

var corps := Node3D.new()                    ## la caisse, sur ses ressorts
var _pivots: Array[Node3D] = []              ## avant gauche, avant droit, arrière gauche, arrière droit
var _volant := Node3D.new()
var _feux := {}                              ## nom de la pièce -> sa matière
var _phare := SpotLight3D.new()
var _rouge := OmniLight3D.new()
var _fumee := CPUParticles3D.new()
var _gerbes: Array[CPUParticles3D] = []
var _voix := {}
var _marche := false
var _braque := 0.0
var _stop := 0.0


func _init() -> void:
	add_child(corps)
	var laque := _matiere("res://shaders/voiture.gdshader")
	var racine: Node = (load(MODELE) as PackedScene).instantiate()
	var pieces := {}
	for n: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		pieces[String(n.name)] = n.mesh
	racine.free()
	for nom: String in ["caisse", "vitres", "phares", "feux", "stop", "recul", "compteurs"]:
		var m := _piece(pieces[nom], corps, laque)
		if nom == "vitres":
			m.material_override = _matiere("res://shaders/voiture_vitre.gdshader")
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nom != "caisse":
			m.material_override = laque.duplicate()
			_feux[nom] = m.material_override
	_volant.position = VOLANT
	_volant.rotation.x = PENCHE
	corps.add_child(_volant)
	_piece(pieces.volant, _volant, laque)
	for i in 4:
		var droite := i % 2 == 1
		var p := Node3D.new()
		p.position = Vector3(0.735 if droite else -0.735, 0.302, -1.4525 if i < 2 else 1.4525)
		add_child(p)
		var axe := Node3D.new()
		p.add_child(axe)
		_piece(pieces.roue, axe, laque).rotation.y = 0.0 if droite else PI
		_pivots.append(p)
	_lettres()
	_lumieres()
	_particules()
	for nom: String in ["ralenti", "charge", "demarreur", "portiere"]:
		var v := AudioStreamPlayer.new()
		var son: AudioStreamWAV = load("res://audio/logan_%s.wav" % nom)
		if nom in ["ralenti", "charge"]:
			son.loop_mode = AudioStreamWAV.LOOP_FORWARD
			son.loop_end = int(son.get_length() * son.mix_rate)
		v.stream = son
		v.bus = "Effets"
		add_child(v)
		_voix[nom] = v


static func _matiere(chemin: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(chemin)
	return m


static func _piece(m: Mesh, parent: Node3D, matiere: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = matiere
	parent.add_child(n)
	return n


## Plaques inventées et badges, en simples lettres.
func _lettres() -> void:
	var devant := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.520, -2.278))
	var derriere := Transform3D(Basis(Vector3.RIGHT, -0.05), Vector3(-0.275, 0.735, 2.172))
	for t: Transform3D in [devant, derriere]:
		var fond := MeshKit.new()
		fond.box(t, Vector3(0.52, 0.112, 0.012), Color(0.86, 0.87, 0.85))
		for k: float in [-0.241, 0.241]:
			fond.box(t * Transform3D(Basis(), Vector3(k, 0, 0.001)), Vector3(0.038, 0.112, 0.012), Color(0.05, 0.14, 0.42))
		corps.add_child(MeshKit.instance(fond.mesh()))
		Engin.marque("GD-2009-KB", corps, t * Transform3D(Basis(), Vector3(0, 0, 0.0085)), 0.072, PLAQUE)
	Engin.marque("LOGAN", corps, Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0.375, 0.985, 2.137)), 0.034, Color("c9ced6"))
	Engin.marque("1.5 dCi", corps, Transform3D(Basis(), Vector3(0.455, 0.690, 2.152)), 0.030, Color("c9ced6"))


func _lumieres() -> void:
	_phare.position = Vector3(0, 0.72, -2.2)
	_phare.rotation.x = -0.05
	_phare.spot_range = 48.0
	_phare.spot_angle = 34.0
	_phare.spot_angle_attenuation = 0.7
	_phare.light_energy = 13.0
	_phare.light_color = Color("ffe9c4")
	_phare.visible = false
	corps.add_child(_phare)
	_rouge.position = Vector3(0, 0.75, 2.55)
	_rouge.omni_range = 3.6
	_rouge.light_color = Color("ff3020")
	_rouge.visible = false
	corps.add_child(_rouge)


func _particules() -> void:
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.02)
	rond.width = 48
	rond.height = 48
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	rond.gradient = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = rond
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.2
	var carre := QuadMesh.new()
	carre.material = m
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0, 0.25))
	gonfle.add_point(Vector2(1, 1))
	var palit := Gradient.new()
	palit.set_color(0, Color(1, 1, 1, 1))
	palit.set_color(1, Color(1, 1, 1, 0))
	for p: CPUParticles3D in [_fumee, CPUParticles3D.new(), CPUParticles3D.new()]:
		p.mesh = carre
		p.emitting = false
		p.scale_amount_curve = gonfle
		p.color_ramp = palit
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		if p != _fumee:
			_gerbes.append(p)
	_fumee.position = Vector3(0.42, 0.24, 2.24)
	_fumee.amount = 22
	_fumee.lifetime = 1.5
	_fumee.direction = Vector3(0, 0.25, 1)
	_fumee.spread = 12.0
	_fumee.initial_velocity_min = 0.6
	_fumee.initial_velocity_max = 1.2
	_fumee.gravity = Vector3(0, 0.55, 0)
	_fumee.scale_amount_min = 0.16
	_fumee.scale_amount_max = 0.34
	for i in 2:
		var p := _gerbes[i]
		p.position = Vector3(-0.78 + 1.56 * i, 0.08, -1.2)
		p.amount = 70
		p.lifetime = 0.55
		p.direction = Vector3(0.55 * (i * 2 - 1), 0.75, 1)
		p.spread = 22.0
		p.gravity = Vector3(0, -7.0, 0)
		p.scale_amount_min = 0.05
		p.scale_amount_max = 0.20


# ---------------------------------------------------------------- vie

## Clé tournée : portière, démarreur, puis le moteur ; coupé, tout s'éteint.
func contact(marche: bool) -> void:
	_marche = marche
	_voix.portiere.play()
	if marche:
		_voix.demarreur.play(0.15)
	for nom: String in ["ralenti", "charge"]:
		_voix[nom].volume_linear = 0.0
		_voix[nom].playing = marche
	if marche:
		return
	_phare.visible = false
	_rouge.visible = false
	_fumee.emitting = false
	for p in _gerbes:
		p.emitting = false
	for nom: String in _feux:
		(_feux[nom] as ShaderMaterial).set_shader_parameter("lueur", Vector3.ZERO)


func claque() -> void:
	Sfx.play("click", 0.30, 0.55)


## Deux boucles fondues : ralenti qui claque, charge qui gronde. Le creux du passage de rapport s'entend.
func ronfler(regime: float, gaz: float, passage: bool) -> void:
	var haut := smoothstep(1200.0, 2300.0, regime)
	var fort := (0.55 + 0.45 * gaz) * (0.55 if passage else 1.0) * smoothstep(150.0, 700.0, regime)
	var pris: bool = _marche and _voix.demarreur.get_playback_position() > 0.55 or not _voix.demarreur.playing
	var but := {"ralenti": (1.0 - haut) * 0.42 * fort, "charge": haut * 0.40 * fort}
	for nom: String in but:
		var v: AudioStreamPlayer = _voix[nom]
		v.volume_linear = lerpf(v.volume_linear, but[nom] if pris else 0.0, 0.18)
		v.pitch_scale = clampf(regime / (1000.0 if nom == "ralenti" else 2400.0), 0.4, 2.2)


func animer(e: Dictionary, delta: float) -> void:
	_braque = lerpf(_braque, e.braque, minf(delta * 14.0, 1.0))
	for i in 4:
		_pivots[i].rotation.y = -_braque if i < 2 else 0.0
		(_pivots[i].get_child(0) as Node3D).rotation.x = -fposmod(e.tour_av if i < 2 else e.tour, TAU)
	_volant.basis = Basis(Vector3.RIGHT, PENCHE) * Basis(Vector3.BACK, -_braque * 3.2)
	_stop = move_toward(_stop, 1.0 if e.frein else 0.0, delta * 12.0)
	var nuit: bool = e.nuit
	_eclaire("phares", Vector3(3.4, 3.1, 2.5) if nuit else Vector3.ZERO)
	_eclaire("feux", Vector3.ONE * (1.6 if nuit else 0.0))
	_eclaire("stop", Vector3.ONE * (_stop * 5.0 + (1.6 if nuit else 0.0)))
	_eclaire("recul", Vector3.ONE * (2.6 if e.recul else 0.0))
	_eclaire("compteurs", Vector3(0.9, 0.6, 0.3) if nuit else Vector3.ZERO)
	_phare.visible = nuit
	_rouge.visible = nuit
	_rouge.light_energy = 0.10 + 0.35 * _stop
	_rouge.light_color = Color("ff3020") if not e.recul else Color("fff2dc")
	var souffle := clampf(1.0 - e.vite / 14.0, 0.0, 1.0)
	_fumee.emitting = _marche and souffle > 0.05
	var jour := 0.30 if nuit else 1.0
	_fumee.color = Color(0.70 * jour, 0.80 * jour, jour, (0.05 + 0.09 * e.gaz) * souffle)
	_fumee.speed_scale = 1.0 + 0.8 * e.gaz
	for p in _gerbes:
		p.emitting = e.neige > 0.06
		p.color = Color(0.80 * jour, 0.89 * jour, jour, 0.6 * e.neige)
		p.initial_velocity_min = 0.8 + e.vite * 0.10
		p.initial_velocity_max = 1.8 + e.vite * 0.22 + e.neige * 1.5


func _eclaire(nom: String, lueur: Vector3) -> void:
	(_feux[nom] as ShaderMaterial).set_shader_parameter("lueur", lueur)


## Conducteur au volant : les mains suivent la jante, dans la limite des bras.
func assise() -> Dictionary:
	var mains: Array[Vector3] = []
	var tourne := clampf(-_braque * 3.2, -0.9, 0.9)
	for a: float in [PI - 0.45, 0.45]:
		mains.append(VOLANT + Basis(Vector3.RIGHT, PENCHE) * Vector3(cos(a + tourne) * 0.185, sin(a + tourne) * 0.185, 0.03))
	return {"pieds": [Vector3(-0.47, 0.37, -0.68), Vector3(-0.28, 0.37, -0.72)], "pique": 0.0, "bassin": Vector3(-0.37, 0.66, -0.01),
		"buste": -0.16, "penche": 0.0, "regard": _braque * -0.9, "mains": mains}
