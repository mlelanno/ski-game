class_name Graphics
extends RefCounted
## Réglages graphiques. La qualité générale fixe toutes les lignes ; le joueur peut ensuite changer
## chacune d'elles, gardée dans Save.settings.graphics. Les systèmes du monde reçoivent `values()`
## par `apply_graphics(g)` et ne lisent jamais Save eux-mêmes.

## Ne dépend pas de la qualité générale.
const COMMON := {
	"fps_limit": 0,             ## images par seconde, 0 = sans limite
	"vsync": 1,                 ## 0 non, 1 oui, 2 rapide (mailbox)
	"motion_blur": 0.25,        ## 0..1, 0 = aucun
	"brightness": 1.0,
}
## Légère, Moyenne, Haute, Ultra.
const PRESETS := {
	"render_scale": [0.8, 1.0, 1.0, 1.0],
	"antialiasing": [1, 2, 3, 3],       ## 0 aucun, 1 SMAA, 2 MSAA 2x, 3 MSAA 4x, 4 TAA
	"shadows": [0, 1, 2, 3],            ## 0 = simples, 3 = très fines
	"shadow_distance": [180.0, 320.0, 480.0, 700.0],
	"ambient_occlusion": [0, 1, 2, 3],  ## 0 aucune
	"volumetric": [0, 1, 2, 2],         ## rayons et brume éclairée, 0 aucun
	"reflections": [0, 1, 2, 2],        ## 0 ciel, 1 écran, 2 plan d'eau
	"snow_detail": [0, 1, 2, 3],        ## finesse du terrain et des traces
	"vegetation": [0, 1, 2, 3],         ## densité des sous-bois
	"view_distance": [0, 1, 2, 3],      ## distance des modèles détaillés
	"particles": [0, 1, 2, 3],
	"bloom": [false, true, true, true],
}


static func values() -> Dictionary:
	var g := COMMON.duplicate()
	var q := clampi(int(Save.settings.quality), 0, 3)
	for key: String in PRESETS:
		g[key] = PRESETS[key][q]
	var own: Dictionary = Save.settings.graphics
	for key: String in own:
		if g.has(key):
			g[key] = type_convert(own[key], typeof(g[key]))   # le JSON ne connaît que les réels
	return g


## Change une ligne. Revenir à la valeur de la qualité générale retire l'exception.
static func put(key: String, value: Variant) -> void:
	var own: Dictionary = Save.settings.graphics
	own.erase(key)
	if values().get(key) != value:
		own[key] = value


## La qualité générale efface les choix faits ligne par ligne, sauf ceux de COMMON.
static func preset(q: int) -> void:
	Save.settings.quality = clampi(q, 0, 3)
	for key: String in PRESETS:
		(Save.settings.graphics as Dictionary).erase(key)
