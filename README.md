# Grand Domaine

Jeu de ski solo sur PC, personnel et non commercial. Exploration tranquille,
style low-poly, dans de vraies stations reconstruites à partir de données
ouvertes.

> Ce jeu n'est pas un guide de montagne. Pistes et relief viennent de données
> réelles, à l'échelle 1, mais elles peuvent être incomplètes ou fausses : ne pas l'utiliser pour préparer une sortie réelle,
> surtout en hors-piste.

## Jouer

1. Télécharger `GrandDomaine-Installation.exe` dans les
   [versions publiées](https://github.com/mlelanno/ski-game/releases/latest).
2. Le lancer et choisir le disque et le dossier. Une version déjà installée est
   mise à jour, la partie est gardée. Aucun droit administrateur n'est demandé.

Le jeu se retire depuis les Paramètres de Windows, Applications : la partie est
gardée ou effacée, au choix. Sauvegardes, photos et cache restent dans le dossier
du jeu. `GrandDomaine-windows.zip` contient le même jeu sans installateur
(`Installer.bat` ou `Jouer.bat`) et sert à la mise à jour en jeu : les deux
fichiers se publient ensemble.

Il faut une carte graphique compatible Vulkan. `GrandDomaine-Lanceur.exe` le
vérifie avant le jeu et donne sinon les liens des pilotes. Le jeu n'est pas signé :
Windows peut afficher un avertissement au premier lancement.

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
| G | | motoneige ; S freine, puis recule |
| N | | parapente ; S monte, Z plonge |
| Clics gauche, droit | | attraper les skis en l'air |
| T | | enlever les skis, marcher |
| Échap | Start | pause, heure, météo, tenue, réglages |

## Stations

| Station | Pays | Relief |
|---|---|---|
| Tignes – Val d'Isère | France | IGN LiDAR HD, Mapterhorn côté italien |
| Zermatt – Cervinia | Suisse, Italie | swissALTI3D, Mapterhorn côté italien |
| Jackson Hole | États-Unis | USGS 3DEP |
| Poiana Brașov | Roumanie | FABDEM V1-2 (30 m) |
| Niseko United | Japon | tuiles d'altitude GSI |
| Le Markstein | France | IGN LiDAR HD |
| Chamonix – Brévent et Flégère | France | IGN LiDAR HD |
| Val Thorens | France | IGN LiDAR HD |
| Alpe d'Huez | France | IGN LiDAR HD |
| La Bresse – Hohneck | France | IGN LiDAR HD |
| Kitzbühel – Hahnenkamm | Autriche | laser 1 m, BEV |
| Val Gardena | Italie | laser 2,5 m, Bolzano |
| Wengen – Kleine Scheidegg | Suisse | swissALTI3D |
| Grand Tourmalet | France | IGN LiDAR HD |
| Åre | Suède | laser 1 m, Lantmäteriet |
| Hemsedal | Norvège | laser 1 m, Kartverket |
| Glencoe Mountain | Royaume-Uni | LiDAR for Scotland |
| Sierra Nevada | Espagne | laser, IGN-CNIG |
| Gudauri | Géorgie | FABDEM V1-2 (30 m) |
| Afriski Mountain Resort | Lesotho | FABDEM V1-2 (30 m) |
| Whistler Blackcomb | Canada | laser 2 m, HRDEM |
| Mont-Tremblant | Canada | laser 2 m, HRDEM |
| Aspen Mountain et Highlands | États-Unis | USGS 3DEP |
| Valle Nevado – La Parva – El Colorado | Chili | FABDEM V1-2 (30 m) |
| Cerro Catedral | Argentine | FABDEM V1-2 (30 m) |
| Hakuba – Happo, 47 et Goryu | Japon | tuiles d'altitude GSI |
| Yongpyong | Corée du Sud | FABDEM V1-2 (30 m) |
| Shymbulak | Kazakhstan | FABDEM V1-2 (30 m) |
| Cardrona | Nouvelle-Zélande | laser 1 m, LINZ |
| Thredbo | Australie | NSW 5 m |

Domaines représentés en partie seulement : Val Thorens, Alpe d'Huez, Kitzbühel,
Val Gardena, Wengen, Åre et Hakuba. Là où aucun relevé laser libre n'existe, le
relief vient d'une grille de 30 m, moins précise.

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
powershell -File outils/paquet.ps1 -Godot <godot>  # zip et installateur Windows (Inno Setup 7)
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
| [IGN LiDAR HD](https://geoservices.ign.fr/lidarhd) et [RGE ALTI](https://geoservices.ign.fr/rgealti) | stations françaises | Licence Ouverte 2.0 | IGN, MNT LiDAR HD et RGE ALTI |
| [swissALTI3D](https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d) | Zermatt, Wengen | usage libre, source obligatoire | © swisstopo |
| [Mapterhorn](https://mapterhorn.com/attribution) | côté italien de Tignes et Zermatt | CC BY 4.0 | Regione Autonoma Valle d'Aosta, via Mapterhorn |
| [Mapterhorn](https://mapterhorn.com/attribution) | Kitzbühel, Sierra Nevada, Hemsedal, Cardrona | CC BY 4.0 | BEV ; IGN-CNIG ; © Kartverket ; Toitū Te Whenua LINZ ; via Mapterhorn |
| [Mapterhorn](https://mapterhorn.com/attribution) | Val Gardena, Åre | CC0 | Provincia autonoma di Bolzano ; Lantmäteriet |
| [Mapterhorn](https://mapterhorn.com/attribution) | Glencoe | Open Government Licence | Scottish Government, LiDAR for Scotland |
| [Mapterhorn](https://mapterhorn.com/attribution) | Whistler, Mont-Tremblant | Licence du gouvernement ouvert, Canada | Ressources naturelles Canada, HRDEM |
| [NSW 5 m Elevation](https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_5M_Elevation/ImageServer) | Thredbo | CC BY 4.0 | © State of New South Wales (Spatial Services) |
| [USGS 3DEP](https://www.usgs.gov/3d-elevation-program) | Jackson Hole, Aspen | domaine public | U.S. Geological Survey, 3DEP |
| [Tuiles d'altitude GSI](https://maps.gsi.go.jp/development/ichiran.html) | Niseko, Hakuba | [conditions GSI, PDL 1.0](https://www.gsi.go.jp/ENGLISH/page_e30286.html) | 地理院タイル（標高タイル）を加工して作成 / Created by editing GSI Tiles (elevation tiles) |
| [FABDEM V1-2](https://doi.org/10.5523/bris.s5hqmjcdj8yo2ibzi9b4ew3sn) | Poiana Brașov, Gudauri, Afriski, Valle Nevado, Catedral, Yongpyong, Shymbulak | **CC BY-NC-SA 4.0, non commercial** | Neal et Hawker (2023), FABDEM V1-2 |
| [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) | horizon de toutes | licence Copernicus WorldDEM-30 | produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved |
| [ESA WorldCover 2021](https://esa-worldcover.org/en/data-access) | toutes | CC BY 4.0 | © ESA WorldCover project 2021 / Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium |
| [Open-Meteo](https://open-meteo.com/) | météo réelle, en option | CC BY 4.0, usage non commercial | Données météo : Open-Meteo.com |
| [flag-icons](https://github.com/lipis/flag-icons) | drapeaux | MIT | © 2013 Panayiotis Lipiridis |
| [Sofia Sans](https://github.com/lettersoup/Sofia-Sans) | police du jeu | SIL OFL 1.1 | licence jointe dans `game/fonts/OFL-SofiaSans.txt` |
| [Godot](https://godotengine.org/license/) | moteur | MIT | licence MIT |

Les données ont été transformées (grille, découpage, damage léger).
FABDEM interdit tout usage commercial.

Ces mentions sont affichées dans l'écran « Crédits » du jeu.

Le jeu reste personnel et ce dépôt privé. S'il est un jour partagé, il faudra
garder ces mentions et fournir sur demande les données dérivées d'OSM sous ODbL
([FAQ de la fondation OSM](https://osmfoundation.org/wiki/Licence/Licence_and_Legal_FAQ)).
