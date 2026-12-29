# Neige, terrain et météo : contrat

Longueurs en mètres, x = est, z = sud. Code : `game/world/snow_field.gd`,
`tracks.gd`, `terrain.gd`, `sky.gd`, `snow_air.gd`.

## Lire la neige : `world.snow.sample(x, z)`

L'objet rendu est réutilisé à chaque appel : lire ses champs tout de suite.

| Champ | Plage | Sens |
|---|---|---|
| `depth` | 0 à 1,2 m | neige meuble sous le ski |
| `hardness` | 0 à 1 | 0 plume, 0,3 tassée, 0,55 damée, 0,8 croûte, 1 glace |
| `wet` | 0 à 1 | 0 froide et sèche, 0,5 printemps, 1 soupe |
| `support` | 0 à 1 | portance : 0 on s'enfonce, 1 on reste dessus |
| `packed` | 0 à 1 | tassement par les passages précédents |
| `type` | `SnowField.Type` | POUDREUSE, DAMEE, CROUTE, GLACE, PRINTEMPS, LOURDE |
| `piste` | booléen | dans l'emprise d'une piste |
| `sink()` | m | enfoncement naturel, sans élan |

`world.snow.relief_at(x, z)` : hauteur visible au-dessus de `station.height_at()`,
sans les traces. Quelques centimètres sur piste damée, 0,5 m au plus ailleurs.
Le relief réel ne bouge pas.

Les bosses suivent le champ `damee` d'une piste. S'il manque, seuls les
itinéraires en ont. À un croisement, la piste damée l'emporte.

## Creuser : `world.snow.carve(p, right, edge, sink, board)`

Un appel par image au contact du sol. `edge` : prise de carre, de -1 (gauche) à
1 (droite). `sink` : enfoncement en m. La largeur vient du dérapage réel.
`world.snow.tracks.cut()` coupe la trace (saut, téléportation) sans rien effacer.

Pour la carte : `world.snow.tracks.lines()` rend les tracés de la partie, du plus
ancien au plus récent (`Array[PackedVector2Array]`, un point tous les 3 m
environ). Lecture seule. Les traces durent toute la partie, station par station ;
elles ne sont pas écrites dans la sauvegarde.

## Météo : `world.sky`

Sept temps, dans l'ordre de `WEATHER_NAMES`. `wind_at(pos)` : vent local (m/s).
`visibility()` : portée du regard (m). `snow_rate()` : cm par heure de jeu.
`fresh_cm`, `temperature` (°C).

Variables communes des shaders : `wind` (x, z en m/s, rafale 0 à 1), `snow_cover`,
`snow_air`, `night_glow` (0 à 1), écrites par `sky.gd` ; `snow_total` (m tombés
depuis le début), écrite par `snow_field.gd`.

## Qualité

| Niveau | Terrain | Traces (près / large) | Flocons | En plus |
|---|---|---|---|---|
| 0 | premier niveau large, sans grain | 512 / 768 | 35 % | |
| 1 | grain réduit | 1024 / 768 | 60 % | |
| 2 | complet | 1024 / 1536 | 100 % | |
| 3 | complet, plus loin | 1024 / 1536 | 100 % | occlusion, léger flou du lointain |

`Save.settings.depth_of_field = false` coupe le flou du lointain.
