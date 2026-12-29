class_name SnowField
extends Node3D
## État de la neige : une seule source pour la glisse, le rendu et le son.
## Contrat (docs/DIRECTION.md) : `sample()` est lu par le skieur, `carve()` est écrit par lui.
##
## Principe : le temps qu'il fait est résumé par quelques vecteurs (neige transportée, chaleur reçue,
## regel). L'état en un point se déduit de ces vecteurs et du relief réel : pente, orientation, creux ou
## crête, altitude, forêt. Le même calcul existe dans shaders/snow_relief.gdshaderinc : ce que l'on voit
## est ce sur quoi on glisse. Seuls les passages du joueur sont mémorisés case par case.

enum Type { POUDREUSE, DAMEE, CROUTE, GLACE, PRINTEMPS, LOURDE }
const TYPE_NAMES := ["Poudreuse", "Neige damée", "Croûte", "Neige glacée", "Neige de printemps", "Neige lourde"]
const RELIEF_N := 1024
const PATCH := 0.5            ## côté d'une case de passages (m)

class Sample:
	var depth := 0.0      ## neige meuble sous le ski, en mètres : 0 (damé dur) à 1,2 (forte accumulation)
	var hardness := 0.5   ## 0 = plume, 0,3 = tassée, 0,55 = damée, 0,8 = croûte, 1 = glace
	var wet := 0.0        ## 0 = froide et sèche, 0,5 = printemps, 1 = soupe
	var support := 1.0    ## portance : 0 = on s'enfonce de toute la profondeur, 1 = on reste dessus
	var packed := 0.0     ## tassement par les passages précédents, 0..1
	var type := Type.DAMEE
	var piste := false

	## Enfoncement naturel d'un skieur (m), à vitesse nulle. L'élan et la spatule le réduisent.
	func sink() -> float:
		return depth * (1.0 - support) * 0.55

var station: StationData
var sky: SkyCycle
var tracks: Tracks

var loose := 0.3              ## neige meuble moyenne hors piste (m)
var piste_loose := 0.0        ## neige tombée sur les pistes depuis le damage (m)
var drift := Vector2.ZERO     ## transport par le vent, (x, z) en mètres de dépôt
var melt := Vector3.ZERO      ## chaleur du soleil encore dans la neige
var crust := Vector3.ZERO     ## neige fondue puis regelée
var glaze := 0.0              ## glaçage des pistes 0..1
var total := 0.0              ## neige tombée depuis le début de la partie (m)

var _out := Sample.new()
var _passes := {}             ## Vector2i -> Vector2(tassement, total au dernier passage)
var _shapes := PackedFloat32Array()
var _material: ShaderMaterial
var _axis := Vector2.RIGHT
var _detail := PackedByteArray()   ## copie de detail.bin, avec les pistes non damées en alpha
var _groomed_today := true


func setup(data: StationData, cycle: SkyCycle) -> void:
	station = data
	sky = cycle
	_detail = data.detail_image.get_data()
	_axis = cycle.wind_axis
	var c: Dictionary = cycle.climate
	loose = c.loose
	drift = _axis * float(c.drift)
	crust = Vector3(0.0, 0.35, 0.55).normalized() * float(c.crust)
	glaze = c.glaze


## Branche les traces et le terrain sur cet état. Appelé une fois par World.
func attach(terrain: Terrain, marks: Tracks) -> void:
	tracks = marks
	_material = terrain.material
	var raw := FileAccess.get_file_as_bytes("res://data/neige/relief.bin").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var img := Image.create_from_data(RELIEF_N, RELIEF_N, false, Image.FORMAT_RGBAH, raw)
	var full := img.duplicate() as Image
	full.convert(Image.FORMAT_RGBAF)
	_shapes = full.get_data().to_float32_array()
	img.generate_mipmaps()
	_material.set_shader_parameter("relief_tex", ImageTexture.create_from_image(img))
	_material.set_shader_parameter("wind_axis", _axis)
	_material.set_shader_parameter("track_near", tracks.near.get_texture())
	_material.set_shader_parameter("track_far", tracks.far.get_texture())
	_push()


# ---------------------------------------------------------------- évolution

func advance(delta: float, focus: Vector3) -> void:
	evolve(delta * sky.hours_per_second())
	if tracks:
		tracks.advance(focus)
		_push()


## Fait vieillir la neige de `h` heures de jeu.
func evolve(h: float) -> void:
	var fall := sky.snow_rate() * h * 0.01
	total += fall
	loose += fall
	piste_loose += fall
	# Tassement : la neige perd son air, plus vite au doux.
	var air := sky.temperature
	loose = lerpf(0.05, loose, exp(-h * (0.010 + 0.03 * smoothstep(-4.0, 4.0, air))))
	loose = minf(loose, 0.95)
	crust *= exp(-fall / 0.12)
	drift *= exp(-fall / 0.45 - h * 0.004)
	glaze = clampf(glaze - fall * 6.0, 0.0, 1.0)
	# Vent : au-delà de 6 m/s il emporte la neige froide et la dépose derrière les crêtes.
	var force := maxf(sky.mean_wind().length() - 6.0, 0.0)
	var carried := force * force * 0.0011 * h * clampf(loose / 0.12, 0.0, 1.0) * (1.0 - smoothstep(-2.0, 2.0, air))
	drift = (drift + sky.mean_wind().normalized() * carried).limit_length(0.32)
	loose -= carried * 0.12
	# Soleil : chaque versant chauffe selon son orientation ; la nuit et le froid regèlent.
	var sun := sky.sun_direction() if not sky.is_night() else Vector3.ZERO
	var warm := smoothstep(-13.0, 3.0, air)
	melt += sun * maxf(sun.y, 0.0) * 1.6 * sky.clearness() * warm * h * 0.42
	melt = melt.limit_length(1.0)
	var chill := 1.0 - exp(-h * (0.10 + (1.0 if sky.is_night() else 0.12) * (1.0 - smoothstep(-6.0, 2.0, air))))
	crust = (crust + melt * chill * 0.7 * (1.0 - smoothstep(-1.0, 2.0, air))).limit_length(1.0)
	glaze = clampf(glaze + melt.length() * chill * 0.35, 0.0, 1.0)
	melt *= 1.0 - chill
	# Les dameuses passent la nuit, sauf par grosse chute.
	if sky.hour > 4.0 and sky.hour < 7.0:
		if not _groomed_today and sky.snow_rate() < 2.0:
			piste_loose = 0.0
			glaze *= 0.6
			_groomed_today = true
	else:
		_groomed_today = false


func _push() -> void:
	_material.set_shader_parameter("loose", loose)
	_material.set_shader_parameter("piste_loose", piste_loose)
	_material.set_shader_parameter("drift", drift)
	_material.set_shader_parameter("melt", melt)
	_material.set_shader_parameter("crust", crust)
	_material.set_shader_parameter("glaze", glaze)
	_material.set_shader_parameter("track_near_rect", tracks.near_rect)
	_material.set_shader_parameter("track_far_rect", tracks.far_rect)
	RenderingServer.global_shader_parameter_set("snow_total", total)


# ---------------------------------------------------------------- lecture

## Creux (+1) ou crête (-1) à l'échelle de 40 m.
func hollow_at(x: float, z: float) -> float:
	var c := station.height_at(x, z)
	return clampf(((station.height_at(x + 40.0, z) + station.height_at(x - 40.0, z) + station.height_at(x, z + 40.0) + station.height_at(x, z - 40.0)) * 0.25 - c) / 5.0, -1.0, 1.0)


func _moved(n: Vector3, hollow: float, wood: float) -> float:
	return (Vector2(n.x, n.z).dot(drift) * 1.6 + hollow * drift.length() * 0.7) * (1.0 - wood * 0.85)


## État de la neige sous un ski. L'objet rendu est réutilisé d'un appel à l'autre : lire ses champs tout de suite.
func sample(x: float, z: float) -> Sample:
	var s := _out
	var m := _masks(x, z)
	var n := station.normal_at(x, z, station.cell)
	var moved := _moved(n, hollow_at(x, z), m.wood)
	var steep := 1.0 - n.y
	var air := sky.temperature_at(station.height_at(x, z))
	var piste: float = smoothstep(-1.4, 0.6, m.sdf) * (1.0 - m.mogul)
	var heat := maxf(n.dot(melt), 0.0)
	var shell := maxf(n.dot(crust), 0.0)
	var scour := clampf(-moved * 5.0 + drift.length() * 0.7 - 0.05, 0.0, 1.0)

	var deep := clampf(loose + moved, 0.0, 1.2) * (1.0 - smoothstep(0.22, 0.42, steep))
	s.depth = lerpf(deep, piste_loose, piste)
	s.wet = clampf(heat * 1.15 + smoothstep(-1.0, 5.0, air) * 0.55, 0.0, 1.0)
	# Dureté du fond : damé, ou neige naturelle durcie par le vent et le regel.
	var bed := lerpf(0.10 + 0.55 * scour, 0.55 + 0.15 * smoothstep(-6.0, -16.0, air), piste)
	bed = maxf(bed, shell * 0.85)
	if piste > 0.5:
		bed = maxf(bed, 0.55 + 0.45 * _ice_patch(x, z))
	# Une couche fraîche cache le fond ; il faut 12 cm pour l'oublier.
	var cover := clampf(s.depth / 0.12, 0.0, 1.0)
	s.hardness = lerpf(bed, 0.06 + s.wet * 0.18, cover if piste > 0.5 else cover * (1.0 - maxf(scour, shell) * 0.8))
	if m.mogul > 0.5:
		s.hardness = maxf(s.hardness, 0.38)
		s.depth *= 0.4
	# Passages : la neige se tasse, puis la chute suivante efface.
	var pass_: Vector2 = _passes.get(Vector2i(floori(x / PATCH), floori(z / PATCH)), Vector2.ZERO)
	s.packed = pass_.x * clampf(1.0 - (total - pass_.y) / 0.15, 0.0, 1.0)
	s.depth *= 1.0 - s.packed * 0.8
	s.hardness = maxf(s.hardness, s.packed * (0.42 if s.wet < 0.5 else 0.3))
	s.hardness = clampf(s.hardness * (1.0 - s.wet * 0.45), 0.0, 1.0)
	s.support = clampf(s.hardness * 1.5 + s.packed * 0.4 + s.wet * 0.1, 0.0, 1.0)
	s.piste = m.sdf > 0.0
	if s.hardness > 0.82:
		s.type = Type.GLACE
	elif s.wet > 0.35:
		s.type = Type.LOURDE if s.depth > 0.12 else Type.PRINTEMPS
	elif s.depth > 0.09 and s.hardness < 0.42:
		s.type = Type.POUDREUSE
	elif piste > 0.5 or s.packed > 0.5 or m.mogul > 0.5:
		s.type = Type.DAMEE
	else:
		s.type = Type.CROUTE if maxf(shell, scour) > 0.3 else Type.POUDREUSE
	return s


## Même tirage que terrain.gdshader : plaques de glace des pistes, étirées dans le sens du vent.
func _ice_patch(x: float, z: float) -> float:
	var along := x * _axis.x + z * _axis.y
	var across := -x * _axis.y + z * _axis.x
	return smoothstep(0.78, 1.02, _shape(along / 230.0, across / 170.0, 1) + glaze * 0.32) * smoothstep(0.05, 0.4, glaze)


## Hauteur de la surface visible au-dessus de `station.height_at()`, en mètres, sans les traces :
## 0 à 0,05 sur piste damée, 0 à 0,5 hors piste et sur les bosses. Purement local : le relief ne bouge pas.
func relief_at(x: float, z: float) -> float:
	var m := _masks(x, z)
	var n := station.normal_at(x, z, station.cell)
	var moved := _moved(n, hollow_at(x, z), m.wood)
	var lake := smoothstep(0.42, 0.50, m.water)
	var hold := 1.0 - smoothstep(0.22, 0.42, 1.0 - n.y)
	var deep := clampf(loose + moved, 0.0, 1.2) * hold * (1.0 - lake)
	var piste: float = smoothstep(-1.4, 0.6, m.sdf) * (1.0 - m.mogul)
	var mog: float = smoothstep(0.35, 0.75, m.mogul)
	var level: float = deep * 0.46 / (0.55 + deep) * (1.0 - piste) * (1.0 - m.built * 0.8) * (1.0 - mog)
	level += 0.08 * smoothstep(0.05, 0.38, m.water) * (1.0 - lake) * (1.0 - piste)
	var scour: float = clampf(-moved * 5.0 + drift.length() * 0.7 - 0.05, 0.0, 1.0) * (1.0 - m.wood * 0.85)
	var blades: float = scour * 0.13 * hold * (1.0 - piste) * (1.0 - mog) * (1.0 - m.built) * (1.0 - lake)
	var bumps := mog * hold * (0.10 + 0.30 * smoothstep(0.015, 0.07, 1.0 - n.y))
	var wx := x * _axis.x + z * _axis.y
	var wz := -x * _axis.y + z * _axis.x
	var h := level * (0.45 + 1.1 * _shape(wx / 61.0, wz / 61.0, 0))
	h += minf(piste_loose, 0.4) * 0.5 * piste * (0.6 + 0.8 * _shape(wx / 23.0, wz / 23.0, 0))
	h += blades * _shape(wx / 19.0, wz / 19.0, 1)
	h += bumps * _shape(x / 37.0, z / 37.0, 2)
	return h


func _shape(u: float, v: float, channel: int) -> float:
	if _shapes.is_empty():
		return 0.5
	var fx := fposmod(u, 1.0) * RELIEF_N - 0.5
	var fy := fposmod(v, 1.0) * RELIEF_N - 0.5
	var ix := floori(fx)
	var iy := floori(fy)
	var a := posmod(iy, RELIEF_N) * RELIEF_N
	var b := posmod(iy + 1, RELIEF_N) * RELIEF_N
	var l := posmod(ix, RELIEF_N)
	var r := posmod(ix + 1, RELIEF_N)
	fx -= ix
	fy -= iy
	return lerpf(lerpf(_shapes[(a + l) * 4 + channel], _shapes[(a + r) * 4 + channel], fx),
		lerpf(_shapes[(b + l) * 4 + channel], _shapes[(b + r) * 4 + channel], fx), fy)


var _mask := {"sdf": 0.0, "wood": 0.0, "water": 0.0, "mogul": 0.0, "built": 0.0}

## Cartes de surface lues avec interpolation, comme la carte graphique.
func _masks(x: float, z: float) -> Dictionary:
	var c := clampf((x + station.half.x) / station.cell, 0.0, station.cols - 1.001)
	var r := clampf((z + station.half.y) / station.cell, 0.0, station.rows - 1.001)
	var k := (int(r) * station.cols + int(c)) * 4
	var fx := c - int(c)
	var fz := r - int(r)
	var w := Vector4((1.0 - fx) * (1.0 - fz), fx * (1.0 - fz), (1.0 - fx) * fz, fx * fz) / 255.0
	var d := station.cols * 4
	var s := station.surface
	var e := _detail
	_mask.sdf = (Vector4(s[k], s[k + 4], s[k + d], s[k + d + 4]).dot(w) - 0.5) * 64.0
	_mask.wood = Vector4(s[k + 1], s[k + 5], s[k + d + 1], s[k + d + 5]).dot(w)
	_mask.water = Vector4(s[k + 2], s[k + 6], s[k + d + 2], s[k + d + 6]).dot(w)
	_mask.built = Vector4(e[k + 2], e[k + 6], e[k + d + 2], e[k + d + 6]).dot(w)
	_mask.mogul = Vector4(e[k + 3], e[k + 7], e[k + d + 3], e[k + d + 7]).dot(w)
	return _mask


# ---------------------------------------------------------------- écriture

## Trace laissée par les skis ou la planche ; un appel par image suffit, les points sont espacés ici.
## `p` : contact au sol. `right` : axe latéral des skis. `edge` : prise de carre, -1 (gauche) à 1 (droite).
## `sink` : enfoncement sous la surface visible (m). La largeur vient du dérapage réel, mesuré entre deux points.
func carve(p: Vector3, right: Vector3, edge: float, sink: float, board: bool) -> void:
	if tracks == null or not tracks.mark(p, right, edge, sink, board, total):
		return
	var key := Vector2i(floori(p.x / PATCH), floori(p.z / PATCH))
	var old: Vector2 = _passes.get(key, Vector2.ZERO)
	var kept := old.x * clampf(1.0 - (total - old.y) / 0.15, 0.0, 1.0)
	_passes[key] = Vector2(minf(kept + 0.34, 1.0), total)
