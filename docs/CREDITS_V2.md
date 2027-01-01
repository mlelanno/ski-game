# Crédits V2

## Eau et glace

- Tracés des lacs, rivières, ruisseaux et cascades : © les contributeurs d'OpenStreetMap, licence ODbL, via `water.bin`.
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
| Noto Sans SC, graisses 500 et 800, réduite aux caractères du jeu | Google, Adobe | SIL OFL 1.1, jointe dans `game/fonts/OFL-NotoSansSC.txt` | https://github.com/google/fonts/tree/main/ofl/notosanssc |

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
- Coloris du vestiaire marqués `"jeu": true` dans `game/data/materiel.json` : imaginés pour le jeu (`outils/coloris_jeu.py`), ils n'existent pas forcément en magasin. Forme, fiche et source restent celles du vrai modèle.
- Vue de la page d'accueil : image rendue par le jeu lui-même.
- Sons de `game/audio/` : vrais enregistrements libres depuis la V3, voir [credits/v3_son.md](credits/v3_son.md).
- Gerbes de neige, givre sur l'objectif et animation : calculés par les scripts et shaders du projet.

## Végétation, rochers et sous-bois

Tous les modèles (`game/assets/models/nature`), l'atlas des arbres lointains et la répartition sont faits pour ce jeu par les scripts `outils/blender/` et `pipeline/nature.py`. Aucun modèle, aucune texture ni aucun code extérieur.

Espèces et roches retenues d'après :

- Tignes et Val d'Isère : [histoire de la forêt à Tignes](https://mairie-tignes.fr/wp-content/uploads/2024/07/L-histoire-de-la-foret-a-Tignes.pdf), [ONF](https://www.onf.fr/++amgt++A029732N/++zfiles++476d988e)
- Zermatt : [milieux naturels, zermattflora.net](https://www.zermattflora.net/pages/location-physical-habitats/)
- Jackson Hole : [forêts](https://www.nps.gov/grte/learn/nature/forests.htm) et [plantes](https://www.nps.gov/grte/learn/nature/plants.htm) du parc de Grand Teton
- Poiana Brașov : [Postăvarul](https://karpaty.rocks/en/carpathians/postavarul), [Comănescu 2014](http://studiageographia.geografie.ubbcluj.ro/docs/file/2_2014/Comanescu.pdf)
- Le Markstein : [cahier Natura 2000](https://www.grand-est.developpement-durable.gouv.fr/IMG/pdf/Cahier_1_Markstein.pdf), [milieux forestiers](https://www.grand-est.developpement-durable.gouv.fr/IMG/pdf/Milieux_forestiers_IC.pdf)
- Niseko : bouleau d'Erman, sapin de Sakhaline et bambou sasa ; recoupement partiel seulement, à confirmer par une source locale

L'emplacement des bois vient des données de la station. La place exacte de chaque arbre, sa taille et son essence sont tirées au sort à l'intérieur de ces bois. À Jackson Hole, le modèle d'arolle sert aussi pour le pin à écorce blanche.

## Bâti, remontées et objets

Modèles sculptés pour le jeu par les scripts `outils/blender/bati.py`, `remontees.py`, `objets.py` et `faune.py` ; matières et shaders écrits pour le jeu. Aucun modèle ni texture externe.
Position, emprise et type des bâtiments et des remontées : OpenStreetMap. Livrées, formes exactes et mobilier : interprétation, sans marque reproduite.

Lectures sur l'architecture (aucune image reprise) :

- Zermatt : https://www.journeycities.com/destinations/zermatt/bahnhofstrasse-hinterdorf-stadel-and-matter-vispa
- Tignes – Val d'Isère : https://mairie-tignes.fr/wp-content/uploads/2025/07/cahier-de-territoire_2.pdf et http://www.paysages.auvergne-rhone-alpes.gouv.fr/vallee-de-la-haute-tarentaise-a1058.html
- Jackson Hole : https://www.tetoncountywy.gov/DocumentCenter/View/2809/Teton-County-Historic-Hotel-Accommodations-Report-PDF
- Poiana Brașov : https://cronicabrasovului.blogspot.com/2022/12/poiana-brasov-in-timp-galerie-foto.html
- Niseko : https://archello.com/project/muwa-niseko et https://abd-architecture.com/abd-architecture-llc-wins-finland-arch-design-golden-award-2022/
- Markstein : https://fr.wikipedia.org/wiki/Habitat_lorrain et https://berianasso.wordpress.com/tag/vosges/

Stades de course (V4) : foule, clameurs, cloches et bips du décompte sont synthétisés par `pipeline/sons_stade.py`, sans enregistrement extérieur. Maillages, public et pavillons : créés en code ; drapeaux nationaux dessinés par `ui/drapeaux.gd`.
