class_name SnowField
extends Node3D
## État de la neige : une seule source pour la glisse, le rendu et le son.
## Contrat (docs/DIRECTION.md) : `sample()` est lu par le skieur, `carve()` est écrit par lui.

class Sample:
	var depth := 0.0      ## neige meuble sous le ski (m) : 0 sur piste damée, jusqu'à ~1 en poudreuse
	var hardness := 0.5   ## 0 = plume, 0,5 = damée, 1 = glace
	var wet := 0.0        ## 0 = froide et sèche, 1 = neige de printemps
	var piste := false

var station: StationData
var sky: SkyCycle
var _out := Sample.new()


func setup(data: StationData, cycle: SkyCycle) -> void:
	station = data
	sky = cycle


## L'objet rendu est réutilisé d'un appel à l'autre : lire ses champs tout de suite.
func sample(x: float, z: float) -> Sample:
	_out.piste = station.piste_distance(x, z) > 0.0
	_out.depth = 0.0 if _out.piste else 0.35
	_out.hardness = 0.55 if _out.piste else 0.12
	_out.wet = 0.0
	return _out


## Trace laissée par une carre. `edge` : -1..1 (inclinaison), `sink` : enfoncement (m).
func carve(_p: Vector3, _right: Vector3, _edge: float, _sink: float, _board: bool) -> void:
	pass


func advance(_delta: float, _focus: Vector3) -> void:
	pass
