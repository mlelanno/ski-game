extends Node3D
## Bâtons et pas de patineur, mesurés image par image : godot --headless --path game res://tests/v4_gestes.tscn

const SIM := preload("res://tests/glide_tests.gd")
const DT := 1.0 / 60.0

var passed := 0
var failed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	for cas: Array in [
			["Arrêt", 0.0, 0.0, 0.0, 6.0, 25.0], ["Arrêt en travers", 25.0, 0.0, 0.0, 6.0, 25.0], ["Glisse droite", 12.0, 14.0, 0.0, 8.0, 40.0], ["Bosses", 12.0, 12.0, 0.25, 8.0, 90.0],
			["Virages", 14.0, 14.0, 0.0, 12.0, 110.0], ["Virages sur bosses", 14.0, 12.0, 0.2, 12.0, 130.0], ["Freinage", 14.0, 14.0, 0.0, 5.0, 100.0], ["Saut", 14.0, 13.0, 0.0, 4.0, 110.0]]:
		_batons(cas)
	for v: float in [25.0, 32.0, 38.0, 45.0]:
		for deg: float in [0.0, 3.0]:
			_patineur(v, deg)
	print("Gestes : %d réussis, %d échecs" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _skieur(deg: float, neige: String, bosses := 0.0) -> Skier:
	var s := Skier.new()
	var champ: SnowField = SIM.Fixed.new(neige)
	add_child(champ)
	s.setup(SIM.Slope.new(deg, bosses), champ)
	return s


func _modele() -> SkierModel:
	var m := SkierModel.new()
	add_child(m)
	m.dress(0, false)
	return m


## Vitesse angulaire des bâtons vus du corps (degrés par image) : pic, et images au-dessus de 8°.
func _batons(cas: Array) -> void:
	var s := _skieur(cas[1], "damée", cas[3])
	s.place(0.0, 5.0, Vector3(1, 0, 0) if cas[0] == "Arrêt en travers" else Vector3(0, 0, 1))
	s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * cas[2]
	var m := _modele()
	var c := Skier.Controls.new()
	var t := 0.0
	var avant := [Vector3.ZERO, Vector3.ZERO]
	var pire := 0.0
	var quand := 0.0
	var somme := 0.0
	var vifs := 0
	while t < cas[4]:
		if String(cas[0]).begins_with("Virages"):
			c.steer = signf(sin(t * TAU / 3.0))
		c.brake = float(cas[0] == "Freinage" and t > 1.0 and t < 2.5)
		c.jump_held = cas[0] == "Saut" and t < 1.0
		c.jump_released = cas[0] == "Saut" and t >= 1.0 and t < 1.0 + DT
		s.step(DT, c)
		m.pose_from(s, c, DT)
		t += DT
		for i in 2:
			var d: Vector3 = -(m._poles[i].transform.basis.y)
			if t > 0.6:
				var a: float = rad_to_deg(d.angle_to(avant[i]))
				somme += a
				vifs += int(a > 8.0)
				if a > pire:
					pire = a
					quand = t
			avant[i] = d
	print("Bâtons, %s : pic %.1f° par image (à %.2f s), moyenne %.2f°, %d images vives" % [cas[0], pire, quand, somme / (cas[4] / DT * 2.0), vifs])
	check(pire * 60.0 / 10.0 < cas[5], "bâtons calmes, %s : %.1f° par image" % [cas[0], pire])
	m.free()


## Neige dure : grand virage, puis poussée sans relâcher la direction, puis tout droit.
func _patineur(kmh: float, deg: float) -> void:
	var s := _skieur(deg, "glace")
	s.place(0.0, 5.0, Vector3(0, 0, 1))
	s.vel = s.forward() * kmh / 3.6
	var m := _modele()
	var c := Skier.Controls.new()
	var t := 0.0
	var ecart := 0.0
	var croise := 0.0
	var vif := 0.0
	var pris := 0
	var etat := false
	var avant := [Vector3.ZERO, Vector3.ZERO]
	while t < 6.0:
		c.steer = 1.0 if t > 0.5 and t < 2.4 else -1.0 if t > 3.4 and t < 4.4 else 0.0
		c.tuck = float(t > 1.3)
		s.step(DT, c)
		m.pose_from(s, c, DT)
		t += DT
		if (s.gait.kind == Gait.Kind.SKATE) != etat:
			etat = not etat
			pris += 1
		for i in 2:
			var k := -1.0 if i == 0 else 1.0
			var p := m._skis[i].position
			if t > 0.6:
				vif = maxf(vif, (p - avant[i]).length() / DT)
			avant[i] = p
			if s.gait.kind == Gait.Kind.SKATE:
				ecart = maxf(ecart, Vector2(p.x, p.z).length())
				croise = maxf(croise, -p.x * k)
	print("Patineur, %d km/h, %d° : pied au plus loin %.2f m, croisé %.2f m, ski %.1f m/s, %d changements, fin à %.0f km/h" % [kmh, deg, ecart, croise, vif, pris, s.speed() * 3.6])
	check(ecart < 0.75 and croise < 0.10 and vif < 4.5 and pris <= 6, "patineur propre à %d km/h, %d°" % [kmh, deg])
	m.free()