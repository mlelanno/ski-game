extends "res://tests/glide_tests.gd"
## Promesses de la V3 pour la glisse : virage à toute vitesse, longue glisse, schuss réaliste, objets durs,
## eau, roche, mort et caméra. godot --headless --path game res://tests/v3_glisse.tscn [-- station,…|aucune]


func _ready() -> void:
	Save.persistent = false
	_authority()
	_coast()
	_schuss()
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	for n in _keep:
		n.free()
	get_tree().quit(1 if failed else 0)


## Touche maintenue à 40, 70 et 100 km/h : taux de rotation de la course après une seconde, rayon, freinage.
func _authority() -> void:
	print("Virage touche à fond, pente de 12° : course tournée en 1 s, taux et rayon entre 0,4 et 1,2 s, dérive, vitesse après 1 s et 2,5 s")
	for kind: String in SNOWS:
		for tuck: float in [0.0, 1.0]:
			for kmh: float in [40.0, 70.0, 100.0]:
				var s := _on(12.0, kind, kmh / 3.6)
				var c := Skier.Controls.new()
				c.steer = 1.0
				c.tuck = tuck
				var turned := 0.0
				var one := 0.0
				var rate := 0.0
				var path := 0.0
				var drift := 0.0
				var v1 := 0.0
				for i in 300:
					var h := atan2(s.vel.x, s.vel.z)
					var d0 := s.distance
					s.step(1.0 / 120.0, c)
					var d := absf(wrapf(atan2(s.vel.x, s.vel.z) - h, -PI, PI))
					turned += d
					if i >= 48 and i < 144:
						rate += d
						path += s.distance - d0
					if i == 119:
						one = turned
						v1 = s.speed() * 3.6
						drift = rad_to_deg(absf(wrapf(atan2(-s.vel.x, -s.vel.z) - s.yaw, -PI, PI)))
				print("  %-7s schuss %.0f %3.0f km/h : %3.0f°, %3.0f°/s, R %3.0f m, dérive %2.0f°, %3.0f puis %3.0f km/h" % [kind, tuck, kmh, rad_to_deg(one),
						rad_to_deg(rate) / 0.8, path / maxf(rate, 0.001), drift, v1, s.speed() * 3.6])


func _coast() -> void:
	print("Lancé sur le plat, sans toucher à rien : distance avant l'arrêt")
	for kind: String in SNOWS:
		var line := "  %-7s" % kind
		for kmh: float in [15.0, 30.0, 50.0]:
			var s := _on(0.0, kind, kmh / 3.6)
			_run(s, Skier.Controls.new(), 60.0)
			line += "  %2.0f km/h : %3.0f m" % [kmh, s.distance]
		print(line)


func _schuss() -> void:
	print("Schuss départ arrêté, damée : vitesse après 1, 3, 5, 10 et 30 s")
	for deg: float in [0.0, 6.0, 12.0, 18.0, 25.0]:
		var s := _on(deg, "damée")
		var c := Skier.Controls.new()
		c.tuck = 1.0
		var line := "  %2.0f°" % deg
		var t := 0.0
		for until: float in [1.0, 3.0, 5.0, 10.0, 30.0]:
			_run(s, c, until - t)
			t = until
			line += "  %3.0f" % (s.speed() * 3.6)
		print(line)
