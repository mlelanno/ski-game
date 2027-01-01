class_name Figures
extends RefCounted
## Noms et points des figures. Une figure est un Dictionary :
## {nom, flips, vrilles, desaxe, grab, air, hauteur, distance, proprete, points, reussie}
## flips en tours (+ arrière), vrilles en degrés (+ droite), hauteur et distance en mètres, proprete de 0 à 1.

const GRABS := {"a": ["Safety", "Indy"], "b": ["Mute", "Method"]}      ## [à skis, en snowboard]
const FOIS := ["", "", "Double ", "Triple ", "Quadruple "]
const SUR_PLACE := 4.0       ## mètres sous lesquels rien ne compte


static func nom_grab(k: String, board: bool) -> String:
	return GRABS[k][int(board)] if GRABS.has(k) else k


static func nom(f: Dictionary) -> String:
	var n := absi(roundi(f.flips))
	var tour := roundi(absf(f.vrilles) / 180.0) * 180
	if f.has("butter"):
		return ("Nose butter" if f.butter == "nose" else "Tail butter") + (" %d" % tour if tour else "")
	var base := ""
	if n > 0:
		base = FOIS[mini(n, 4)]
		if tour == 0:
			base += "Backflip" if f.flips > 0.0 else "Frontflip"
		elif f.flips < 0.0:
			base += "Misty %d" % tour
		else:      # sortie en marche arrière : rodeo ; dans le sens de la marche : cork
			base += ("Rodeo %d" if tour % 360 else "Cork %d") % tour
	elif tour > 0:
		base = str(tour)
	var g: String = f.get("grab", "")
	if g:
		return "%s %s" % [base, g] if base else g
	return base if base else "Saut"


## Difficulté, hauteur, réception, et variété : une figure déjà faite (`deja`, liste de noms) ne vaut presque rien.
static func points(f: Dictionary, deja: Array) -> int:
	if not f.get("reussie", true) or float(f.get("distance", 0.0)) < SUR_PLACE:
		return 0
	var n := absi(roundi(f.flips))
	var tour := roundi(absf(f.vrilles) / 180.0)
	if f.has("butter"):
		if float(f.duree) < 0.4 or float(f.distance) < SUR_PLACE:
			return 0
		var b := 15.0 + 10.0 * minf(f.duree, 4.0) + 30.0 * mini(tour, 6)
		return roundi(b * (0.08 if str(f.nom) in deja else 1.0) / 5.0) * 5
	var dur := 260.0 * n + 90.0 * maxi(n - 1, 0) + 70.0 * tour + 8.0 * tour * tour
	if n > 0 and tour > 0:
		dur *= 1.15
	if f.get("grab", ""):
		dur += 90.0
	var haut := clampf(f.hauteur, 0.0, 10.0)
	var p := dur * (0.85 + 0.05 * haut) + 12.0 * maxf(haut - 0.8, 0.0)
	p *= 0.45 + 0.55 * clampf(f.proprete, 0.0, 1.0)
	if str(f.get("nom", nom(f))) in deja:
		p *= 0.08
	return roundi(p / 5.0) * 5
