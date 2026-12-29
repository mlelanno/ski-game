class_name Lift
extends RefCounted
## Une remontée : câble échantillonné, avec position et direction à une distance donnée.

const SIDE := {"telesiege": 2.7, "telecabine": 3.0, "telepherique": 5.0, "teleski": 1.3, "tapis": 0.0, "funiculaire": 0.0}
const HANG := {"telesiege": 3.1, "telecabine": 3.3, "telepherique": 5.6}
const GAP := {"telesiege": 24.0, "telecabine": 62.0, "teleski": 20.0}
const LABELS := {"telesiege": "Télésiège", "telecabine": "Télécabine", "telepherique": "Téléphérique",
	"teleski": "Téléski", "tapis": "Tapis", "funiculaire": "Funiculaire"}

var index := 0
var name := ""
var kind := ""
var speed := 6.0
var length := 0.0
var supports := PackedVector3Array()
var pts := PackedVector3Array()    ## câble échantillonné
var dist := PackedFloat32Array()
var info: Dictionary
var phase := 0.0
var bottom := Vector3.ZERO         ## au sol
var top := Vector3.ZERO


static func create(d: Dictionary, i: int, station: StationData) -> Lift:
	var l := Lift.new()
	l.index = i
	l.info = d
	l.kind = d.kind
	l.name = d.name if d.name != "" else "%s %d" % [LABELS[d.kind], i + 1]
	l.speed = d.speed
	for p: Array in d.points:
		l.supports.append(Vector3(p[0], p[1], p[2]))
	for k in l.supports.size() - 1:
		var a := l.supports[k]
		var b := l.supports[k + 1]
		var span := Vector2(b.x - a.x, b.z - a.z).length()
		var sag := minf(span * 0.018, 28.0) if l.aerial() or l.kind == "teleski" else 0.0
		var n := clampi(ceili(span / 14.0), 1, 80)
		for j in n:
			var t := float(j) / n
			l.pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	l.pts.append(l.supports[-1])
	l.dist.append(0.0)
	for k in range(1, l.pts.size()):
		l.dist.append(l.dist[k - 1] + l.pts[k].distance_to(l.pts[k - 1]))
	l.length = l.dist[-1]
	l.bottom = station.ground(l.pts[0].x, l.pts[0].z)
	l.top = station.ground(l.pts[-1].x, l.pts[-1].z)
	return l


func aerial() -> bool:
	return HANG.has(kind)


func key() -> String:
	return "%s#%d" % [name, index]


func title() -> String:
	return name if name.to_lower().begins_with(LABELS[kind].to_lower().left(5)) else "%s %s" % [LABELS[kind], name]


## Position sur le câble ; `side` = +1 montée, -1 descente.
func at(d: float, side := 1.0) -> Transform3D:
	d = clampf(d, 0.0, length)
	var i := clampi(dist.bsearch(d) - 1, 0, pts.size() - 2)
	var a := pts[i]
	var b := pts[i + 1]
	var t := (d - dist[i]) / maxf(dist[i + 1] - dist[i], 0.001)
	var flat := Vector3(b.x - a.x, 0, b.z - a.z).normalized() * side
	var right := flat.cross(Vector3.UP)
	return Transform3D(Basis(right, Vector3.UP, -flat), a.lerp(b, t) + right * float(SIDE[kind]))
