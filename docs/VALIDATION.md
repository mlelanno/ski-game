# Validation des données

Fichier généré par `python -m pipeline.validate`. Rien n'est étiré : exagération 1,0 partout.
Une alerte signale un écart au-delà du seuil ; elle est expliquée, pas masquée.

## Écarts mesurés

« Sol joué » : surface lissée que le jeu calcule entre les points de la grille, comparée au relief source sur l'axe des pistes.

Remontées : les écarts de 3 à 6 m sont la seconde voie des funiculaires et télécabines à double voie, dont le jeu garde une seule.

| Station | Tronçons de piste OSM repris | Km | Écart horizontal max | Remontées OSM reprises | Écart horizontal max | Grille : écart p95 / max | Sol joué : médiane / p95 / max | Sommets OSM : écart médian (nombre) |
|---|---|---|---|---|---|---|---|---|
| Tignes Val d'Isère | 430/430 | 249.6 | 0.45 m | 84/84 | 5.82 m | 0.07 / 0.75 m | 0.03 / 0.21 / 2.20 m | -1.0 m (59) |
| Zermatt | 381/381 | 218.1 | 0.43 m | 59/59 | 4.15 m | 0.07 / 0.57 m | 0.03 / 0.19 / 1.05 m | -1.7 m (62) |
| Jackson Hole | 200/200 | 114.8 | 0.43 m | 17/17 | 0.08 m | 0.06 / 0.50 m | 0.02 / 0.15 / 1.35 m | -0.1 m (7) |
| Poiana Brașov | 41/41 | 18.4 | 0.42 m | 8/8 | 0.06 m | 0.01 / 0.03 m | 0.01 / 0.04 / 0.09 m | -6.0 m (7) |
| Niseko | 193/193 | 74.5 | 0.42 m | 33/33 | 0.46 m | 0.05 / 0.50 m | 0.02 / 0.11 / 0.88 m | -0.2 m (2) |
| Le Markstein | 31/31 | 10.3 | 0.41 m | 9/9 | 0.07 m | 0.03 / 0.13 m | 0.01 / 0.06 / 0.22 m | -0.2 m (5) |
| Chamonix | 81/81 | 45.3 | 0.42 m | 22/24 | 0.10 m | 0.03 / 0.24 m | 0.03 / 0.18 / 0.69 m | -0.8 m (20) |
| Val Thorens | 387/387 | 175.5 | 0.45 m | 47/53 | 0.48 m | 0.07 / 0.50 m | 0.02 / 0.16 / 28.65 m | -0.8 m (18) |
| Alpe d'Huez | 325/325 | 138.2 | 0.43 m | 53/61 | 0.84 m | 0.02 / 1.02 m | 0.02 / 0.17 / 1.20 m | -0.8 m (11) |
| La Bresse | 80/80 | 28.3 | 0.42 m | 20/20 | 0.08 m | 0.05 / 0.31 m | 0.01 / 0.08 / 0.47 m | +0.3 m (4) |
| Kitzbühel | 172/172 | 104.0 | 0.43 m | 26/30 | 0.41 m | 0.08 / 0.37 m | 0.02 / 0.16 / 1.06 m | -0.8 m (6) |
| Val Gardena | 192/192 | 98.0 | 0.43 m | 50/56 | 0.21 m | 0.05 / 0.32 m | 0.02 / 0.12 / 0.66 m | -1.5 m (82) |
| Wengen | 167/167 | 95.5 | 0.43 m | 25/25 | 0.08 m | 0.07 / 0.42 m | 0.03 / 0.19 / 0.98 m | -0.4 m (16) |
| Grand Tourmalet | 89/89 | 67.5 | 0.43 m | 29/29 | 0.60 m | 0.07 / 0.41 m | 0.03 / 0.20 / 1.06 m | -1.6 m (29) |
| Åre | 178/178 | 92.6 | 0.44 m | 30/32 | 3.79 m | 0.02 / 0.61 m | 0.02 / 0.11 / 1.09 m | +4.9 m (3) |
| Hemsedal | 104/104 | 49.9 | 0.34 m | 23/23 | 0.16 m | 0.07 / 0.72 m | 0.02 / 0.11 / 0.69 m | -0.8 m (2) |
| Glencoe | 46/46 | 23.5 | 0.41 m | 9/9 | 0.06 m | 0.01 / 0.55 m | 0.01 / 0.07 / 0.64 m | -5.8 m (2) |
| Sierra Nevada | 168/168 | 107.6 | 0.43 m | 24/24 | 1.86 m | 0.07 / 0.83 m | 0.02 / 0.13 / 0.63 m | -2.0 m (14) |
| Gudauri | 48/48 | 40.6 | 0.42 m | 16/16 | 0.06 m | 0.01 / 0.02 m | 0.01 / 0.03 / 0.20 m | -8.9 m (9) |
| Afriski | 1/1 | 0.9 | 0.38 m | 2/2 | 1.29 m | 0.01 / 0.01 m | 0.00 / 0.01 / 0.01 m | +0.0 m (0) |
| Whistler | 734/734 | 337.9 | 0.45 m | 36/36 | 2.22 m | 0.01 / 1.05 m | 0.01 / 0.05 / 1.04 m | -9.4 m (5) |
| Tremblant | 168/168 | 86.0 | 0.44 m | 17/17 | 0.08 m | 0.03 / 0.44 m | 0.01 / 0.06 / 0.57 m | -1.2 m (3) |
| Aspen | 339/339 | 165.6 | 0.43 m | 15/16 | 0.07 m | 0.05 / 0.50 m | 0.02 / 0.16 / 0.72 m | +3.1 m (6) |
| Valle Nevado | 300/300 | 184.4 | 0.40 m | 51/51 | 1.08 m | 0.01 / 0.11 m | 0.01 / 0.02 / 0.12 m | +6.7 m (6) |
| Catedral | 103/103 | 62.3 | 0.41 m | 33/33 | 0.34 m | 0.01 / 1.02 m | 0.01 / 0.03 / 1.02 m | +16.7 m (5) |
| Hakuba | 84/84 | 56.8 | 0.41 m | 39/40 | 0.57 m | 0.08 / 0.46 m | 0.02 / 0.20 / 0.59 m | +0.7 m (2) |
| Yongpyong | 43/43 | 26.2 | 0.41 m | 12/15 | 0.68 m | 0.01 / 0.05 m | 0.01 / 0.05 / 0.12 m | -11.5 m (1) |
| Shymbulak | 23/23 | 11.7 | 0.42 m | 11/11 | 1.08 m | 0.01 / 0.19 m | 0.01 / 0.03 / 0.21 m | -5.8 m (12) |
| Cardrona | 77/77 | 40.5 | 0.41 m | 9/10 | 0.10 m | 0.01 / 0.04 m | 0.01 / 0.02 / 0.06 m | -5.6 m (1) |
| Thredbo | 102/102 | 54.4 | 0.42 m | 15/15 | 0.25 m | 0.02 / 0.32 m | 0.01 / 0.06 / 0.35 m | -3.2 m (1) |

## Ce qu'OSM ne dit pas

| Station | Pistes | Sans nom | dont nom local seul | Sans difficulté | Damage inconnu | Largeur : surface / balise / estimée | Pylônes : relevés / partiels / estimés | Remontées coupées au bord |
|---|---|---|---|---|---|---|---|---|
| Tignes Val d'Isère | 301 | 104 | 0 | 7 | 229 | 83 / 0 / 218 | 54 / 0 / 11 | 0 |
| Zermatt | 239 | 93 | 0 | 0 | 162 | 57 / 0 / 182 | 40 / 2 / 4 | 1 |
| Jackson Hole | 179 | 34 | 0 | 0 | 131 | 0 / 0 / 179 | 14 / 0 / 0 | 0 |
| Poiana Brașov | 24 | 13 | 0 | 1 | 24 | 0 / 0 / 24 | 5 / 0 / 3 | 0 |
| Niseko | 168 | 74 | 0 | 1 | 143 | 21 / 0 / 147 | 30 / 1 / 0 | 0 |
| Le Markstein | 20 | 5 | 0 | 5 | 6 | 0 / 0 / 20 | 8 / 0 / 0 | 0 |
| Chamonix | 46 | 1 | 0 | 0 | 6 | 8 / 0 / 38 | 16 / 0 / 4 | 0 |
| Val Thorens | 271 | 137 | 0 | 3 | 249 | 195 / 0 / 76 | 31 / 0 / 4 | 0 |
| Alpe d'Huez | 197 | 83 | 0 | 21 | 164 | 66 / 0 / 131 | 36 / 0 / 8 | 0 |
| La Bresse | 64 | 22 | 0 | 23 | 27 | 0 / 0 / 64 | 17 / 0 / 1 | 0 |
| Kitzbühel | 92 | 21 | 0 | 1 | 11 | 51 / 0 / 41 | 15 / 1 / 3 | 0 |
| Val Gardena | 153 | 41 | 0 | 1 | 38 | 32 / 1 / 120 | 33 / 0 / 8 | 0 |
| Wengen | 108 | 56 | 0 | 0 | 53 | 90 / 0 / 18 | 14 / 0 / 6 | 0 |
| Grand Tourmalet | 67 | 11 | 0 | 0 | 32 | 0 / 0 / 67 | 25 / 0 / 1 | 0 |
| Åre | 125 | 57 | 0 | 14 | 95 | 20 / 6 / 99 | 7 / 4 / 16 | 0 |
| Hemsedal | 94 | 38 | 0 | 0 | 80 | 79 / 0 / 15 | 14 / 0 / 3 | 0 |
| Glencoe | 36 | 10 | 0 | 2 | 26 | 1 / 0 / 35 | 3 / 0 / 5 | 0 |
| Sierra Nevada | 136 | 3 | 0 | 0 | 135 | 0 / 0 / 136 | 19 / 0 / 0 | 0 |
| Gudauri | 34 | 9 | 0 | 2 | 9 | 1 / 0 / 33 | 7 / 3 / 4 | 0 |
| Afriski | 1 | 0 | 0 | 0 | 1 | 0 / 0 / 1 | 1 / 0 / 1 | 0 |
| Whistler | 622 | 111 | 0 | 12 | 342 | 129 / 0 / 493 | 25 / 0 / 2 | 0 |
| Tremblant | 151 | 32 | 0 | 5 | 64 | 2 / 0 / 149 | 12 / 0 / 1 | 0 |
| Aspen | 282 | 2 | 0 | 0 | 110 | 5 / 0 / 277 | 12 / 0 / 2 | 0 |
| Valle Nevado | 267 | 170 | 0 | 0 | 98 | 0 / 0 / 267 | 28 / 1 / 14 | 0 |
| Catedral | 99 | 47 | 0 | 14 | 83 | 6 / 0 / 93 | 26 / 0 / 2 | 0 |
| Hakuba | 84 | 78 | 31 | 0 | 83 | 0 / 0 / 84 | 39 / 0 / 0 | 0 |
| Yongpyong | 43 | 14 | 2 | 5 | 43 | 0 / 0 / 43 | 11 / 0 / 1 | 0 |
| Shymbulak | 16 | 2 | 0 | 1 | 8 | 5 / 0 / 11 | 5 / 0 / 2 | 0 |
| Cardrona | 72 | 7 | 0 | 1 | 64 | 0 / 0 / 72 | 7 / 0 / 1 | 0 |
| Thredbo | 84 | 11 | 0 | 1 | 34 | 8 / 0 / 76 | 9 / 0 / 2 | 0 |

## Pistes et remontées écartées

Fermées définitivement, démontées ou pas encore construites selon les balises ou le nom dans OSM. Longueur à plat dans la zone.
Une fermeture qu'OSM n'indique pas ne peut pas être vue ici.

### Tignes Val d'Isère

- Remontée Panoramic, 268 m ([OSM 47420189](https://www.openstreetmap.org/way/47420189)) : disused=yes
- Remontée Rosolin II, 943 m ([OSM 1390571591](https://www.openstreetmap.org/way/1390571591)) : removed=yes
- Remontée Rosolin I, 944 m ([OSM 1390571592](https://www.openstreetmap.org/way/1390571592)) : removed=yes
- Remontée Champagny, 958 m ([OSM 1390573923](https://www.openstreetmap.org/way/1390573923)) : removed=yes

### Zermatt

- Piste Stockhorn, 236 m ([OSM 54880045](https://www.openstreetmap.org/way/54880045)) : abandoned=yes
- Piste Grenzpiste (stillgelegt), 1114 m ([OSM 1305881375](https://www.openstreetmap.org/way/1305881375)) : nom « Grenzpiste (stillgelegt) »
- Piste sans nom, 106 m ([OSM 1396690337](https://www.openstreetmap.org/way/1396690337)) : abandoned=yes
- Piste sans nom, 22 m ([OSM 1396690338](https://www.openstreetmap.org/way/1396690338)) : abandoned=yes
- Piste sans nom, 33 m ([OSM 1396697208](https://www.openstreetmap.org/way/1396697208)) : abandoned=yes
- Piste sans nom, 32 m ([OSM 1396697209](https://www.openstreetmap.org/way/1396697209)) : abandoned=yes
- Remontée Triftji (stillgelegt), 1430 m ([OSM 148112999](https://www.openstreetmap.org/way/148112999)) : abandoned=yes
- Remontée Testa, 1248 m ([OSM 161430202](https://www.openstreetmap.org/way/161430202)) : disused=yes, abandoned=yes
- Remontée Grenzlift (stillgelegt), 1268 m ([OSM 1396690336](https://www.openstreetmap.org/way/1396690336)) : abandoned=yes
- Remontée Breitboden - Rosenritz, 1405 m ([OSM 1418030825](https://www.openstreetmap.org/way/1418030825)) : planned=yes, construction=yes

### Jackson Hole

Aucune.

### Poiana Brașov

- Remontée Kanzel, 273 m ([OSM 151628776](https://www.openstreetmap.org/way/151628776)) : disused=yes
- Remontée Subteleferic, 451 m ([OSM 244807624](https://www.openstreetmap.org/way/244807624)) : disused=yes
- Remontée Slalom, 259 m ([OSM 1410891732](https://www.openstreetmap.org/way/1410891732)) : abandoned=yes

### Niseko

- Remontée sans nom, 790 m ([OSM 22650078](https://www.openstreetmap.org/way/22650078)) : abandoned=yes

### Le Markstein

Aucune.

### Chamonix

Aucune.

### Val Thorens

- Piste Triton, 553 m ([OSM 339992974](https://www.openstreetmap.org/way/339992974)) : piste:abandoned=yes
- Piste Néves, 785 m ([OSM 1210651921](https://www.openstreetmap.org/way/1210651921)) : disused=yes

### Alpe d'Huez

- Piste Piste injectée, 565 m ([OSM 1219735269](https://www.openstreetmap.org/way/1219735269)) : abandoned=yes

### La Bresse

Aucune.

### Kitzbühel

Aucune.

### Val Gardena

- Piste sans nom, 162 m ([OSM 1430453309](https://www.openstreetmap.org/way/1430453309)) : abandoned=yes
- Piste sans nom, 272 m ([OSM 1430453310](https://www.openstreetmap.org/way/1430453310)) : abandoned=yes

### Wengen

- Piste sans nom, 786 m ([OSM 372108313](https://www.openstreetmap.org/way/372108313)) : nom « (stillgelegt) Oh - God »
- Remontée Wixi - Fallboden, 1529 m ([OSM 1442024303](https://www.openstreetmap.org/way/1442024303)) : planned=yes

### Grand Tourmalet

- Piste Prés, 850 m ([OSM 205818106](https://www.openstreetmap.org/way/205818106)) : abandoned=yes
- Piste Coupe du Monde, 251 m ([OSM 221380160](https://www.openstreetmap.org/way/221380160)) : abandoned=yes
- Piste sans nom, 1277 m ([OSM 221380161](https://www.openstreetmap.org/way/221380161)) : abandoned=yes
- Piste Sources, 735 m ([OSM 225932229](https://www.openstreetmap.org/way/225932229)) : abandoned=yes
- Piste sans nom, 478 m ([OSM 225932249](https://www.openstreetmap.org/way/225932249)) : abandoned=yes
- Piste Pourteilh, 884 m ([OSM 226227632](https://www.openstreetmap.org/way/226227632)) : abandoned=yes
- Piste sans nom, 126 m ([OSM 237746261](https://www.openstreetmap.org/way/237746261)) : abandoned=yes
- Piste sans nom, 188 m ([OSM 251239682](https://www.openstreetmap.org/way/251239682)) : abandoned=yes
- Piste Caoubère, 1259 m ([OSM 1028398952](https://www.openstreetmap.org/way/1028398952)) : abandoned=yes
- Remontée Funicalaire de l'Ayré, 333 m ([OSM 201843189](https://www.openstreetmap.org/way/201843189)) : disused=yes, abandoned=yes
- Remontée Funicalaire de l'Ayré, 62 m ([OSM 201843190](https://www.openstreetmap.org/way/201843190)) : disused=yes, abandoned=yes
- Remontée Funicalaire de l'Ayré, 94 m ([OSM 201843191](https://www.openstreetmap.org/way/201843191)) : disused=yes, abandoned=yes
- Remontée Pène Blanque, 319 m ([OSM 225932223](https://www.openstreetmap.org/way/225932223)) : abandoned=yes
- Remontée Clairière, 451 m ([OSM 238278955](https://www.openstreetmap.org/way/238278955)) : abandoned=yes
- Remontée Funicalaire de l'Ayré, 39 m ([OSM 326835997](https://www.openstreetmap.org/way/326835997)) : disused=yes, abandoned=yes
- Remontée Funicalaire de l'Ayré, 32 m ([OSM 326835998](https://www.openstreetmap.org/way/326835998)) : disused=yes, abandoned=yes
- Remontée Funicalaire de l'Ayré, 561 m ([OSM 326835999](https://www.openstreetmap.org/way/326835999)) : disused=yes, abandoned=yes
- Remontée Funicalaire de l'Ayré, 218 m ([OSM 326836000](https://www.openstreetmap.org/way/326836000)) : disused=yes, abandoned=yes
- Remontée Mongie 1800 (École), 52 m ([OSM 1036129854](https://www.openstreetmap.org/way/1036129854)) : abandoned=yes
- Remontée TSF4 Hount-Barrade, 741 m ([OSM 1552907741](https://www.openstreetmap.org/way/1552907741)) : disused=yes, abandoned=yes

### Åre

Aucune.

### Hemsedal

Aucune.

### Glencoe

Aucune.

### Sierra Nevada

Aucune.

### Gudauri

Aucune.

### Afriski

Aucune.

### Whistler

Aucune.

### Tremblant

Aucune.

### Aspen

Aucune.

### Valle Nevado

- Remontée sans nom, 2974 m ([OSM 1595682438](https://www.openstreetmap.org/way/1595682438)) : proposed=yes

### Catedral

Aucune.

### Hakuba

Aucune.

### Yongpyong

Aucune.

### Shymbulak

Aucune.

### Cardrona

Aucune.

### Thredbo

- Piste Original Lover's Leap, 573 m ([OSM 822552086](https://www.openstreetmap.org/way/822552086)) : demolished=yes
- Piste Original Lower Lover's Leap, 196 m ([OSM 822605031](https://www.openstreetmap.org/way/822605031)) : demolished=yes
- Piste Lover's Leap Bypass, 99 m ([OSM 822605032](https://www.openstreetmap.org/way/822605032)) : demolished=yes
- Piste Wombat Walk, 426 m ([OSM 822605033](https://www.openstreetmap.org/way/822605033)) : demolished=yes
- Piste Old Funnel Web Access From Basin, 188 m ([OSM 1419582533](https://www.openstreetmap.org/way/1419582533)) : demolished=yes
- Piste Unnamed Access To Village Trail From Karels T-Bar, 712 m ([OSM 1421312697](https://www.openstreetmap.org/way/1421312697)) : piste:abandoned=yes
- Piste Unnamed Access From Karels T-Bar, 154 m ([OSM 1427251768](https://www.openstreetmap.org/way/1427251768)) : piste:abandoned=yes
- Piste Unnamed Acces To Village Trail, 182 m ([OSM 1427251769](https://www.openstreetmap.org/way/1427251769)) : piste:abandoned=yes
- Piste sans nom, 219 m ([OSM 1524293069](https://www.openstreetmap.org/way/1524293069)) : abandoned=yes
- Remontée Thredbo Bobsled Lift, 164 m ([OSM 835269939](https://www.openstreetmap.org/way/835269939)) : demolished=yes

## Tignes – Val d'Isère

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 96.94%, [MNT laser 2 m de la Vallée d'Aoste (via Mapterhorn)](https://mapterhorn.com/attribution) 3.06%. Maille 6 m. Chiffres de référence : [www.tignes.net](https://www.tignes.net/ski/domaine-skiable).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1887 | 1906 | -1.0% | OK |
| Point haut (m) | 3447 | 3456 | -0.3% | OK |
| Point bas (m) | 1560 | 1550 | +0.6% | OK |
| Pistes nommées | 184 | 160 | +15.0% | OK |
| Remontées | 81 | 71 | +14.1% | OK |

Pente de plus de 120 % sur 50 m : Couloir de la Table d'orientation (121 %), Couloir de petite balme (134 %).

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Face de Bellevarde (piste) | 2697 / 2988 | 2807 | 2667 / 2807 | 1838 / 1848 | 829 / 959 | [www.worldcup-valdisere.com](https://www.worldcup-valdisere.com/les-pistes/) |
| Olympique (remontée) | 2155 / 2078 | – | 2687 / 2774 | 1834 / 1851 | 853 / 923 | [www.remontees-mecaniques.net](https://www.remontees-mecaniques.net/bdd/reportage-3s-de-l-olympique-doppelmayr-6752.html) |

- Face de Bellevarde : Le tracé de course part du sommet du rocher ; la piste OSM part de la gare de l'Olympique.
- Olympique : Ces altitudes ne concordent pas avec le laser IGN : la source elle-même est à vérifier.

## Zermatt – Cervinia

Relief : [swissALTI3D 2 m (swisstopo)](https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d) 77.50%, [MNT laser 2 m de la Vallée d'Aoste (via Mapterhorn)](https://mapterhorn.com/attribution) 22.50%. Maille 6 m. Chiffres de référence : [zermatt.a.bigcontent.io](https://zermatt.a.bigcontent.io/v1/static/Infrastruktur_Destination-EN), [www.skiresort.com](https://www.skiresort.com/en/ski-resort/zermatt-breuil-cervinia-valtournenche-matterhorn/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 2292 | 2279 | +0.6% | OK |
| Point haut (m) | 3897 | 3899 | -0.1% | OK |
| Point bas (m) | 1605 | 1620 | -0.9% | OK |
| Pistes nommées | 141 | 147 | -4.1% | OK |
| Remontées | 59 | 51 | +15.7% | OK |

La zone s'arrête avant Valtournenche : le télésiège Motta et quelques pistes de ce secteur (Motta, Rientro 1, Reine Bianche, Chateau, Crot) sont coupés au bord sud, et le bas de Valtournenche manque.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Furi - Trockener Steg (remontée) | 3521 / 3517 | – | 2923 / 2929 | 1863 / 1867 | 1060 / 1062 | [www.matterhornparadise.ch](https://www.matterhornparadise.ch/en/about/company/anlagenpark) |
| Trockener Steg - Klein Matterhorn Glacier Ride (remontée) | 3841 / 3787 | – | 3828 / 3820 | 2923 / 2939 | 905 / 881 | [www.matterhornparadise.ch](https://www.matterhornparadise.ch/en/about/company/anlagenpark) |
| Matterhorn Glacier Ride II (remontée) | 1752 / 1675 | – | 3824 / 3883 | 3461 / 3480 | 363 / 403 | [www.matterhornparadise.ch](https://www.matterhornparadise.ch/en/about/company/anlagenpark) |
| Matterhorn Express 2 (remontée) | 2209 / 2192 | – | 2586 / 2592 | 1857 / 1871 | 729 / 721 | [www.matterhornparadise.ch](https://www.matterhornparadise.ch/en/about/company/anlagenpark) |

- Matterhorn Glacier Ride II : La même page donne 3820 m pour la gare voisine : 3883 m est l'altitude du sommet.

## Jackson Hole

Relief : [3DEP (USGS)](https://www.usgs.gov/3d-elevation-program) 100.00%. Maille 5 m. Chiffres de référence : [www.jacksonhole.com](https://www.jacksonhole.com/mountain-stats).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1244 | 1262 | -1.4% | OK |
| Point haut (m) | 3170 | 3185 | -0.5% | OK |
| Point bas (m) | 1926 | 1924 | +0.1% | OK |
| Pistes nommées | 143 | 131 | +9.2% | OK |
| Remontées | 17 | 16 | +6.2% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Aerial Tram (remontée) | 3803 / 3799 | – | 3170 / 3185 | 1926 / 1924 | 1244 / 1261 | [goosewingranch.com](https://goosewingranch.com/2019/02/11/all-aboard-big-red-the-jackson-hole-aerial-tram/) |

- Aerial Tram : Altitudes publiées aussi par https://www.jacksonhole.com/mountain-stats ; 3185 m est le sommet, la gare est mesurée plus bas.

## Poiana Brașov

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 5 m. Chiffres de référence : [mybrasov.online](https://mybrasov.online/en/ski).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 794 | 808 | -1.7% | OK |
| Point haut (m) | 1767 | 1783 | -0.9% | OK |
| Point bas (m) | 973 | 975 | -0.2% | OK |
| Pistes nommées | 10 | 7 | +42.9% | ALERTE |
| Remontées | 8 | 10 | -20.0% | OK |

OSM coupe Lupului, Sulinar et Drumul Roșu en entrées de couleurs différentes : 10 entrées nommées pour 7 pistes publiées. Le relief à 30 m rabote les crêtes, d'où des sommets plus bas de quelques mètres.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Drumul Roșu (piste) | 4202 / 4752 | 4459 | 1653 / 1765 | 1051 / 1050 | 602 / 715 | [starepartii.brasovcity.ro](https://starepartii.brasovcity.ro/caracteristici-tehnice/) |
| Sulinar (piste) | 1689 / 2820 | 3018 | 1495 / 1705 | 1057 / 1070 | 438 / 635 | [starepartii.brasovcity.ro](https://starepartii.brasovcity.ro/caracteristici-tehnice/) |
| Lupului (piste) | 2953 / 2605 | 3961 | 1708 / 1703 | 973 / 975 | 734 / 728 | [starepartii.brasovcity.ro](https://starepartii.brasovcity.ro/caracteristici-tehnice/) |
| Subteleferic (piste) | 1480 / 2200 | 2181 | 1480 / 1700 | 1051 / 1050 | 428 / 650 | [starepartii.brasovcity.ro](https://starepartii.brasovcity.ro/caracteristici-tehnice/) |
| Kanzel (piste) | 279 / 297 | 258 | 1761 / 1760 | 1656 / 1651 | 105 / 109 | [starepartii.brasovcity.ro](https://starepartii.brasovcity.ro/caracteristici-tehnice/) |

- Drumul Roșu : OSM coupe la piste en tronçons de couleurs différentes ; altitudes et dénivelé sont ceux du plus long.
- Sulinar : Même découpage dans OSM.
- Subteleferic : Même découpage dans OSM.

## Niseko United

Relief : [DEM1A laser 1 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) 99.59%, [DEM5 5 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) 0.41%, [DEM10B 10 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) 0.01%. Maille 5 m. Chiffres de référence : [www.skiresort.com](https://www.skiresort.com/en/ski-resort/niseko-united-annupuri-grand-hirafu-hanazono-niseko-village/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 925 | 933 | -0.9% | OK |
| Point haut (m) | 1182 | 1188 | -0.5% | OK |
| Point bas (m) | 257 | 255 | +0.8% | OK |
| Remontées | 32 | 32 | +0.0% | OK |

Le point bas de la V1 (193 m) était le télésiège Asahigoaka, petit domaine municipal de Kutchan, présent dans la zone mais hors de Niseko United : il reste dans le jeu, pas dans la comparaison.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Super (piste) | 1391 / 1220 | 1568 | 811 / – | 368 / – | 443 / – | [www.niseko.ne.jp](https://www.niseko.ne.jp/en/map/grand-hirafu/) |
| Holiday (piste) | 3543 / 2883 | 3496 | 893 / – | 371 / – | 522 / – | [www.niseko.ne.jp](https://www.niseko.ne.jp/en/map/grand-hirafu/) |
| Center (piste) | 966 / 900 | 947 | 980 / – | 810 / – | 170 / – | [www.niseko.ne.jp](https://www.niseko.ne.jp/en/map/grand-hirafu/) |
| Miharashi (piste) | 1139 / 880 | 1076 | 771 / – | 429 / – | 342 / – | [www.niseko.ne.jp](https://www.niseko.ne.jp/en/map/grand-hirafu/) |
| King Gondola (remontée) | 1853 / 1845 | – | 748 / – | 299 / – | 449 / – | [ja.wikipedia.org](https://ja.wikipedia.org/wiki/ニセコ東急_グラン・ヒラフ) |
| Ace Gondola (remontée) | 1683 / 1677 | – | 805 / – | 314 / – | 491 / – | [ja.wikipedia.org](https://ja.wikipedia.org/wiki/ニセコ東急_グラン・ヒラフ) |

- Super : OSM prolonge ce nom au-delà du parcours publié.
- Holiday : OSM prolonge ce nom au-delà du parcours publié.
- Miharashi : OSM prolonge ce nom au-delà du parcours publié.

## Le Markstein

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 4 m. Chiffres de référence : [www.skiinfo.fr](https://www.skiinfo.fr/vosges/le-markstein/station-de-ski), [fr.wikipedia.org](https://fr.wikipedia.org/wiki/Le_Markstein).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 231 | 245 | -5.7% | ALERTE |
| Point haut (m) | 1263 | 1265 | -0.2% | OK |
| Point bas (m) | 1032 | 1020 | +1.2% | OK |
| Pistes nommées | 14 | 13 | +7.7% | OK |
| Remontées | 9 | 8 | +12.5% | OK |

La V1 comparait à 1201 m, chiffre qui prenait le téléski Bambi Kid pour le plus haut : le stade de slalom part à 1260 m, le sommet voisin est à 1268 m. Le dénivelé du jeu va de gare à gare ; les 245 m publiés comptent les pistes sous les téléskis.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
| Stade de slalom (piste) | 656 / 520 | 634 | 1261 / 1260 | 1090 / 1105 | 171 / 155 | [skivosges.net](https://skivosges.net/documents/pistes/alpines/MV%20Markstein%20-%20Stade/Stade%20Markstein-%20profil%20en%20long%20-%20f%C3%A9v.%2010.pdf) |
| Fédérale 1 (remontée) | 572 / 562 | – | 1261 / – | 1090 / – | 171 / 171 | [skiradar.fr](https://skiradar.fr/stations/le-markstein/domaine) |
| Tremplin 1 (remontée) | 776 / 838 | – | 1176 / – | 1036 / – | 140 / 149 | [skiradar.fr](https://skiradar.fr/stations/le-markstein/domaine) |
| Tremplin 2 (remontée) | 688 / 691 | – | 1190 / – | 1032 / – | 158 / 158 | [skiradar.fr](https://skiradar.fr/stations/le-markstein/domaine) |
| Steinlebachrunz (remontée) | 1030 / 1030 | – | 1263 / – | 1086 / – | 177 / 170 | [skiradar.fr](https://skiradar.fr/stations/le-markstein/domaine) |

- Stade de slalom : Le profil de course s'arrête à l'arrivée, la piste OSM descend jusqu'au téléski.

## Chamonix – Brévent et Flégère

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/brevent-flegere-chamonix/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1430 | 1495 | -4.3% | OK |
| Point haut (m) | 2489 | 2525 | -1.4% | OK |
| Point bas (m) | 1059 | 1030 | +2.8% | OK |
| Remontées | 15 | 17 | -11.8% | OK |

Les petits domaines de la vallée visibles sur la carte (Planards, Savoy) ne sont pas comptés.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Val Thorens

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 6 m. Chiffres de référence : [www.snowtrex.fr](https://www.snowtrex.fr/france/orelle/domaine-skiable.html), [www.mmv.fr](https://www.mmv.fr/guide/station-de-ski/stations-ski-plus-hautes-france/altitude-val-thorens).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1498 | 1430 | +4.8% | OK |
| Point haut (m) | 3220 | 3230 | -0.3% | OK |
| Point bas (m) | 1722 | 1800 | -4.3% | ALERTE |

La carte ne couvre que le cœur du domaine : Une partie des Menuires et d'Orelle est en dehors. Altitudes de Val Thorens – Orelle.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Alpe d'Huez

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/alpe-dhuez/), [www.oz-en-oisans.com](https://www.oz-en-oisans.com/app/uploads/oz-en-oisans/2021/12/guide-pratique-oz-en-oisans-hiver-2021-2022.pdf).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1984 | 1980 | +0.2% | OK |
| Point haut (m) | 3311 | 3330 | -0.6% | OK |
| Point bas (m) | 1327 | 1350 | -1.7% | OK |

La carte ne couvre que le cœur du domaine : Vaujany et Auris sont en partie en dehors. Point bas : station d'Oz, 1 350 m. Le domaine entier compte 250 km de pistes et 68 remontées.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## La Bresse – Hohneck

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/la-bresse-hohneck/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 474 | 478 | -0.8% | OK |
| Point haut (m) | 1350 | 1350 | +0.0% | OK |
| Point bas (m) | 876 | 872 | +0.5% | OK |
| Remontées | 20 | 15 | +33.3% | ALERTE |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Kitzbühel – Hahnenkamm

Relief : [MNT laser 1 m d'Autriche (BEV) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/kitzski-kitzbuehel-kirchberg/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1193 | 1200 | -0.6% | OK |
| Point haut (m) | 1968 | 2000 | -1.6% | ALERTE |
| Point bas (m) | 775 | 800 | -3.1% | ALERTE |

La carte ne couvre que le cœur du domaine : les secteurs de Pass Thurn et de Jochberg sont en dehors. Le domaine entier compte 188 km de pistes et 58 remontées.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Val Gardena

Relief : [MNT laser 2,5 m de la province de Bolzano (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/val-gardena-groeden/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1118 | 1282 | -12.8% | ALERTE |
| Point haut (m) | 2507 | 2518 | -0.4% | OK |
| Point bas (m) | 1389 | 1236 | +12.4% | ALERTE |

La carte ne couvre que le cœur du domaine : l'Alpe di Siusi est en dehors. Le domaine entier compte 181 km de pistes et 78 remontées.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Wengen – Kleine Scheidegg

Relief : [swissALTI3D 2 m (swisstopo)](https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/kleine-scheidegg-maennlichen-grindelwald-wengen/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1548 | 1456 | +6.3% | ALERTE |
| Point haut (m) | 2395 | 2400 | -0.2% | OK |
| Point bas (m) | 847 | 944 | -10.3% | ALERTE |

Le versant de Grindelwald n'est couvert qu'en partie. Le domaine entier compte 101 km de pistes et 23 remontées.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Grand Tourmalet

Relief : [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/grand-tourmalet-pic-du-midi-la-mongie-bareges/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1385 | 1250 | +10.8% | ALERTE |
| Point haut (m) | 2844 | 2500 | +13.8% | ALERTE |
| Point bas (m) | 1459 | 1250 | +16.7% | ALERTE |
| Remontées | 29 | 30 | -3.3% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Åre

Relief : [Markhöjdmodell 1 m (Lantmäteriet) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 5 m. Chiffres de référence : [alpkoll.se](https://alpkoll.se/resort/are), [alperna.se](https://alperna.se/skidorter/are).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 928 | 939 | -1.2% | OK |
| Point haut (m) | 1317 | 1319 | -0.2% | OK |
| Point bas (m) | 389 | 380 | +2.4% | OK |

La carte ne couvre que le cœur du domaine : Duved et une partie de Björnen sont en dehors. Point haut : 1 319 m avec le téléski Tusenmetersliften, 1 274 m au téléphérique.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Hemsedal

Relief : [MNT laser 1 m de Norvège (Kartverket) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/hemsedal/), [www.skistar.com](https://www.skistar.com/no/vare-skisteder/hemsedal/vinter-i-hemsedal/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 809 | 810 | -0.1% | OK |
| Point haut (m) | 1451 | 1450 | +0.1% | OK |
| Point bas (m) | 642 | 640 | +0.3% | OK |
| Remontées | 23 | 22 | +4.5% | OK |

L'exploitant donne 1 450 m en haut et 810 m de dénivelé, donc 640 m en bas ; l'annuaire arrondit à 620 m.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Glencoe Mountain

Relief : [LiDAR for Scotland 1 m (Scottish Government) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/glencoe-mountain/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 717 | 710 | +1.0% | OK |
| Point haut (m) | 1081 | 1070 | +1.0% | OK |
| Point bas (m) | 364 | 360 | +1.1% | OK |
| Remontées | 9 | 9 | +0.0% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Sierra Nevada

Relief : [MNT laser d'Espagne, 0,5 à 2 m (IGN-CNIG) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/sierra-nevada-pradollano/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1162 | 1200 | -3.2% | OK |
| Point haut (m) | 3300 | 3300 | +0.0% | OK |
| Point bas (m) | 2138 | 2100 | +1.8% | OK |
| Remontées | 24 | 23 | +4.3% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Gudauri

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/gudauri/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1269 | 1283 | -1.1% | OK |
| Point haut (m) | 3246 | 3276 | -0.9% | OK |
| Point bas (m) | 1977 | 1993 | -0.8% | OK |
| Remontées | 16 | 17 | -5.9% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Afriski Mountain Resort

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/afriski-mountain-resort/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 195 | 192 | +1.6% | OK |
| Point haut (m) | 3224 | 3222 | +0.1% | OK |
| Point bas (m) | 3029 | 3030 | -0.0% | OK |
| Remontées | 2 | 2 | +0.0% | OK |

Une piste principale et un petit secteur de débutants : 1,8 km en tout. D'autres sources placent le bas à 2 917 m.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Whistler Blackcomb

Relief : [HRDEM laser 2 m (Ressources naturelles Canada) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 6 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/whistler-blackcomb/), [www.whistler.com](https://www.whistler.com/about-whistler/stats-facts/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1607 | 1631 | -1.5% | OK |
| Point haut (m) | 2260 | 2284 | -1.1% | OK |
| Point bas (m) | 653 | 653 | +0.0% | OK |
| Remontées | 36 | 27 | +33.3% | ALERTE |

Point bas : Creekside, 653 m ; Whistler Village est à 675 m.

Pente de plus de 120 % sur 50 m : DOA (Down, Over, and Around) (123 %).

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Mont-Tremblant

Relief : [HRDEM laser 2 m (Ressources naturelles Canada) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/tremblant/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 647 | 645 | +0.3% | OK |
| Point haut (m) | 876 | 875 | +0.1% | OK |
| Point bas (m) | 229 | 230 | -0.4% | OK |
| Remontées | 17 | 15 | +13.3% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Aspen Mountain et Highlands

Relief : [3DEP (USGS)](https://www.usgs.gov/3d-elevation-program) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/aspen-mountain/), [www.skiresort.info](https://www.skiresort.info/ski-resort/aspen-highlands/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1106 | 1137 | -2.7% | OK |
| Point haut (m) | 3529 | 3559 | -0.8% | OK |
| Point bas (m) | 2423 | 2422 | +0.0% | OK |
| Remontées | 15 | 13 | +15.4% | OK |

Deux montagnes voisines, non reliées à skis : 8 remontées à Aspen Mountain, 5 à Highlands.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Valle Nevado – La Parva – El Colorado

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/valle-nevado/), [www.skiresort.info](https://www.skiresort.info/ski-resort/la-parva/), [www.skiresort.info](https://www.skiresort.info/ski-resort/el-colorado-farellones/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1335 | 1320 | +1.1% | OK |
| Point haut (m) | 3674 | 3670 | +0.1% | OK |
| Point bas (m) | 2339 | 2350 | -0.5% | OK |
| Remontées | 51 | 55 | -7.3% | OK |

Trois stations additionnées : 17 remontées à Valle Nevado, 15 à La Parva, 23 à El Colorado.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Cerro Catedral

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/catedral-alta-patagonia/), [catedralaltapatagonia.com](https://catedralaltapatagonia.com/wp-content/uploads/2024/06/MAPA-DE-PISTAS-CATEDRAL-2024.pdf).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1058 | 1070 | -1.1% | OK |
| Point haut (m) | 2092 | 2100 | -0.4% | OK |
| Point bas (m) | 1034 | 1030 | +0.4% | OK |
| Remontées | 33 | 29 | +13.8% | OK |

Point haut des remontées : Nubes, 2 100 m sur le plan des pistes ; 2 180 m est le point haut hors piste.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Hakuba – Happo, 47 et Goryu

Relief : [DEM1A laser 1 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) 98.41%, [DEM5 5 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) 1.59%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/happo-one-hakuba/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1079 | 1071 | +0.7% | OK |
| Point haut (m) | 1828 | 1831 | -0.2% | OK |
| Point bas (m) | 749 | 760 | -1.4% | OK |

Altitudes de Happo-One. Hakuba 47 et Goryu, voisins, sont aussi sur la carte et comptent en plus.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Yongpyong

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/yongpyong/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 679 | 705 | -3.7% | OK |
| Point haut (m) | 1434 | 1450 | -1.1% | OK |
| Point bas (m) | 755 | 745 | +1.3% | OK |
| Remontées | 12 | 14 | -14.3% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Shymbulak

Relief : [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/chimbulak/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 1584 | 920 | +72.2% | ALERTE |
| Point haut (m) | 3207 | 3180 | +0.8% | OK |
| Point bas (m) | 1623 | 2260 | -28.2% | ALERTE |
| Remontées | 11 | 9 | +22.2% | OK |

La télécabine d'accès part plus bas, de la patinoire de Medeo.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Cardrona

Relief : [New Zealand LiDAR 1m DEM (LINZ) (via Mapterhorn)](https://mapterhorn.com/attribution) 100.00%. Maille 4 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/cardrona/), [cardrona-treblecone.com](https://cardrona-treblecone.com/mountains).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 597 | 600 | -0.5% | OK |
| Point haut (m) | 1864 | 1860 | +0.2% | OK |
| Point bas (m) | 1267 | 1260 | +0.6% | OK |
| Remontées | 9 | 10 | -10.0% | OK |

Point haut des remontées selon l'exploitant : 1 860 m.

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|


## Thredbo

Relief : [NSW 5 m Elevation (Spatial Services NSW)](https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_5M_Elevation/ImageServer) 100.00%. Maille 5 m. Chiffres de référence : [www.skiresort.info](https://www.skiresort.info/ski-resort/thredbo/).

| Mesure | Jeu | Publié | Écart | État |
|---|---|---|---|---|
| Dénivelé (m) | 673 | 672 | +0.1% | OK |
| Point haut (m) | 2037 | 2037 | +0.0% | OK |
| Point bas (m) | 1364 | 1365 | -0.1% | OK |
| Remontées | 15 | 15 | +0.0% | OK |

Pente de plus de 120 % sur 50 m : aucune piste.

| Repère publié | Longueur jeu / publiée | Total du nom dans OSM (à plat) | Haut jeu / publié | Bas jeu / publié | Dénivelé jeu / publié | Source |
|---|---|---|---|---|---|---|
