extends "res://tests/shots.gd"
## Vues de contrôle du lot neige, V3 : godot res://tests/v3_neige_vues.tscn -- <station> <dossier> <vue,vue…>
## Traces (223239), falaises (224831, 225508), bord de carte (230450), ombres au sol (230805).


## Virages, dérapage puis arrêt ; la caméra regarde ensuite la trace de près.
func _v_trace_piste() -> void:
	_play()
	main._fade.visible = false
	sim(7.0, 0.3, 0.9)
	await _over(main.skier.pos, 1.0)

func _v_trace_poudre() -> void:
	_play()
	main._fade.visible = false
	_off_piste()
	sim(6.0, 0.7, 0.9)
	await _over(main.skier.pos, 1.0)

## Petits pas dans tous les sens au même endroit : c'est ainsi que naissaient les tranchées carrées.
func _v_trace_pietine() -> void:
	_play()
	main._fade.visible = false
	var t := 0.0
	while t < 16.0:
		main.controls.steer = signf(sin(t * 0.9))
		main.controls.tuck = 1.0 if fmod(t, 4.0) < 1.6 else 0.0
		main.controls.brake = 1.0 if fmod(t, 4.0) > 2.6 else 0.0
		main._glide_step(1.0 / 60.0)
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), 1.0 / 60.0)
		t += 1.0 / 60.0
	main.controls.brake = 0.0
	await _over(main.skier.pos, 1.0)

func _v_trace_freine() -> void:
	_play()
	main._fade.visible = false
	_off_piste()
	sim(6.0, 0.4, 0.9)
	for i in 100:
		main.controls.brake = 1.0
		main._glide_step(1.0 / 60.0)
	main.controls.brake = 0.0
	await _over(main.skier.pos, 1.0)

func _v_trace_loin() -> void:
	_play()
	main._fade.visible = false
	sim(14.0, 0.5, 0.9)
	var p := main.skier.pos
	var f := main.skier.forward()
	await _free(p + f * 6.0 + Vector3(0, 9, 0), p - f * 30.0, 10.5)

## Derrière et au-dessus du skieur, face à la trace qu'il vient de laisser.
func _over(p: Vector3, far: float) -> void:
	var f := main.skier.forward()
	await _free(p + f * 2.5 * far + f.cross(Vector3.UP) * 2.0 * far + Vector3(0, 2.4 * far, 0), p - f * 4.0 * far, 10.5)


## Caméra libre, jeu arrêté, neige et ombres à jour.
func _free(from: Vector3, to: Vector3, hour: float) -> void:
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	from.y = maxf(from.y, main.world.station.height_at(from.x, from.z) + 1.5)
	main.world.sky.hour = hour
	main.world.sky.set_weather(SkyCycle.Weather.CLAIR, true)
	var cam := get_viewport().get_camera_3d()
	for i in 14:
		cam.look_at_from_position(from, to)
		main.world.advance(0.02, to if from.distance_to(to) < 60.0 else from)
		main.world.update_view(cam)
		await get_tree().process_frame


## La paroi la plus raide de la station, de près puis de loin.
func _wall(back: float, up: float, hour := 11.5) -> void:
	_play()
	var d := main.world.station
	var best := Vector3.ZERO
	var low := 1.0
	for z in range(int(-d.half.y) + 500, int(d.half.y) - 500, 60):
		for x in range(int(-d.half.x) + 500, int(d.half.x) - 500, 60):
			var n := d.normal_at(x, z, 20.0)
			if n.y < low and n.z > 0.1:
				low = n.y
				best = d.ground(x, z)
	var n := d.normal_at(best.x, best.z, 30.0)
	var out := Vector3(n.x, 0, n.z).normalized()
	print("paroi à %.0f degrés en %s" % [rad_to_deg(acos(low)), best])
	await _free(best + out * back + out.cross(Vector3.UP) * back * 0.4 + Vector3(0, up, 0), best, hour)

func _v_paroi_pres() -> void:
	await _wall(9.0, 5.0)

func _v_paroi() -> void:
	await _wall(70.0, 25.0)

func _v_paroi_loin() -> void:
	await _wall(700.0, 250.0)

## Même point de vue que 225508 : debout au plus haut sommet de la station.
func _v_sommet() -> void:
	_play()
	var d := main.world.station
	var top := 0
	for i in d.heights.size():
		if d.heights[i] > d.heights[top]:
			top = i
	var p := d.ground((top % d.cols) * d.cell - d.half.x, (top / d.cols) * d.cell - d.half.y)
	await _free(p + Vector3(14, 5, 16), p + Vector3(0, -5, 0), 12.4)


## Quatre bords : la caméra se tient à 250 m de la limite, au point le plus haut, et regarde dehors.
func _edge(side: int, back := 250.0, up := 12.0) -> void:
	_play()
	var d := main.world.station
	var best := Vector3(0, -1e9, 0)
	for i in 80:
		var t := lerpf(-0.8, 0.8, i / 79.0)
		var x := t * d.half.x if side < 2 else (d.half.x - back) * (1.0 if side == 2 else -1.0)
		var z := (d.half.y - back) * (1.0 if side == 0 else -1.0) if side < 2 else t * d.half.y
		if d.height_at(x, z) > best.y:
			best = d.ground(x, z)
	if d.surface[(int((best.z + d.half.y) / d.cell) * d.cols + int((best.x + d.half.x) / d.cell)) * 4 + 1] > 40:
		up += 34.0                              # au-dessus des cimes
	var out: Vector3 = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)][side]
	await _free(best + Vector3(0, up, 0), best + out * 900.0 + Vector3(0, -60, 0), 9.85)

func _v_bord_sud() -> void:
	await _edge(0)
func _v_bord_nord() -> void:
	await _edge(1)
func _v_bord_est() -> void:
	await _edge(2)
func _v_bord_ouest() -> void:
	await _edge(3)

func _v_bord_haut() -> void:
	await _edge(0, 900.0, 260.0)

## Gerbe en plein vol. `side` et `ahead` : place de la caméra autour du skieur (m).
func _spray(powder: bool, brake: float, side: float, ahead: float, hour := 10.5) -> void:
	_play()
	main._fade.visible = false
	if powder:
		_off_piste()
	sim(5.0, 0.9, 0.2)
	main.set_process(false)
	main.set_physics_process(false)
	main.hud.visible = false
	main.world.sky.hour = hour
	main.world.sky.set_weather(SkyCycle.Weather.CLAIR, true)
	var cam := get_viewport().get_camera_3d()
	for i in 50:
		var dt := clampf(get_process_delta_time(), 0.004, 0.033)
		main.controls.steer = 0.9
		main.controls.tuck = 0.0
		main.controls.brake = brake if i > 20 else 0.0
		main._glide_step(dt)
		var s := main.skier
		var f := s.forward()
		cam.look_at_from_position(s.pos + f * ahead + f.cross(Vector3.UP) * side + Vector3(0, 1.5, 0), s.pos + Vector3(0, 0.7, 0))
		main.world.advance(dt, s.pos)
		main.world.update_view(cam)
		await get_tree().process_frame
	main.controls.brake = 0.0

func _v_gerbe_piste() -> void:
	await _spray(false, 0.0, -4.0, 3.0)
func _v_gerbe_derriere() -> void:
	await _spray(false, 0.0, 1.0, -6.0)
func _v_gerbe_frein() -> void:
	await _spray(false, 1.0, 3.0, 5.0)
func _v_gerbe_poudre() -> void:
	await _spray(true, 0.0, -4.0, 3.5)
func _v_gerbe_soir() -> void:
	await _spray(true, 0.0, 5.0, 2.0, 16.2)


## Endroits signalés par l'inspecteur, de près sous deux angles puis de loin.
const SEEN := {"zermatt": [Vector2(2313, -2985), Vector2(1272, 4238)], "jackson_hole": [Vector2(2204, -878)],
	"poiana_brasov": [Vector2(317, 1101)], "markstein": [Vector2(242, -28)]}

func _at(i: int, away: float, up: float, turn: float) -> void:
	_play()
	var d := main.world.station
	var all: Array = SEEN.get(d.id, [])
	if i >= all.size():
		return
	var p := d.ground(all[i].x, all[i].y)
	var n := d.normal_at(p.x, p.z, 20.0)
	await _free(p + Vector3(n.x, 0, n.z).normalized().rotated(Vector3.UP, turn) * away + Vector3(0, up, 0), p, 10.5)

func _v_vu_a() -> void:
	await _at(0, 14.0, 6.0, 0.6)
func _v_vu_b() -> void:
	await _at(0, 16.0, 7.0, 2.6)
func _v_vu_loin() -> void:
	await _at(0, 220.0, 70.0, -0.3)
func _v_vu_c() -> void:
	await _at(1, 45.0, 12.0, 0.3)


## Départ, soleil bas : ombres longues au sol.
func _v_ombres() -> void:
	_play()
	main._fade.visible = false
	sim(3.0, 0.6, 0.3)
	main.world.sky.hour = 15.8
	main.world.sky.set_weather(0, true)
	await frames(8)


## Tirets blancs de 230800 et 230805 : crête la plus proche du départ, vue en travers du vent.
## `slide` : vitesse latérale de la caméra (m/s), qui étire les flocons.
func _tirets(w: int, slide: float) -> void:
	_play()
	main._fade.visible = false
	var sky := main.world.sky
	var best := main.skier.pos
	var gap := INF
	for r in sky._flakes._ridges:
		if r.distance_to(main.skier.pos) < gap:
			gap = r.distance_to(main.skier.pos)
			best = r
	var side := Vector3(-sky.wind_axis.y, 0.0, sky.wind_axis.x)
	var along := Vector3(sky.wind_axis.x, 0.0, sky.wind_axis.y)
	var from := best + side * 90.0 + along * 25.0
	from.y = maxf(best.y + 6.0, main.world.station.height_at(from.x, from.z) + 4.0)
	await _free(from, best + along * 25.0, 10.5)
	sky.set_weather(w, true)
	var cam := get_viewport().get_camera_3d()
	for i in 60:
		cam.position += along * slide / 60.0
		main.world.advance(1.0 / 60.0, cam.position)
		main.world.update_view(cam)
		await get_tree().process_frame

func _v_tirets_vent() -> void:
	await _tirets(SkyCycle.Weather.VENT, 0.0)
func _v_tirets_neige() -> void:
	await _tirets(SkyCycle.Weather.NEIGE, 15.0)

## Le passage le plus raide d'une piste non damée : bosses, et neige d'un bout à l'autre.
func _v_non_damee() -> void:
	_play()
	var d := main.world.station
	var best := Vector3.ZERO
	var low := 1.0
	for p: Dictionary in d.doc.pistes:
		if p.get("groomed") == false and p.difficulty != "itineraire":
			for l: Array in p.lines:
				for q: Array in l:
					var n := d.normal_at(q[0], q[1], 20.0)
					if n.y < low and d.inside(q[0], q[1], 200.0):
						low = n.y
						best = d.ground(q[0], q[1])
	var n := d.normal_at(best.x, best.z, 20.0)
	print("piste non damée à %.0f degrés en %s" % [rad_to_deg(acos(low)), best])
	await _free(best + Vector3(n.x, 0, n.z).normalized().rotated(Vector3.UP, 0.7) * 45.0 + Vector3(0, 12, 0), best, 10.5)
