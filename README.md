# Grand Domaine

Jeu de ski solo sur PC, personnel et non commercial. Exploration tranquille,
style low-poly, dans de vraies stations reconstruites à partir de données
ouvertes.

> Ce jeu n'est pas un guide de montagne. Pistes et relief viennent de données
> réelles, à l'échelle 1, mais elles peuvent être incomplètes ou fausses : ne pas l'utiliser pour préparer une sortie réelle,
> surtout en hors-piste.

## Jouer

1. Télécharger `GrandDomaine-windows.zip` dans les
   [versions publiées](https://github.com/mlelanno/grand-domaine/releases/latest).
2. Clic droit, « Extraire tout ».
3. Double-cliquer sur `Installer.bat` : il choisit le dossier, vérifie les
   fichiers et pose un raccourci sur le bureau. Relancé avec un zip plus récent,
   il met le jeu à jour et garde la partie.

Sans installer, `Jouer.bat` lance le jeu depuis le dossier extrait. Sauvegardes,
photos et cache restent dans le dossier du jeu. Lancer directement
`GrandDomaine.exe` fonctionne aussi, mais Godot écrit alors son cache dans
`AppData`, sur C.

Il faut une carte graphique compatible Vulkan. Le jeu n'est pas signé : Windows
peut afficher un avertissement au premier lancement.

| Clavier (AZERTY) | Manette | Action |
|---|---|---|
| Q / D ou flèches | stick gauche | tourner |
| Z | gâchette droite | pousser, prendre de la vitesse |
| S | gâchette gauche | freiner |
| Espace | A | sauter (garder pour plus haut) |
| E | X | prendre une remontée |
| F | Y | peaux de phoque, pour remonter à pied |
| M | Select | carte et téléportation |
| J, P, C | croix, stick droit | journal, photo, caméra |
| R | croix bas | revenir sur la piste |
| Échap | Start | pause, heure, météo, tenue, réglages |

## Stations

| Station | Pays | Relief |
|---|---|---|
| Tignes – Val d'Isère | France | IGN LiDAR HD, Mapterhorn côté italien |
| Zermatt – Cervinia | Suisse, Italie | swissALTI3D, Mapterhorn côté italien |
| Jackson Hole | États-Unis | USGS 3DEP |
| Poiana Brașov | Roumanie | FABDEM V1-2 |
| Niseko United | Japon | tuiles d'altitude GSI |
| Le Markstein | France | IGN LiDAR HD |

Les écarts avec les chiffres officiels sont dans
[docs/VALIDATION.md](docs/VALIDATION.md).

## Développer

Ouvrir le dossier `game/` avec Godot 4.8. Les stations générées sont dans le
dépôt, rien à télécharger.

```powershell
pip install -r pipeline/requirements.txt
python -m pipeline.build markstein     # régénère une station
python -m pipeline.validate            # compare aux chiffres officiels
python -m pytest tests                 # tests des données
godot --headless --path game res://tests/run_tests.tscn   # tests du jeu
powershell -File outils/paquet.ps1 -Godot <godot>  # fabrique le zip Windows
```

Ajouter une station revient à ajouter un fichier dans `stations/`.

## Documentation

- [Brief d'origine](docs/BRIEF.md)
- [Étape 0 : outils et corrections du brief](docs/ETAPE_00_VERIFICATION.md)
- [Architecture](ARCHITECTURE.md)
- [Conventions de travail](CONTRIBUTING.md)

## Installation sous Windows (disque D)

```powershell
git clone https://github.com/mlelanno/ski-game.git D:\ski-game
```

Le projet, l'environnement Python et le cache de données restent dans
`D:\ski-game`. Les réglages à faire pour ne rien écrire sur C sont dans
[CONTRIBUTING.md](CONTRIBUTING.md#travailler-sur-le-disque-d).

## Données et attributions

| Source | Stations | Licence | Mention |
|---|---|---|---|
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | toutes | ODbL 1.0 | © les contributeurs d'OpenStreetMap |
| [IGN LiDAR HD](https://www.data.gouv.fr/datasets/mnt-lidar-hd) | Tignes – Val d'Isère, Le Markstein | Licence Ouverte 2.0 | IGN, MNT LiDAR HD |
| [swissALTI3D](https://www.swisstopo.admin.ch/fr/conditions-utilisation-geodonnees-et-geoservices-gratuit) | Zermatt | usage libre, source obligatoire | © swisstopo |
| [Mapterhorn](https://download.mapterhorn.com/attribution.json), relief de la Vallée d'Aoste | Tignes et Zermatt, côté italien | CC BY 4.0 | Regione Autonoma Valle d'Aosta, via Mapterhorn |
| [USGS 3DEP](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services) | Jackson Hole | domaine public | U.S. Geological Survey, 3DEP |
| [Tuiles d'altitude GSI](https://maps.gsi.go.jp/development/ichiran.html) | Niseko | [conditions GSI, PDL 1.0](https://www.gsi.go.jp/ENGLISH/page_e30286.html) | 地理院タイル（標高タイル）を加工して作成 / Created by editing GSI Tiles (elevation tiles) |
| [FABDEM V1-2](https://doi.org/10.5523/bris.s5hqmjcdj8yo2ibzi9b4ew3sn) | Poiana Brașov | **CC BY-NC-SA 4.0, non commercial** | Neal et Hawker (2023), FABDEM V1-2 |
| [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) | horizon de toutes | licence Copernicus WorldDEM-30 | produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved |
| [ESA WorldCover 2021](https://esa-worldcover.org/en/data-access) | toutes | CC BY 4.0 | © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium |
| [Sofia Sans](https://github.com/lettersoup/Sofia-Sans) | police du jeu | SIL OFL 1.1 | licence jointe dans `game/fonts/OFL-SofiaSans.txt` |
| [Godot](https://godotengine.org/license/) | moteur | MIT | licence MIT |

Les données ont été transformées (grille, découpage, damage léger).
FABDEM interdit tout usage commercial.

Ces mentions sont affichées dans l'écran « Crédits » du jeu.

Tant que le jeu reste privé, rien n'est distribué. S'il est un jour partagé,
il faudra afficher ces mentions et fournir sur demande les données dérivées
d'OSM sous ODbL ([FAQ de la fondation OSM](https://osmfoundation.org/wiki/Licence/Licence_and_Legal_FAQ)).
