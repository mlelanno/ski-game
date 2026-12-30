# Données des stations

Règle : rien n'est inventé, déplacé, renommé ni étiré. Ce qui manque est signalé dans les données.
Les écarts mesurés sont dans [VALIDATION.md](VALIDATION.md).

## Refaire les stations

```
python -m pipeline.build                # toutes les stations, puis docs/VALIDATION.md
python -m pipeline.build niseko         # une seule
python -m pipeline.validate --reference # refait aussi les témoins des tests
python -m pytest tests
```

Les sources brutes sont gardées dans `D:/OpenSkiTour/cache-donnees` (ou `OPENSKITOUR_CACHE`), hors du dépôt.
Pour reprendre OSM à jour, effacer les fichiers `.json` du dossier de la station. Si la zone (`bbox`) change, effacer tout son dossier.
Les témoins de `tests/reference` ne se refont que lorsqu'on change volontairement de source ou de zone.

## Relief

| Station | Source | Pas d'origine | Maille du jeu | Licence |
|---|---|---|---|---|
| Tignes – Val d'Isère | [LiDAR HD (IGN)](https://geoservices.ign.fr/lidarhd), complété côté italien par le laser de la [Vallée d'Aoste via Mapterhorn](https://mapterhorn.com/attribution) | lu à 2 m | 6 m | Licence Ouverte 2.0 ; CC BY 4.0 |
| Zermatt – Cervinia | [swissALTI3D](https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d), complété côté italien comme ci-dessus | 2 m | 6 m | données ouvertes swisstopo, source à citer ; CC BY 4.0 |
| Jackson Hole | [3DEP (USGS)](https://www.usgs.gov/3d-elevation-program) | lu à 2 m | 5 m | domaine public |
| Poiana Brașov | [FABDEM V1-2](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 5 m | **CC BY-NC-SA 4.0 : usage non commercial seulement** |
| Niseko | [tuiles laser DEM1A (GSI)](https://maps.gsi.go.jp/development/ichiran.html), puis DEM5 et DEM10B dans les trous | 1 m | 5 m | conditions GSI, crédit obligatoire |
| Le Markstein | [LiDAR HD (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 4 m | Licence Ouverte 2.0 |
| Chamonix – Brévent et Flégère | [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 5 m | Licence Ouverte Etalab 2.0 |
| Val Thorens | [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 6 m | Licence Ouverte Etalab 2.0 |
| Alpe d'Huez | [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 6 m | Licence Ouverte Etalab 2.0 |
| La Bresse – Hohneck | [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 4 m | Licence Ouverte Etalab 2.0 |
| Kitzbühel – Hahnenkamm | [MNT laser 1 m d'Autriche (BEV) (via Mapterhorn)](https://mapterhorn.com/attribution) | 1 m | 5 m | CC BY 4.0 |
| Val Gardena | [MNT laser 2,5 m de la province de Bolzano (via Mapterhorn)](https://mapterhorn.com/attribution) | 2,5 m | 6 m | CC0 |
| Wengen – Kleine Scheidegg | [swissALTI3D 2 m (swisstopo)](https://www.swisstopo.admin.ch/fr/modele-altimetrique-swissalti3d) | 2 m | 6 m | données ouvertes swisstopo, source à citer |
| Grand Tourmalet | [LiDAR HD, MNT (IGN)](https://geoservices.ign.fr/lidarhd) | lu à 2 m | 6 m | Licence Ouverte Etalab 2.0 |
| Åre | [Markhöjdmodell 1 m (Lantmäteriet) (via Mapterhorn)](https://mapterhorn.com/attribution) | 1 m | 5 m | CC0 |
| Hemsedal | [MNT laser 1 m de Norvège (Kartverket) (via Mapterhorn)](https://mapterhorn.com/attribution) | 1 m | 4 m | CC BY 4.0 |
| Glencoe Mountain | [LiDAR for Scotland 1 m (Scottish Government) (via Mapterhorn)](https://mapterhorn.com/attribution) | 1 m | 4 m | Open Government Licence |
| Sierra Nevada | [MNT laser d'Espagne, 0,5 à 2 m (IGN-CNIG) (via Mapterhorn)](https://mapterhorn.com/attribution) | 0,5 à 2 m | 5 m | CC BY 4.0 |
| Gudauri | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 6 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Afriski Mountain Resort | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 4 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Whistler Blackcomb | [HRDEM laser 2 m (Ressources naturelles Canada) (via Mapterhorn)](https://mapterhorn.com/attribution) | 2 m | 6 m | Licence du gouvernement ouvert, Canada |
| Mont-Tremblant | [HRDEM laser 2 m (Ressources naturelles Canada) (via Mapterhorn)](https://mapterhorn.com/attribution) | 2 m | 4 m | Licence du gouvernement ouvert, Canada |
| Aspen Mountain et Highlands | [3DEP (USGS)](https://www.usgs.gov/3d-elevation-program) | lu à 2 m | 5 m | domaine public |
| Valle Nevado – La Parva – El Colorado | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 5 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Cerro Catedral | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 5 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Hakuba – Happo, 47 et Goryu | [DEM1A laser 1 m (GSI)](https://maps.gsi.go.jp/development/ichiran.html) | 1 m | 5 m | conditions GSI, crédit obligatoire |
| Yongpyong | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 5 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Shymbulak | [FABDEM V1-2 30 m](https://data.bris.ac.uk/data/dataset/s5hqmjcdj8yo2ibzi9b4ew3sn) | 30 m | 5 m | CC BY-NC-SA 4.0 (usage non commercial) |
| Cardrona | [New Zealand LiDAR 1m DEM (LINZ) (via Mapterhorn)](https://mapterhorn.com/attribution) | 1 m | 4 m | CC BY 4.0 |
| Thredbo | [NSW 5 m Elevation (Spatial Services NSW)](https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_5M_Elevation/ImageServer) | 5 m | 5 m | CC BY 4.0 |

« Pas d'origine » est celui de la source. Les tuiles Mapterhorn sont lues au zoom 15, soit quelques mètres par pixel selon la latitude : le détail sous cette taille est perdu.

La part exacte de chaque source est dans `relief_sources` de `station.json`.
Les montagnes lointaines viennent de [Copernicus GLO-30](https://spacedata.copernicus.eu/collections/copernicus-digital-elevation-model) ; les forêts, la neige et la glace d'ESA WorldCover.

**Sept stations n'ont qu'un relief à 30 m (FABDEM) : Poiana Brașov, Gudauri, Afriski, Valle Nevado, Cerro Catedral, Yongpyong et Shymbulak.** Ce sont les moins fines, et l'usage non commercial s'y applique.

Pour Poiana Brașov : Le portail roumain ([ANCPI](https://geoportal.ancpi.ro/)) est en reconstruction : le MDT v3 n'était pas téléchargeable.
FABDEM décrit le sol sans les arbres, mais à 30 m : talus, chemins et petits ravins n'y sont pas. Pour un usage commercial,
remplacer `fabdem` par `copernicus` dans `stations/poiana_brasov.json` : ce relief contient alors une partie de la hauteur des arbres.

### Seuls écarts voulus au relief source

- **Damage** : les petites bosses en travers sont lissées sur 6 m, de 0,5 m au plus. L'écart est nul sur l'axe : le profil en long est le vrai.
  Pistes non damées, itinéraires et noires au damage inconnu ne sont pas touchés.
- **Lacs** : le sol passe 0,5 m sous le niveau de l'eau.
- **Arrondi** à 1,5 cm pour la taille des fichiers.

Il n'y a plus d'exagération verticale (la configuration la refuse) ni de tremplin inventé (`kickers` reste vide). Les snowparks réels sont des zones de `areas`.

## Pistes et remontées

Source : [OpenStreetMap](https://www.openstreetmap.org/copyright), licence ODbL, © les contributeurs d'OpenStreetMap.

- Toutes les voies `piste:type=downhill` et liaisons de la zone sont reprises. Une entrée = un nom et une couleur ; `osm` liste les voies d'origine.
- Le tracé garde les points d'OSM à 0,4 m près. Il est coupé à 2 m du bord de la carte.
- Couleurs selon le pays : `easy` est bleue dans les Alpes, verte en Amérique du Nord et au Japon ; `intermediate` est rouge en Europe et au Japon, bleue en Amérique. `freeride` devient un itinéraire non damé.
- Largeur : surface dessinée dans OSM, sinon balise, sinon **estimation** (`width_source: "estimee"`) : 26 à 34 m selon la couleur, 8 m sur une route ou un chemin.
- Pylônes : positions OSM quand elles existent. Leur hauteur n'est jamais dans OSM : elle est calculée pour dégager le câble.
- Voies de croisement des funiculaires : une seule voie est gardée.

### Champs ajoutés (aucun n'a été renommé)

| Où | Champs |
|---|---|
| `pistes` | `ref`, `name_local`, `difficulty_osm`, `difficulty_unknown`, `groomed` (absent = inconnu), `grooming_osm`, `width_m`, `width_source`, `lit`, `gladed`, `osm` |
| `lifts` | `osm`, `osm_ids`, `detachable`, `bubble`, `heating`, `capacity_h`, `duration_min`, `pylons` (`osm`, `partiels`, `estimes`, `aucun`), `tunnel_m`, `summer_only`, `cut_m` |
| `buildings` | 7e valeur : usage (0 inconnu, 1 habitation, 2 hôtel ou appartements, 3 grange ou cabane, 4 église, 5 commerce, industrie ou gare) |
| racine | `areas` (surfaces de piste et snowparks), `relief_sources` |

### Ce que le jeu ajoute et qui n'est pas dans OSM

Portes de slalom, secrets, animaux et position de chaque arbre sont des éléments de jeu, placés sans modifier les pistes ni le relief.

## Eau

`water.json` suit le contrat du chapitre 8 de DIRECTION.md. Hauteurs : altitude réelle moins `base_alt`.

- Lac : niveau plat pris sur le relief. Une retenue basse le jour du relevé laser reste basse.
- Cours d'eau : il descend toujours vers l'aval. Parties en tunnel ou sous buse retirées. Largeur souvent estimée (`width_estimated`).
- `crossings` : croisements avec les pistes. OSM ne dit pas toujours s'il y a un pont.

## Limites connues

- Domaines partiels : Val Thorens, L'Alpe d'Huez, Kitzbühel, Val Gardena, Wengen et Åre ne montrent que le cœur d'un domaine plus grand. Leurs totaux de pistes et de remontées ne se comparent donc pas au domaine complet.
- Une piste coupée par le bord de la carte est dessinée, mais ne sert ni de départ, ni de slalom, ni d'objectif. Une remontée dont une gare tombe près du bord est retirée.
- Afriski n'a qu'une piste et deux téléskis dans OSM, sans aucun nom : la piste s'appelle « Piste sans nom » dans le jeu.
- Chiffres officiels des 24 stations ajoutées : lus surtout sur l'annuaire skiresort.info, pas sur le site de chaque station. L'adresse exacte est dans `official.sources`.
- Climat, essences des forêts et couleurs des remontées des stations ajoutées : plausibles pour la région, pas relevés.
- Beaucoup de pistes n'ont ni nom, ni damage, ni surface dans OSM : voir le tableau de VALIDATION.md. Une difficulté absente est affichée bleue et porte `difficulty_unknown`.
- La carte de Zermatt s'arrête avant Valtournenche : le télésiège Motta et cinq pistes (Motta, Rientro 1, Reine Bianche, Chateau, Crot) y sont coupés au bord sud.
- Le jeu repousse le skieur dans les 90 derniers mètres de la carte : les zones laissent cette marge autour des pistes entières.
- Bâtiments : rectangles au plus près de l'emprise d'OSM. Quelques vrais bâtiments touchent l'axe d'une piste dans OSM ; ils sont gardés. Un toit sans murs ou un pont au-dessus d'une piste n'est pas repris.
- Les glaciers bougent : leur altitude est celle du jour du relevé.
- Ce jeu n'est pas un outil de navigation en montagne.
