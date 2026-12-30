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
sans les traces. Quelques centimètres sur piste damée, 0,5 m au plus hors piste,
jusqu'à 1,2 m sur les crêtes rocheuses (pente de plus de 40 degrés, loin des
pistes et des bâtiments). Le relief réel ne bouge pas.

`world.snow.rock_at(x, z)` : roche nue sous les skis, 0 à 1. Le shader dessine la
roche avec le même calcul : on ne racle que sur ce que l'on voit. Jamais sur piste.

Le jeu et le shader calculent chacun la même surface : tout changement de
`relief_at`, `rock_at`, `_normal` ou `hollow_at` se fait des deux côtés
(`snow_relief.gdshaderinc`, `terrain.gdshader`). `tests/v3_neige.tscn` compare les
deux dans les six stations (affichage requis).

Les bosses suivent les pistes que le pipeline laisse hors du damage : `groomed` à
faux, ou itinéraire. Leur passage reste enneigé, même raide. À un croisement, la
piste damée l'emporte.

## Creuser : `world.snow.carve(p, right, edge, sink, board)`

Un appel par image au contact du sol. `edge` : prise de carre, de -1 (gauche) à
1 (droite). `sink` : enfoncement en m. La largeur vient du dérapage réel.
Repasser au même endroit ne creuse pas davantage : le dernier passage remplace.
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

`snow_detail` règle le terrain et les traces, `particles` les flocons et les gerbes.
Les trois cartes de traces couvrent 28, 112 et 460 m autour du joueur.

| Niveau | Terrain | Traces (28 / 112 / 460 m) | Flocons | Gerbes | Arbres lointains |
|---|---|---|---|---|---|
| 0 | premier niveau large, sans grain | 1024 / 1024 / 768 | 35 % | 30 % | aucun |
| 1 | grain réduit | 1536 / 1024 / 1024 | 60 % | 60 % | 130 x 130 |
| 2 | complet | 2048 / 2048 / 1536 | 100 % | 100 % | 200 x 200 |
| 3 | complet, plus loin | 3072 / 2048 / 2048 | 100 % | 100 % | 260 x 260 |

## Au-delà du bord

`horizon.gdshader` prolonge le relief depuis l'altitude exacte du bord, avec les
mêmes neige et roche ; `horizon_arbres.gdshader` y plante une forêt en volume.

`Save.settings.depth_of_field = false` coupe le flou du lointain.
