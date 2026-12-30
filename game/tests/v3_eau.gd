extends Node
## Eau de la V3, sans affichage, sur toutes les rivières des six stations :
## godot --headless --path game res://tests/v3_eau.tscn [-- station,station…]
## Aucune marche, aucune eau au-dessus des berges, aucun trou entre l'eau et la rive, rochers solides.

const STEP_MAX := 0.30        ## chute permise d'un mètre à l'autre en plus de la pente moyenne (m)

var failed := 0


func check(bad: int, total: int, what: String) -> void:
	print("  %s %s : %d défaut(s) sur %d" % ["ok   " if bad == 0 else "ÉCHEC", what, bad, total])
	failed += int(bad > 0)


func _ready() -> void:
	Save.persistent = false
	GameInput.install()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")))
	for id in ids:
		var world := World.build(id)
		add_child(world)
		await get_tree().process_frame
		print(id)
		_rivers(world.water)
		_surface(world.water)
		_meshes(world.water)
		world.queue_free()
		await get_tree().process_frame
	print("eau : %d contrôle(s) en échec" % failed)
	get_tree().quit(1 if failed else 0)


func _rivers(water: Water) -> void:
	var points := 0
	var climb := 0
	var steps := 0
	var high := 0
	var walls := 0
	var tubs := 0
	var deep := 0
	var brooks := 0
	var seams := 0
	var joints := 0
	var length := 0.0
	var before: WaterReach
	for r in water.reaches:
		r.profile(water.station)
		var n := r.axis.size()
		brooks += int(not r.river)
		tubs += int(n < 15 and not r.plunge and r.up != WaterReach.End.FLOW and r.down != WaterReach.End.FLOW)
		for i in n:
			points += 1
			var side := Vector2(r.dir[i].y, -r.dir[i].x)
			var a := r.axis[i] + side * (r.left[i] + 0.4)
			var b := r.axis[i] - side * (r.right[i] + 0.4)
			var bank := minf(water.station.height_at(a.x, a.y), water.station.height_at(b.x, b.y))
			var over := bank < r.y[i] - 0.02
			high += int(over)
			deep += int(bank > r.y[i] + 2.0)
			walls += int(bank > r.y[i] + 2.0 and not r.river)
			if over and high <= 3:
				print("    eau haute de %.2f m en %s (%s, bout %d %d)" % [r.y[i] - bank, r.axis[i], "rivière" if r.river else "ruisseau", i, n])
			if i == 0:
				continue
			length += r.axis[i].distance_to(r.axis[i - 1]) if r.river else 0.0
			var drop := r.y[i - 1] - r.y[i]
			climb += int(drop < -0.001)
			var k0 := maxi(i - 8, 0)
			var k1 := mini(i + 7, n - 1)
			var mean := (r.y[k0] - r.y[k1]) / (k1 - k0)
			if drop > mean * 1.6 + STEP_MAX and not _by_fall(water, r.axis[i]):
				steps += 1
				print("    marche de %.2f m en %s, pente %.2f" % [drop, r.axis[i], mean])
		if r.river and before and before.river and before.seed_ == r.seed_ and before.down == WaterReach.End.FLOW and r.up == WaterReach.End.FLOW and before.start + before.axis.size() - 1 == r.start:
			joints += 1
			var same := before.axis[-1].distance_to(r.axis[0]) < 0.01 and absf(before.y[-1] - r.y[0]) < 0.001 and absf(before.left[-1] - r.left[0]) < 0.001 and absf(before.right[-1] - r.right[0]) < 0.001
			seams += int(not same)
		before = r
	print("  %d tronçons, %.1f km de rivière visible" % [water.reaches.size(), length / 1000.0])
	print("  %d ruisseaux ouverts ; rivières encaissées de plus de 2 m : %d points" % [brooks, deep - walls])
	check(tubs, water.reaches.size(), "aucune fenêtre de moins de 15 m")
	check(walls, points, "aucun ruisseau en fosse de plus de 2 m")
	check(climb, points, "l'eau descend toujours")
	check(steps, points, "aucune marche")
	check(high, points, "aucune eau au-dessus des berges")
	check(seams, joints, "tronçons voisins jointifs")


func _by_fall(water: Water, p: Vector2) -> bool:
	return water.falls.any(func(f: WaterFall) -> bool: return p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(f.top.x, f.top.z), Vector2(f.bottom.x, f.bottom.z))) < 8.0)


## `surface_at` : même niveau que le ruban sur toute la largeur, plus rien au-delà de la berge.
func _surface(water: Water) -> void:
	var dry := 0
	var wrong := 0
	var spill := 0
	var stuck := 0
	var total := 0
	for r in water.reaches:
		for i in range(2, r.axis.size() - 2, 3):
			var side := Vector2(r.dir[i].y, -r.dir[i].x)
			for u: float in [-0.9, -0.5, 0.0, 0.5, 0.9]:
				total += 1
				var p := r.axis[i] + side * (r.left[i] if u > 0.0 else r.right[i]) * u
				var s := water.surface_at(p.x, p.y)
				dry += int(s.kind == Water.Kind.NONE)
				if s.kind == Water.Kind.OPEN and s.lake == null and absf(s.height - r.y[i]) > 0.6:
					wrong += 1
					print("    niveau %.2f au lieu de %.2f en %s (rivière %s)" % [s.height, r.y[i], p, r.river])
				if u == 0.0 and s.kind == Water.Kind.OPEN:
					var q := water.bank_near(p.x, p.y)
					stuck += int(water.surface_at(q.x, q.z).kind == Water.Kind.OPEN)
			for u: float in [-1.0, 1.0]:
				var edge := 0.0        # au virage, le ruban affiché suit le rang voisin le plus large
				for k in range(i - 2, i + 3):
					edge = maxf(edge, r.left[k] if u > 0.0 else r.right[k])
				var p := r.axis[i] + side * (edge + 0.6) * u
				var j := r.index_at(p.x, p.y)
				if j >= 0 and absi(j - i) <= maxi(3, int(r.width * 0.5)):   # plus loin, c'est une autre boucle du cours d'eau
					spill += 1
					print("    eau au-delà de la rive en %s (rivière %s, large %.1f, rang %d vu %d)" % [p, r.river, r.width, i, j])
	check(dry, total, "surface_at voit l'eau d'une rive à l'autre")
	check(wrong, total, "surface_at donne le bon niveau")
	check(spill, total, "rien au-delà de la rive")
	check(stuck, total / 5, "retour sur une berge sèche")


## Maillages : l'eau touche la berge partout, et la berge rejoint la neige.
func _meshes(water: Water) -> void:
	var gaps := 0
	var hang := 0
	var points := 0
	var rocks := 0
	var known := water.solids.count
	var splits := _splits(water)
	var n := 0
	var turn := maxi(1, water.reaches.size() / 220)
	var wet := 0
	var meets := 0
	var bare := 0
	var worst := Vector3.ZERO       # écart de niveau, puis lieu
	for k in water.reaches.size():
		var r := water.reaches[k]
		var others := water.around(r)
		if r.down == WaterReach.End.BRIDGE:
			var e := r.axis.size() - 1
			for u: float in [2.0, WaterReach.UNDER - 0.5]:
				var p := r.axis[e] + r.dir[e] * u
				var over := r.y[e] - r._drop() * u - water.snow_top(p)
				bare += int(over > 0.05)
				if over > 0.05 and bare <= 4:
					print("    eau à l'air libre de %.2f m sous un pont en %s" % [over, p])
		if k % turn and others.is_empty():
			continue
		meets += int(not others.is_empty())
		for i in range(0, r.axis.size(), 2) if not others.is_empty() else []:
			for o in others:
				var j := o.index_at(r.axis[i].x, r.axis[i].y)
				if j >= 0 and absf(o.y[j] - r.y[i]) > worst.x:
					worst = Vector3(absf(o.y[j] - r.y[i]), r.axis[i].x, r.axis[i].y)
		r.prepare(water)
		r.build()
		for b: Array in r.out_arrays.banks:
			var v: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
			for i: int in _unique(b[Mesh.ARRAY_INDEX]) if not others.is_empty() else []:
				var p := v[i * WaterMesh.BANK_ROWS + 1].lerp(v[i * WaterMesh.BANK_ROWS + 2], 0.5)
				for o in others:
					var j := o.index_at(p.x, p.z)
					if j >= 0:
						wet += 1
						if wet <= 4:
							print("    berge dans l'eau d'un autre bras en %s, %.2f m au-dessus" % [p, p.y - o.y[j]])
			for i in range(0, v.size(), WaterMesh.BANK_ROWS):
				points += 1
				var foot := v[i + WaterMesh.BANK_ROWS - 1]
				var j := r.index_at(foot.x, foot.z)
				if j >= 0:
					if foot.y > r.y[j] + 1.6 or (foot.y > r.y[j] and r.up != WaterReach.End.BRIDGE and r.down != WaterReach.End.BRIDGE):
						gaps += 1
						print("    pied de berge à %.2f m de l'eau en %s" % [foot.y - r.y[j], foot])
				var top := water.snow_top(Vector2(v[i].x, v[i].z))
				if v[i].y > top + 0.25:
					hang += 1
					if hang <= 4:
						print("    berge %.2f m au-dessus de la neige en %s (rivière %s, amont %d aval %d, large %.1f)" % [v[i].y - top, v[i], r.river, r.up, r.down, r.width])
		r.finish(water)
		rocks += r._rocks.size() + r._blocks.size()
		r.node.free()
		r.node = null
		n += 1
	print("  %d tronçons montés, %d rochers et blocs, %d solides inscrits" % [n, rocks, water.solids.count - known])
	check(splits.x, splits.y, "aucune fente entre deux tronçons, de près comme de loin")
	print("  %d tronçons au contact d'un autre bras, eaux mêlées à %.2f m de niveau au pire en (%.0f, %.0f)" % [meets, worst.x, worst.y, worst.z])
	check(bare, points, "sous un pont de neige, l'eau reste sous la neige")
	check(wet, points, "aucune berge au milieu de l'eau d'un autre bras")
	check(gaps, points, "le pied de berge plonge dans l'eau")
	check(hang, points, "la berge rejoint la neige")
	check(int(rocks > 0 and water.solids.count == known), 1, "rochers inscrits dans solids")


## Rangs de rive réellement affichés.
func _unique(idx: PackedInt32Array) -> Array:
	var out := {}
	for i in idx:
		out[i / WaterMesh.BANK_ROWS] = true
	return out.keys()


## Premier et dernier rang de deux tronçons qui se suivent : mêmes points, même rehaussement au loin.
func _splits(water: Water) -> Vector2i:
	var out := Vector2i.ZERO
	for k in range(1, water.reaches.size()):
		var a := water.reaches[k - 1]
		var b := water.reaches[k]
		if not (a.river and b.river and a.seed_ == b.seed_ and a.start + a.axis.size() - 1 == b.start):
			continue
		if out.y >= 60:
			break
		out.y += 1
		a.prepare(water)
		b.prepare(water)
		var wa := a._water()
		var wb := b._water()
		var va: PackedVector3Array = wa[Mesh.ARRAY_VERTEX]
		var vb: PackedVector3Array = wb[Mesh.ARRAY_VERTEX]
		var ua: PackedVector2Array = wa[Mesh.ARRAY_TEX_UV2]
		var ub: PackedVector2Array = wb[Mesh.ARRAY_TEX_UV2]
		var m := clampi(int(a.width / 0.45) + 1, 8, 33)
		var bad := false
		for c in m:
			var p := va[va.size() - m + c]
			bad = bad or p.distance_to(vb[c]) > 0.02 or absf(ua[ua.size() - m + c].x - ub[c].x) > 0.02
		out.x += int(bad)
	return out
