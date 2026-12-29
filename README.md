# ski-game

Jeu de ski solo sur PC, personnel et non commercial. Exploration tranquille,
style low-poly, dans de vraies stations reconstruites à partir de données
ouvertes.

> Ce jeu n'est pas un guide de montagne. Le relief est modifié et les données
> peuvent être fausses : ne pas l'utiliser pour préparer une sortie réelle,
> surtout en hors-piste.

## État

| Étape | Contenu | État |
|---|---|---|
| 0 | Vérification des outils | faite |
| 1 | Dépôt et documentation | en validation |
| 2 | Pistes et remontées du Markstein (OSM vers JSON) | à faire |
| 3 | Relief et heightmap | à faire |
| 4 | Validation contre les valeurs officielles | à faire |
| 5 | Projet Godot minimal avec un skieur | à faire |
| 6 | Deuxième domaine, très différent | à faire |
| 7 | Activités, météo, progression, interface | à faire |

Il n'y a pas encore de code à lancer.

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
| [USGS 3DEP](https://www.usgs.gov/3d-elevation-program/about-3dep-products-services) | relief aux USA | domaine public | USGS 3DEP (par courtoisie) |
| [ESA WorldCover](https://esa-worldcover.org/en/data-access) | végétation | CC BY 4.0 | © ESA WorldCover project [année] / Contains modified Copernicus Sentinel data ([année]) processed by ESA WorldCover consortium |

Tant que le jeu reste privé, rien n'est distribué. S'il est un jour partagé,
il faudra afficher ces mentions et fournir sur demande les données dérivées
d'OSM sous ODbL ([FAQ de la fondation OSM](https://osmfoundation.org/wiki/Licence/Licence_and_Legal_FAQ)).
