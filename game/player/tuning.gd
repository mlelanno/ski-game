class_name Tuning
extends RefCounted
## Tous les réglages de la glisse et de la caméra, au même endroit.
## Unités : mètres, secondes, radians. « g » = part du poids (1 g = 9,81 m/s²).
## Les tests (tests/glide_tests.tscn) disent si un réglage casse une promesse.

# ------------------------------------------------------------ pas de calcul
const STEP := 1.0 / 120.0        ## pas fixe : la même descente à 30 ou 144 images/s

# ------------------------------------------------------------ air (traînée / masse)
const AIR_STAND := 0.0050        ## debout : plafonne vers 65 km/h sur une bleue de 12°
const AIR_TUCK := 0.0034         ## en recherche de vitesse : vers 80 km/h sur la même pente
const WIND_FEEL := 0.65          ## 0 = vent sans effet, 1 = physique

# ------------------------------------------------------------ neige : [plume, damée, glace]
const GLIDE := [0.034, 0.024, 0.015]       ## frottement de glisse (g) : un ski farté glisse longtemps
const GRIP := [1.65, 2.00, 0.85]           ## accroche sur la carre avant de décrocher (g)
const SKID := [1.30, 1.35, 0.60]           ## accroche une fois en dérapage (g)
const BENCH := [0.62, 0.72, 0.36]          ## part du poids portée par la marche taillée en travers
const BRAKE := [0.95, 0.98, 0.62]          ## freinage en travers ou en chasse-neige (g)
const BITE := [8.0, 15.0, 9.0]             ## vivacité de la carre (1/s) : bas = ça surfe
const WET_GLIDE := 0.035         ## la neige mouillée colle : frottement ajouté (g)
const SINK := 0.75               ## part de la neige meuble enfoncée à l'arrêt
const PLUMB_SPEED := 7.0          ## en dessous (m/s), en travers de la pente, le corps se redresse à la verticale
const REST_SINK := 0.01          ## enfoncement montré à l'arrêt (m) : les skis restent visibles
const PLANE_SPEED := 9.0         ## vitesse (m/s) où les skis commencent à flotter
const POWDER_DRAG := 1.3         ## frein par mètre d'enfoncement, à l'arrêt
const POWDER_DRAG_V2 := 0.013    ## le même, selon le carré de la vitesse
const FLOAT_HZ := 1.0            ## rebond en poudreuse (battements par seconde)

# ------------------------------------------------------------ glace vive et eau
const SLICK := 0.42              ## accroche sur un lac gelé, par rapport à la glace de piste
const SLICK_GLIDE := 0.012       ## frottement sur un lac gelé (g)
const THIN_TIME := 0.9           ## secondes avant que la glace mince cède sous un skieur arrêté
const THIN_SPEED := 9.0          ## au-dessus (m/s), on passe avant qu'elle cède
const SKIM_SPEED := 7.0          ## au-dessus, l'élan franchit un filet d'eau
const SKIM_TIME := 0.25          ## secondes avant de tomber à l'eau, même lancé : 3,5 m à 50 km/h
const SKIM_DRAG := 0.02          ## frein de l'eau effleurée (x vitesse²)
const DUNK_DRAG := 9.0           ## frein du corps tombé à l'eau (m/s²)
const RESCUE_TIME := 1.4         ## secondes dans l'eau avant le retour sur la berge

# ------------------------------------------------------------ roche nue
const ROCK_GLIDE := 0.50         ## frottement des skis sur la roche (g)
const ROCK_GRIP := 0.40          ## accroche restante sur la roche
const ROCK_UPSET := 0.09         ## équilibre perdu par seconde et par m/s
const WALL_UPSET := 3.0          ## équilibre perdu par seconde sur une paroi (au-delà de 50° environ)
const WALL_STAND := 0.64         ## normal.y sous lequel on ne se relève pas dans la roche (50°)
const ROCK_DEATH := 60.0         ## mètres de chute dans les rochers avant la mort
const ROCK_STUCK := 10.0         ## m/s comptés au moins pour qui gît, coincé, en paroi : 6 s au plus

# ------------------------------------------------------------ virage
const RADIUS := 9.5             ## rayon de coupe minimal (m), carre à fond
const OVERTURN := 1.0            ## 1 = le ski demande juste ce que la neige sait tenir
const INSIST := Vector2(0.7, 2.2) ## touche à fond gardée : le dérapage naît, puis est entier (s)
const SKID_TURN := 0.60          ## pivotement ajouté aux skis en dérapage : ils passent en travers et freinent
const TURN_DRAG := 0.04          ## vitesse perdue en virage coupé, par m/s² d'appui latéral
const ICE_TURN := 1.0           ## sur la glace, les skis tournent plus vite qu'ils n'accrochent (g)
const EDGE_RATE := 4.6           ## passage de carre (1/s)
const STEER_CURVE := 1.25        ## progressivité du stick
const PIVOT := 2.3               ## pivotement à basse vitesse (rad/s)
const PIVOT_FADE := 6.5          ## vitesse (m/s) où le pivotement laisse place à la coupe
const TUCK_STEER := 0.10         ## braquage perdu en recherche de vitesse : on se redresse pour tourner
const REALIGN := 2.4             ## les skis reviennent dans l'axe de la course (1/s)

# ------------------------------------------------------------ jambes (suspension)
const LEG_SPRING := 130.0
const LEG_DAMP := 15.0
const LEG_MIN := -0.38           ## flexion maximale (m)
const LEG_MAX := 0.16            ## extension avant de décoller
const CHATTER := 9.0             ## vibrations sur neige dure (m/s²)

# ------------------------------------------------------------ saut, réception, chute
const JUMP := 2.4                ## impulsion simple (m/s)
const JUMP_CHARGE := 2.5         ## ajoutée quand la touche est gardée
const CHARGE_RATE := 1.8
const AIR_SPIN := 3.6            ## rotation en l'air sous un engin (rad/s)
const AIR_DRIFT := 0.8           ## petit saut subi : on oriente à peine les skis (rad/s)

# Figures (skier_air.gd)
const FIG_INERTIE := Vector2(24.0, 9.5)       ## autour des hanches, corps ouvert puis groupé (kg·m², skis compris)
const FIG_INERTIE_TOUR := Vector2(5.2, 2.8)   ## autour de la colonne, bras écartés puis serrés
const FIG_SALTO := Vector2(3.9, 5.3)          ## salto groupé (rad/s) sans puis avec toute l'impulsion : 1,6 à 1,2 s
const FIG_TOUR := Vector2(4.3, 5.2)           ## vrille serrée (rad/s), de même
const FIG_DESAXE := Vector2(0.87, 1.35)       ## partage de l'élan quand on lance les deux ensemble
const FIG_AXE := 0.44            ## axe d'un désaxé au-dessus de l'horizontale (rad), pour les rivaux
const FIG_ELAN := 0.22           ## après la lèvre, l'élan compte encore entièrement (s)
const FIG_TARD := 0.85           ## élan maximal d'une touche pressée seulement en vol
const FIG_PRISE := 14.0          ## le corps prend l'élan en 0,2 à 0,3 s
const FIG_GROUPE := 11.0         ## et se groupe ou s'ouvre aussi vite
const FIG_FRANC := 0.85          ## temps de vol au-delà duquel un saut est franc (s)
const FIG_AIR_SALTO := 0.9       ## air qu'il faut encore pour lancer un salto en vol (s)
const FIG_AIR_TOUR := 0.45       ## idem pour une vrille sur un petit saut
const FIG_AIDE := 0.33           ## correction d'assiette avant de toucher (rad, 19°)
const FIG_AIDE_TEMPS := 0.35     ## sur ce temps (s)
const FIG_PROPRE := 0.26         ## écart (rad) d'une réception propre
const FIG_MAIN := 0.62           ## au-delà, une main touche la neige
const FIG_PENCHE := 1.02         ## au-delà, on tombe
# Butters : en appui sur les spatules ou les talons après un petit saut.
const BUTTER_AIR := 1.25         ## saut voulu plus court que cela : W et S préparent un butter, pas un salto (s)
const BUTTER_TOUR := 3.4         ## pivot, direction à fond (rad/s) : un 360 en 2 s environ
const BUTTER_FROTTE := Vector2(0.3, 1.2)     ## freinage dans l'axe puis en travers (m/s²)
const BUTTER_ARRET := 0.6        ## plus lent que cela pendant une seconde, on repose les skis (m/s)
const BUTTER_CONTACT := 0.61     ## du pied à l'appui dans la neige (m)
const BUTTER_PIQUE := Vector2(0.24, 0.27)    ## inclinaison des skis, puis de la planche
const BUTTER_FLEX := Vector2(0.15, 0.17)     ## et leur flexion : voir skier.gdshader
const FIG_GRAB := 0.22           ## durée minimale d'un grab (s)
const HARD_LANDING := 7.0        ## choc (m/s) à partir duquel on vacille
const FALL_LANDING := 11.5       ## choc qui fait tomber quand on se pose mal
const FALL_LANDING_DROIT := 17.5 ## le même, bien droit sur ses skis
const LEG_LANDING := 8.0         ## bien droit, les jambes n'encaissent pas plus (m/s) : au-delà on vacillerait pour rien
const FALL_ANGLE := 1.25         ## travers (rad) qui fait tomber à la réception
const HIT_FALL := 5.5            ## choc contre un arbre ou un mur
const HIT_DEATH := 16.0          ## choc mortel (m/s, 58 km/h de face)
const DEATH_LANDING := 21.0      ## réception mortelle : une vingtaine de mètres de vide à plat
const DEATH_TIME := 2.5          ## secondes avant le retour au dernier endroit sûr
const SAFE_BACK := 3.0           ## on revient à un endroit quitté au moins ce temps avant l'accident (s)
const FALL_TIME := 2.2           ## chute et relevé
const RISE_TIME := 0.95          ## dont le relevé
const FALL_LOSE := 10.0          ## choc (m/s) au-delà duquel les fixations s'ouvrent
const HIT_PERSON := 3.0          ## vitesse (m/s) à partir de laquelle on renverse quelqu'un
const FALL_SLIDE := 0.80         ## frottement du corps dans la neige (g)

# ------------------------------------------------------------ poussée, peaux
const PUSH_END := Vector2(9.2, 11.2)   ## le patineur n'ajoute plus rien entre ces vitesses (33 à 40 km/h)
const PUSH_FORCE := 2.2          ## accélération au départ (m/s²) ; ensuite c'est la puissance qui borne
const PUSH_POWER := 9.0          ## puissance par kilo (W/kg)
const PUSH_BOARD := 4.2          ## la même en poussant d'un pied, à snowboard
const PUSH_STEEP := 1.7          ## la même face à une vraie montée, en escalier
const PUSH := 0.6
const WALK_SPEED := 1.7          ## à pied (m/s)
const WALK_RUN := 4.2
const WALK_HOLD := Vector2(0.62, 0.72) ## normal.y où les chaussures lâchent (52°) puis tiennent (44°)
const WALK_RADIUS := 0.29        ## plus mince que skis aux pieds : on monte un escalier marche après marche
const WALK_STEP := 0.35          ## marche ou rebord descendu sans tomber (m)
const SKIN_SPEED := 5.2
const SKIN_HOLD := Vector2(0.72, 0.82) ## normal.y où les peaux lâchent (44°) puis tiennent tout à fait (35°)

# ------------------------------------------------------------ caméra
const CAM_VIEWS := [[4.3, 1.7], [5.6, 2.3], [15.0, 7.5]]   ## [recul, hauteur] des trois vues
const CAM_SPEED_BACK := 3.2      ## recul ajouté à grande vitesse, en mètres
const CAM_FAST := Vector2(11, 34) ## m/s : la caméra reste proche avant, recule et s'ouvre ensuite
const CAM_FOV := 56.0
const CAM_FOV_FAST := 80.0       ## champ à 35 m/s
const CAM_KEEP := 18.0           ## écart maximal, en degrés, entre le skieur et le centre de l'image
const CAM_LEAD := 0.24           ## secondes de virage anticipées : au-delà, on ne voit plus les skis tourner
const CAM_REAR := Vector2(1.2, 2.5) ## m/s : sous x on regarde devant les skis, au-dessus de y on suit la marche arrière
const CAM_SWING := 2.8           ## vitesse maximale du tour de la caméra (rad/s)
const CAM_SLOPE := 0.55          ## part de la pente suivie par le regard
const CAM_CLIFF := 1.5           ## en paroi, hauteur maximale au-dessus du skieur, en part du recul
const CAM_ROLL := 0.10           ## inclinaison avec le skieur
const CAM_SHAKE := 1.0           ## force générale des secousses (le réglage du joueur s'y ajoute)
const LENS := 1.0                ## neige et givre sur l'objectif en tempête, 0 = jamais
const RUMBLE := 0.7              ## vibrations de la manette, 0 = aucune


## Valeur d'un trio [plume, damée, glace] selon la dureté de la neige (0..1).
static func by_hardness(trio: Array, h: float) -> float:
	if h < 0.5:
		return lerpf(trio[0], trio[1], smoothstep(0.10, 0.45, h))
	return lerpf(trio[1], trio[2], smoothstep(0.62, 0.95, h))

## Longer un mur ou un tronc touché doucement.
const GRAZE_TURN := 0.12         ## choc rasant : redressement des skis à chaque contact, rad
const SKIRT_SPEED := 3.0        ## au-dessus (m/s), simple rebond
const SKIRT_PACE := 1.4         ## allure le long du mur
const SKIRT_TURN := 5.0         ## déviation des spatules, rad/s
const SKIRT_HOLD := 60          ## durée de l'aide après un contact, en pas de 1/120 s
const SKIRT_KEEP := 600         ## pas pendant lesquels on garde le même sens
