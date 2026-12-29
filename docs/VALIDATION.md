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

## Ce qu'OSM ne dit pas

| Station | Pistes | Sans nom | dont nom local seul | Sans difficulté | Damage inconnu | Largeur : surface / balise / estimée | Pylônes : relevés / partiels / estimés | Remontées coupées au bord |
|---|---|---|---|---|---|---|---|---|
| Tignes Val d'Isère | 301 | 104 | 0 | 7 | 229 | 83 / 0 / 218 | 54 / 0 / 11 | 0 |
| Zermatt | 239 | 93 | 0 | 0 | 162 | 57 / 0 / 182 | 40 / 2 / 4 | 1 |
| Jackson Hole | 179 | 34 | 0 | 0 | 131 | 0 / 0 / 179 | 14 / 0 / 0 | 0 |
| Poiana Brașov | 24 | 13 | 0 | 1 | 24 | 0 / 0 / 24 | 5 / 0 / 3 | 0 |
| Niseko | 168 | 74 | 0 | 1 | 143 | 21 / 0 / 147 | 30 / 1 / 0 | 0 |
| Le Markstein | 20 | 5 | 0 | 5 | 6 | 0 / 0 / 20 | 8 / 0 / 0 | 0 |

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
