class_name Graphics
extends RefCounted
## Réglages graphiques. La qualité générale fixe toutes les lignes ; le joueur peut ensuite changer
## chacune d'elles, gardée dans Save.settings.graphics. Les systèmes du monde reçoivent `values()`
## par `apply_graphics(g)` et ne lisent jamais Save eux-mêmes.

## Ne dépend pas de la qualité générale.
const COMMON := {
	"fps_limit": 0,             ## images par seconde, 0 = sans limite
	"vsync": 1,                 ## 0 non, 1 oui
	"motion_blur": 0.25,        ## 0..1, 0 = aucun
	"brightness": 1.0,
	"frequentation": 2,         ## gens dans la station : 0 personne, 1 peu, 2 normal, 3 beaucoup
}
## Légère, Moyenne, Haute, Ultra.
const PRESETS := {
	"render_scale": [0.8, 1.0, 1.0, 1.0],
	"antialiasing": [1, 3, 3, 3],       ## 0 aucun, 1 SMAA, 3 MSAA 4x, 4 TAA
	"shadows": [0, 1, 2, 3],            ## 0 = simples, 3 = très fines
	"shadow_distance": [180.0, 320.0, 480.0, 700.0],
	"ambient_occlusion": [0, 1, 2, 3],  ## 0 aucune
	"volumetric": [0, 1, 2, 2],         ## rayons et brume éclairée, 0 aucun
	"reflections": [0, 1, 2, 2],        ## 0 ciel, 1 écran, 2 plan d'eau
	"snow_detail": [0, 1, 2, 3],        ## finesse du terrain et des traces
	"vegetation": [0, 1, 2, 3],         ## densité des sous-bois
	"view_distance": [0, 1, 2, 3],      ## distance des modèles détaillés
	"particles": [0, 1, 2, 2],          ## 2 = tout
	"bloom": [false, true, true, true],
}
## Appliqués par l'interface à la fenêtre, même sans station chargée.
const WINDOW := ["fps_limit", "vsync", "render_scale", "antialiasing"]


static func values() -> Dictionary:
	var g := COMMON.duplicate()
	var q := clampi(int(Save.settings.quality), 0, 3)
	for key: String in PRESETS:
		g[key] = PRESETS[key][q]
	var own: Dictionary = Save.settings.graphics
	for key: String in own:
		if g.has(key):
			g[key] = type_convert(own[key], typeof(g[key]))   # le JSON ne connaît que les réels
	if g.antialiasing == 2:
		g.antialiasing = 3   # MSAA 2x retiré : il hachait la neige de lignes grises
	g.particles = mini(g.particles, 2)                       # ancien niveau 3, identique au 2
	return g


## Change une ligne. Revenir à la valeur de la qualité générale retire l'exception.
static func put(key: String, value: Variant) -> void:
	var own: Dictionary = Save.settings.graphics
	own.erase(key)
	var usual: Variant = values().get(key)
	var same: bool = is_equal_approx(usual, value) if usual is float else usual == value
	if not same:
		own[key] = value


## La qualité générale efface les choix faits ligne par ligne, sauf ceux de COMMON.
static func preset(q: int) -> void:
	Save.settings.quality = clampi(q, 0, 3)
	for key: String in PRESETS:
		(Save.settings.graphics as Dictionary).erase(key)


## Vrai si une ligne au moins s'écarte de la qualité générale.
static func customized() -> bool:
	return PRESETS.keys().any(func(key: String) -> bool: return Save.settings.graphics.has(key))


## Images par seconde, synchro, échelle et anticrénelage. `pace` faux : tests, dont la mesure reste libre.
static func apply_window(view: Viewport, pace := true) -> void:
	var g := values()
	var aa: int = g.antialiasing
	view.scaling_3d_scale = clampf(g.render_scale, 0.5, 1.5)
	view.msaa_3d = Viewport.MSAA_4X if aa == 3 else Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if aa == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	view.use_taa = aa == 4
	if not pace:
		return
	Engine.max_fps = maxi(g.fps_limit, 0)
	var sync := DisplayServer.VSYNC_DISABLED if g.vsync == 0 else DisplayServer.VSYNC_ENABLED
	if DisplayServer.window_get_vsync_mode() != sync:
		DisplayServer.window_set_vsync_mode(sync)
