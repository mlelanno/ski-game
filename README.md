# Grand Domaine

Jeu de ski solo sur PC, personnel et non commercial. Exploration tranquille,
style low-poly, dans de vraies stations reconstruites à partir de données
ouvertes.

> Ce jeu n'est pas un guide de montagne. Le relief est modifié et les données
> peuvent être fausses : ne pas l'utiliser pour préparer une sortie réelle,
> surtout en hors-piste.

## Jouer

1. Télécharger `GrandDomaine-windows.zip` dans les
   [versions publiées](https://github.com/mlelanno/ski-game/releases).
2. Le décompresser sur le disque D, par exemple dans `D:\GrandDomaine`.
3. Lancer `Jouer.bat`. Il garde les sauvegardes, les photos et le cache du jeu
   dans ce même dossier. Lancer directement `GrandDomaine.exe` fonctionne aussi,
   mais Godot écrit alors son cache dans `AppData`, sur C.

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

## Stations de la V1

| Station | Pays | Relief |
|---|---|---|
| Tignes Val d'Isère | France | RGE ALTI |
| Zermatt | Suisse, Italie | swissALTI3D, Copernicus côté italien |
| Jackson Hole | États-Unis | USGS 3DEP |
| Poiana Brașov | Roumanie | Copernicus |
| Niseko | Japon | Copernicus |
| Le Markstein | France | RGE ALTI |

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

| Source | Usage | Licence | Mention à afficher |
|---|---|---|---|
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | pistes, remontées, POI | ODbL 1.0 | © les contributeurs d'OpenStreetMap, ODbL |
| [IGN RGE ALTI](https://www.data.gouv.fr/datasets/rge-alti-r) | relief en France | Licence Ouverte 2.0 | IGN, RGE ALTI, date de mise à jour |
| [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) | relief mondial | licence Copernicus WorldDEM-30 | produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved |
| [OpenSkiMap](https://openskimap.org) | pistes et remontées, extraites d'OSM | ODbL 1.0 | OpenSkiMap, © les contributeurs d'OpenStreetMap |
| [swissALTI3D](https://www.swisstopo.admin.ch/en/height-model-swissalti3d) | relief en Suisse | données ouvertes swisstopo, source obligatoire | © swisstopo |
| [Sofia Sans](https://github.com/lettersoup/Sofia-Sans) | police | SIL OFL 1.1 | licence jointe dans `game/fonts/OFL-SofiaSans.txt` |
| [Godot](https://godotengine.org/license/) | moteur | MIT | licence MIT |
| [USGS 3DEP](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services) | relief aux USA | domaine public | USGS 3DEP (par courtoisie) |
| [ESA WorldCover](https://esa-worldcover.org/en/data-access) | végétation | CC BY 4.0 | © ESA WorldCover project [année] / Contains modified Copernicus Sentinel data ([année]) processed by ESA WorldCover consortium |

Ces mentions sont affichées dans l'écran « Crédits » du jeu.

Tant que le jeu reste privé, rien n'est distribué. S'il est un jour partagé,
il faudra afficher ces mentions et fournir sur demande les données dérivées
d'OSM sous ODbL ([FAQ de la fondation OSM](https://osmfoundation.org/wiki/Licence/Licence_and_Legal_FAQ)).
