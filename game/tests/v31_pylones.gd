extends Node
## Pylônes plantés sur l'axe d'une piste, station par station : godot --headless res://tests/v31_pylones.tscn


func _ready() -> void:
	var total := [0, 0, 0, 0, 0]
	for id in StationData.list_ids():
		var s := StationData.load_station(id)
		var axes: Array[PackedVector2Array] = []
		for p: Dictionary in s.doc.pistes:
			for l: Array in p.lines:
				var a := PackedVector2Array()
				for q: Array in l:
					a.append(Vector2(q[0], q[1]))
				axes.append(a)
		var n := [0, 0, 0, 0, 0]     # pylônes, relevés à moins de 4 m d'un axe, calculés à moins de 4 m, de 8 m, câble trop bas
		for i in (s.doc.lifts as Array).size():
			var d: Dictionary = s.doc.lifts[i]
			var l := Lift.create(d, i, s)
			if not Lift.DESSOUS.has(l.kind):
				continue
			for k in l.pylons:
				var p := Vector2(l.supports[k].x, l.supports[k].z)
				var loin := INF
				for a in axes:
					loin = minf(loin, Lift._ecart_ligne(a, p))
				var releve := false          # un appui des données, sur une ligne relevée au moins en partie
				if d.pylons != "estimes":
					for q: Array in d.points:
						releve = releve or Vector2(q[0], q[2]).distance_to(p) < 0.2
				n[0] += 1
				n[1] += int(releve and loin < 4.0)
				n[2] += int(not releve and loin < 4.0)
				n[3] += int(not releve and loin < 8.0)
			for p in l.pts:
				n[4] += int(p.y - s.height_at(p.x, p.z) < float(Lift.DESSOUS[l.kind]))
		print("  %-18s %4d pylônes, sur un axe : %d relevés, %d calculés ; calculés à moins de 8 m : %d ; câble trop bas : %d" % ([id] + n))
		for j in 5:
			total[j] += n[j]
	print("TOTAL %s" % [total])
	get_tree().quit()
