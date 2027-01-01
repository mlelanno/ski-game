<div align="center">

<img src="game/icon.png" width="96" alt="">

# Grand Domaine

**Un jeu de ski solo dans 30 vraies stations du monde, à l'échelle 1.**

[![Dernière version](https://img.shields.io/github/v/release/mlelanno/ski-game?label=version&color=f6b92b)](https://github.com/mlelanno/ski-game/releases/latest)
![Windows 10 et 11](https://img.shields.io/badge/Windows-10%20et%2011-1e2749)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf)
![7 langues](https://img.shields.io/badge/langues-7-1e2749)

**[Télécharger l'installateur](https://github.com/mlelanno/ski-game/releases/latest/download/GrandDomaine-Installation.exe)** ·
[Toutes les versions](https://github.com/mlelanno/ski-game/releases) ·
[Journal des versions](CHANGELOG.md)

<img src="docs/images/accueil.jpg" alt="Vue d'une station au pied des montagnes, le matin">

</div>

Les pistes, les remontées, les villages et le relief viennent de données ouvertes : OpenStreetMap et
relevés d'altitude publics. On s'y promène librement, on enchaîne les figures, on dispute une saison de
compétition, ou on part chercher une vieille Dacia sur le parking d'une auberge.

Projet personnel, gratuit et non commercial.

> [!WARNING]
> Ce jeu n'est pas un guide de montagne. Les données peuvent être incomplètes ou fausses : ne pas
> l'utiliser pour préparer une sortie réelle, surtout en hors-piste.

**Sommaire** : [Installer](#installer) · [Le jeu](#le-jeu) · [Commandes](#commandes) · [Les 30 stations](#les-30-stations) ·
[Versions](#versions) · [Technologies](#technologies) · [Développer](#développer) · [Limites connues](#limites-connues) ·
[Crédits](#données-et-crédits) · [English](#in-english)

## Installer

1. Télécharger [`GrandDomaine-Installation.exe`](https://github.com/mlelanno/ski-game/releases/latest/download/GrandDomaine-Installation.exe).
2. Le lancer, puis choisir le disque et le dossier, les raccourcis et, si besoin, une ancienne partie à reprendre.
3. Jouer.

<img src="docs/images/installateur.jpg" width="820" alt="Deux pages de l'installateur : accueil et choix du dossier">

- **Avertissement de Windows** : le jeu n'est pas signé. Cliquer sur « Informations complémentaires », puis
  « Exécuter quand même ».
- **Configuration** : Windows 10 ou 11 en 64 bits, carte graphique compatible Vulkan, environ 1 Go libre.
  Le lanceur vérifie la carte graphique et donne sinon les liens des pilotes.
- **Aucun droit administrateur.** Sauvegardes, photos et cache restent dans le dossier du jeu.
- **Mises à jour** : une version déjà installée est remplacée et la partie est gardée. Le jeu peut aussi
  chercher et installer lui-même les versions suivantes.
- **Désinstaller** : Paramètres de Windows, Applications. La partie est gardée ou effacée, au choix.

`GrandDomaine-windows.zip` contient le même jeu sans installateur (`Jouer.bat` le lance directement) et sert
à la mise à jour en jeu.

## Le jeu

### Une saison de compétition

Le **Grand Circuit** compte 11 étapes, 36 coureurs, un classement général et un classement par discipline.

| Discipline | Format |
|---|---|
| Descente | une manche, du portillon à l'arrivée |
| Slalom et géant | deux manches, la seconde en ordre inverse pour les 30 premiers |
| Skicross | qualification, puis tableau à élimination par séries de 4 |
| Slopestyle et big air | trois passages notés par trois juges ; au big air, les deux meilleurs sauts comptent |
| Freeride | une ligne libre, notée |

Tous les départs sont arrêtés : on attend derrière le portillon et on pousse au signal. En dehors du circuit,
chaque station propose des épreuves différentes chaque jour, avec trois niveaux de difficulté, des médailles et
le fantôme de ton record.

| | |
|---|---|
| ![Départ de skicross à huit, derrière les portillons](docs/images/skicross-depart.jpg) | ![Skicross juste après le départ](docs/images/skicross.jpg) |
| ![Départ de slalom devant le public](docs/images/slalom.jpg) | ![Ligne de freeride à Chamonix](docs/images/freeride.jpg) |
| ![Notes des trois juges au big air](docs/images/concours.jpg) | ![Classement du Grand Circuit](docs/images/grand-circuit.jpg) |

### Figures et snowparks

Saltos, vrilles, rotations désaxées, grabs et butters, au clavier et à la souris. La rotation suit une vraie
physique : se grouper fait tourner plus vite, et la réception compte. Chaque station a son snowpark.

![Saut dans le snowpark de Tignes](docs/images/figures.jpg)

### Exploration

- **Ski, snowboard, peaux de phoque ou à pied**, avec toutes les remontées à emprunter.
- **Motoneige et parapente**, disponibles partout.
- **Une station qui vit** : skieurs, piétons, files d'attente, circulation, animaux, nuit éclairée.
- **Objectifs, objets cachés, skieurs légendaires et carnet** à compléter.
- **Neige, météo et avalanches**, avec recherche et secours. La météo réelle du jour est une option.
- **Vestiaire** : le matériel change la tenue et la glisse.
- **Photos, ralentis et vidéos.**

| | |
|---|---|
| ![Carte du monde des stations](docs/images/monde.jpg) | ![Plan des pistes de Zermatt](docs/images/plan.jpg) |
| ![Vestiaire, choix des skis](docs/images/vestiaire.jpg) | ![Parapente au-dessus de Tignes](docs/images/parapente.jpg) |

### L'auberge et la Logan

À La Bresse, l'auberge du Kastelberg est refaite d'après photos. On y croise ses gérants, en buggy, à ski
et en snowboard. Sur le parking attend une Logan break bleu très foncé de 2009 : clé sur le
contact, et elle roule sur la neige.

| | |
|---|---|
| ![L'auberge du Kastelberg de jour](docs/images/auberge.jpg) | ![L'auberge de nuit](docs/images/auberge-nuit.jpg) |
| ![La Logan break devant l'auberge](docs/images/logan.jpg) | ![La Logan de nuit, phares allumés](docs/images/logan-nuit.jpg) |

### Sept langues

Français, anglais, espagnol, allemand, italien, russe et chinois simplifié, dans le jeu et dans l'installateur.

## Commandes

Clavier AZERTY. Toutes les touches se changent dans Réglages, Commandes. Une manette est prise en charge,
mais la V4 n'a pas été essayée avec.

**Sur la neige**

| Touche | Action |
|---|---|
| Q / D ou flèches | tourner |
| Z / S | pousser / freiner |
| Espace | sauter (garder pour plus haut) |
| E | prendre une remontée, agir |
| F / T | peaux de phoque / enlever les skis |
| G | motoneige, ou la Logan quand on est à côté |
| N | parapente |
| R | revenir sur la piste ; recommencer une épreuve |

**En l'air**

| Touche | Action |
|---|---|
| Z / S | frontflip / backflip |
| Q / D | vrilles |
| S + Q ou S + D | rotation désaxée |
| Clic gauche / droit | grabs |
| Espace, puis Z ou S maintenu | butter sur les spatules ou les talons ; Q / D pour pivoter |

**Le reste**

| Touche | Action |
|---|---|
| M / J | plan des pistes / carnet |
| C / P / V | caméra / photo / revoir et filmer |
| L / B | lampe frontale / sac airbag |
| H / Échap | conseils / pause |

## Les 30 stations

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

## Versions

Le détail complet est dans le [journal des versions](CHANGELOG.md).

| Version | Date | L'essentiel |
|---|---|---|
| **V4** | 1er janvier 2027 | Grand Circuit, figures refaites, butters, snowparks, auberge et Logan, 7 langues, installateur |
| V3.1 | 30 décembre 2026 | 24 nouvelles stations, carte du monde, épreuves du jour, avalanches |
| V3 | 30 décembre 2026 | monde semi-réaliste, marche, motoneige, parapente, skieurs et circulation, vestiaire, carnet |
| V2 | 29 décembre 2026 | relief à l'échelle 1, plan peint, neige, eau et forêts refaites |
| V1 | 29 décembre 2026 | premières descentes, six stations |

| V1 | V4 |
|---|---|
| <img src="docs/images/v1.jpg" width="400" alt="La V1 : neige lisse et skieur très simple"> | <img src="docs/images/skicross-depart.jpg" width="400" alt="La V4 : départ d'une course"> |

**Retiré ou remplacé en route** : le relief exagéré de la V1, l'aspect peint du monde de la V2 (gardé pour le
plan), les courants d'air et le décrochage du parapente, les départs lancés et l'ancien système de figures.

## Technologies

| Outil | Rôle |
|---|---|
| [Godot 4.8](https://godotengine.org/) et GDScript | moteur, physique du ski écrite sur mesure, interface |
| Shaders Godot, rendu Vulkan | neige, traces, eau, forêts, ciel |
| Python (NumPy, SciPy, Rasterio, Shapely, PyProj) | fabrication des stations à partir des données ouvertes |
| [Blender](https://www.blender.org/), piloté en Python | modèles 3D : skieur, bâtiments, remontées, arbres, animaux |
| [OpenStreetMap](https://www.openstreetmap.org/) et relevés d'altitude publics | pistes, remontées, bâtiments et relief |
| [Open-Meteo](https://open-meteo.com/) | météo réelle, en option |
| [Inno Setup 7](https://jrsoftware.org/isinfo.php), C# et PowerShell | installateur, lanceur et fabrication du paquet |

```text
configuration de station -> pipeline Python -> fichiers de station -> jeu Godot
                            (hors du jeu)     (relief, pistes, eau)   (lecture seule)
```

Ajouter une station commence par un fichier dans `stations/` : le pipeline fabrique le reste du terrain.

## Développer

Ouvrir le dossier `game/` avec Godot 4.8. Les stations générées sont dans le dépôt, rien à télécharger.

```powershell
git clone https://github.com/mlelanno/ski-game.git
pip install -r pipeline/requirements.txt
python -m pipeline.build markstein     # régénère une station
python -m pipeline.validate            # compare aux chiffres officiels
python -m pytest tests                 # essais des données
godot --headless --path game res://tests/run_tests.tscn       # essais du jeu
powershell -File outils/paquet.ps1 -Godot <godot_console.exe> # zip et installateur (Inno Setup 7)
```

| Dossier | Contenu |
|---|---|
| `game/` | le jeu Godot, ses stations générées et ses essais |
| `pipeline/`, `stations/`, `tests/` | fabrication et contrôle des stations |
| `outils/` | modèles Blender, installateur, traductions, paquet |
| `docs/` | données, validation, crédits et historique |

À lire : [architecture](ARCHITECTURE.md) · [conventions](CONTRIBUTING.md) · [données](docs/DONNEES.md) ·
[écarts avec les chiffres officiels](docs/VALIDATION.md) · [documents de travail](docs/historique/)

## Limites connues

- Les traductions n'ont pas été relues par des personnes dont c'est la langue.
- La compétition a été vérifiée étape par étape par un pilote automatique, pas sur une saison complète.
- À Sierra Nevada, frôler un certain escalier peut faire tomber.
- À Wengen, pousser tout droit contre une gare dans une forte pente bloque l'avancée : il suffit de tourner.
- Deux façades de l'auberge (sud-ouest et nord-ouest) sont supposées, faute de photos.

## Données et crédits

Sons, textures et modèles : [crédits détaillés](docs/CREDITS_V3.md). Les mentions ci-dessous sont aussi dans
l'écran « Crédits » du jeu.

<details>
<summary><b>Sources et licences des données</b></summary>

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

</details>

- Les données ont été transformées : grille, découpage, damage léger.
- **FABDEM interdit tout usage commercial.** Le jeu reste donc gratuit et non commercial.
- Les données dérivées d'OpenStreetMap sont sous ODbL ; celles du jeu sont dans `game/data/stations/`
  ([FAQ de la fondation OSM](https://osmfoundation.org/wiki/Licence/Licence_and_Legal_FAQ)).
- Les marques, modèles et noms cités appartiennent à leurs propriétaires. Le projet n'est lié à aucun d'eux,
  ni aux stations, et n'utilise aucun de leurs fichiers ou logos.
- Le code n'a pas de licence de réutilisation pour le moment.

## In English

Grand Domaine is a free, non-commercial solo ski game for Windows, set in 30 real resorts rebuilt at 1:1 scale
from open data. It features free exploration, a full competition season, tricks and snowparks, snowmobile and
paragliding, and is available in seven languages.

[Download the installer](https://github.com/mlelanno/ski-game/releases/latest/download/GrandDomaine-Installation.exe),
run it and choose where to install the game. It is not signed: if Windows warns you, choose "More info", then
"Run anyway". A Vulkan-capable graphics card is required. This is not a mountain guide: never use it to plan a real outing.
