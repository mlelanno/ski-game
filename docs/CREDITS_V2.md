# Crédits V2

## Eau et glace

- Tracés des lacs, rivières, ruisseaux et cascades : © les contributeurs d'OpenStreetMap, licence ODbL, via `water.json`.
- Rochers, blocs, plaques et stalactites : modèles originaux, produits par `outils/blender/eau.py`.
- Texture `glace.png` (fissures, bulles, congères) : originale, produite par `outils/glace.py`.
- Aucune ressource d'un jeu du commerce.

## Neige, terrain et météo

Aucune ressource extérieure. `game/data/neige/relief.bin` est fabriqué par
`outils/neige.py` (calcul, sans image source). Les nuages, la brume, les flocons
et les panaches sont dessinés par les shaders du projet.

## Interface et carte

| Élément | Auteur | Licence | Source |
| --- | --- | --- | --- |
| Sofia Sans, Sofia Sans Italic, Sofia Sans Extra Condensed | Lettersoup | SIL OFL 1.1, jointe dans `game/fonts/OFL-SofiaSans.txt` | https://github.com/lettersoup/Sofia-Sans, fichiers de https://github.com/google/fonts/tree/main/ofl |

Icônes, signes de difficulté, plan peint, mise en page et shaders : dessinés pour le jeu, sans ressource externe.
Le plan est calculé à partir des fichiers de chaque station : ses sources sont celles des données, affichées dans l'écran « Données et crédits ».

## Données des stations

Mentions à afficher dans le jeu. Les données ont été transformées (grille, découpage, damage léger).

| Source | Stations | Licence | Mention |
| --- | --- | --- | --- |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | toutes | ODbL 1.0 | © les contributeurs d'OpenStreetMap |
| [IGN LiDAR HD](https://www.data.gouv.fr/datasets/mnt-lidar-hd) | Tignes – Val d'Isère, Le Markstein | Licence Ouverte 2.0 | IGN, MNT LiDAR HD |
| [swissALTI3D](https://www.swisstopo.admin.ch/fr/conditions-utilisation-geodonnees-et-geoservices-gratuit) | Zermatt | usage libre, source obligatoire | © swisstopo |
| [Mapterhorn](https://download.mapterhorn.com/attribution.json), relief de la Vallée d'Aoste | Tignes et Zermatt, côté italien | CC BY 4.0 | Regione Autonoma Valle d'Aosta, via Mapterhorn |
| [USGS 3DEP](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services) | Jackson Hole | domaine public | U.S. Geological Survey, 3DEP |
| [Tuiles d'altitude GSI](https://maps.gsi.go.jp/development/ichiran.html) | Niseko | [conditions GSI, PDL 1.0](https://www.gsi.go.jp/ENGLISH/page_e30286.html) | 地理院タイル（標高タイル）を加工して作成 / Created by editing GSI Tiles (elevation tiles) |
| [FABDEM V1-2](https://doi.org/10.5523/bris.s5hqmjcdj8yo2ibzi9b4ew3sn) | Poiana Brașov | **CC BY-NC-SA 4.0, non commercial** | Neal et Hawker (2023), FABDEM V1-2 |
| [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) | horizon de toutes | licence Copernicus WorldDEM-30 | mention complète dans le README |
| [ESA WorldCover 2021](https://esa-worldcover.org/en/data-access) | toutes | CC BY 4.0 | © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium |

## Glisse, skieur, caméra et son

Aucune ressource extérieure.

- Skieur, tenues, skis, planche et bâtons : modèle original, fabriqué par `outils/blender/skieur.py`.
- Tous les sons de `game/audio/` (glisse, carre, dérapage, vent, forêt, sommet, remontées, eau, chocs) : synthèse par `pipeline/audio.py`, sans enregistrement ni banque de sons.
- Gerbes de neige, givre sur l'objectif et animation : calculés par les scripts et shaders du projet.
