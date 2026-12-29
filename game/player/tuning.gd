class_name Tuning
extends RefCounted
## Tous les réglages de la glisse et de la caméra, au même endroit.
## Unités : mètres, secondes, radians. « g » = part du poids (1 g = 9,81 m/s²).
## Les tests (tests/glide_tests.tscn) disent si un réglage casse une promesse.

# ------------------------------------------------------------ pas de calcul
const STEP := 1.0 / 120.0        ## pas fixe : la même descente à 30 ou 144 images/s

# ------------------------------------------------------------ air (traînée / masse)
const AIR_STAND := 0.0058        ## debout : plafonne vers 60 km/h sur une bleue de 12°
const AIR_TUCK := 0.0030         ## en recherche de vitesse
const WIND_FEEL := 0.65          ## 0 = vent sans effet, 1 = physique

# ------------------------------------------------------------ neige : [plume, damée, glace]
const GLIDE := [0.045, 0.042, 0.022]       ## frottement de glisse (g)
const GRIP := [0.84, 1.14, 0.44]           ## accroche sur la carre avant de décrocher (g)
const SKID := [0.72, 0.74, 0.34]           ## accroche une fois en dérapage (g)
const BENCH := [0.62, 0.72, 0.36]          ## part du poids portée par la marche taillée en travers
const BRAKE := [0.95, 0.98, 0.62]          ## freinage en travers ou en chasse-neige (g)
const BITE := [4.5, 13.0, 7.0]             ## vivacité de la carre (1/s) : bas = ça surfe
const WET_GLIDE := 0.035         ## la neige mouillée colle : frottement ajouté (g)
const SINK := 0.75               ## part de la neige meuble enfoncée à l'arrêt
const PLUMB_SPEED := 7.0          ## en dessous (m/s), en travers de la pente, le corps se redresse à la verticale
const REST_SINK := 0.01          ## enfoncement montré à l'arrêt (m) : les skis restent visibles
const PLANE_SPEED := 9.0         ## vitesse (m/s) où les skis commencent à flotter
const POWDER_DRAG := 2.0         ## frein par mètre d'enfoncement, à l'arrêt
const POWDER_DRAG_V2 := 0.013    ## le même, selon le carré de la vitesse
const FLOAT_HZ := 1.0            ## rebond en poudreuse (battements par seconde)

# ------------------------------------------------------------ glace vive et eau
const SLICK := 0.42              ## accroche sur un lac gelé, par rapport à la glace de piste
const SLICK_GLIDE := 0.012       ## frottement sur un lac gelé (g)
const THIN_TIME := 0.9           ## secondes avant que la glace mince cède sous un skieur arrêté
const THIN_SPEED := 9.0          ## au-dessus (m/s), on passe avant qu'elle cède
const SKIM_SPEED := 7.0          ## au-dessus, les skis effleurent l'eau sans couler
const SKIM_DRAG := 0.011         ## frein de l'eau effleurée (x vitesse²)
const WADE_DRAG := 5.0           ## frein par mètre de fond quand on patauge
const DEEP := 0.85               ## au-delà de cette profondeur, retour sur la berge
const RESCUE_TIME := 1.1

# ------------------------------------------------------------ virage
const RADIUS := 9.5             ## rayon de coupe minimal (m), carre à fond
const OVERTURN := 1.10           ## au-delà de 1, la carre à fond décroche un peu : doser paie
const ICE_TURN := 0.66           ## sur la glace, les skis tournent plus vite qu'ils n'accrochent (g)
const EDGE_RATE := 4.6           ## passage de carre (1/s)
const STEER_CURVE := 1.35        ## progressivité du stick
const PIVOT := 2.3               ## pivotement à basse vitesse (rad/s)
const PIVOT_FADE := 6.5          ## vitesse (m/s) où le pivotement laisse place à la coupe
const TUCK_STEER := 0.40         ## braquage perdu en recherche de vitesse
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
const AIR_SPIN := 3.6            ## rotation en l'air (rad/s)
const HARD_LANDING := 7.0        ## choc (m/s) à partir duquel on vacille
const FALL_LANDING := 11.5       ## choc qui fait tomber
const FALL_ANGLE := 1.25         ## travers (rad) qui fait tomber à la réception
const HIT_FALL := 5.5            ## choc contre un arbre ou un mur
const FALL_TIME := 1.7           ## chute et relevé
const RISE_TIME := 0.75          ## dont le relevé
const FALL_SLIDE := 0.80         ## frottement du corps dans la neige (g)

# ------------------------------------------------------------ poussée, peaux
const PUSH_SPEED := 5.0          ## vitesse atteinte aux bâtons sur le plat
const PUSH_STEEP := 1.7          ## la même face à une vraie montée, en escalier
const PUSH := 1.9
const SKIN_SPEED := 5.2

# ------------------------------------------------------------ caméra
const CAM_VIEWS := [[4.3, 1.7], [5.6, 2.3], [15.0, 7.5]]   ## [recul, hauteur] des trois vues
const CAM_SPEED_BACK := 3.2      ## recul ajouté à grande vitesse, en mètres
const CAM_FAST := Vector2(11, 34) ## m/s : la caméra reste proche avant, recule et s'ouvre ensuite
const CAM_FOV := 56.0
const CAM_FOV_FAST := 80.0       ## champ à 35 m/s
const CAM_KEEP := 18.0           ## écart maximal, en degrés, entre le skieur et le centre de l'image
const CAM_LEAD := 0.38           ## secondes de virage anticipées
const CAM_SLOPE := 0.55          ## part de la pente suivie par le regard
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
