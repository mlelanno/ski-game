# Audit V3 : état des lieux

Base contrôlée : `f8dabd8` (avant les corrections de la V3). Rien n'est réparé ici, tout est mesuré ou regardé.

## Refaire l'audit

```
powershell -File game\tests\audit_tout.ps1 -Stations markstein -Etapes monde,images,skieur
```

Depuis une autre branche : `git checkout v3/controle -- game/tests/audit_*` (sans commiter ces fichiers), puis la même commande.
Résultats dans `D:\OpenSkiTour\venv-tmp\audit\<dossier de travail>`.

| Étape | Ce qu'elle fait | Regarder |
| --- | --- | --- |
| `modeles` | géométrie de chaque module de chaque .glb (`-Motif` filtre) | `modeles\modeles.md` |
| `planches` | chaque module sous quatre angles, skieur à côté (`-Familles bati,objets`) | `planches\*.jpg` |
| `monde` | tous les exemplaires réels d'une station, relus dans les MultiMesh | `monde_<station>.txt`, `monde\<station>\defauts.json` |
| `images` | deux vues des cas les plus nets de chaque défaut (`-Familles volant,croise`) | `images\*.jpg` |
| `assemblages` | un échantillon de bâtiments, gares, pylônes, véhicules, terrasses, panneaux, ponts | `images\assemblages_*.jpg` |
| `skieur` | un vrai skieur lancé sur chaque type d'objet à 5, 40 et 100 km/h | `skieur_<station>.json` |

Familles de `monde` : `volant` (morceau que rien ne porte), `pied` (bas au-dessus de la neige), `deborde`, `terrain` (neige dans
l'objet), `enfoui`, `croise` (deux objets mêlés, mesure en m² de contact), `vehicule`, `cable`, `piste` (mètres à l'intérieur du bord),
`traverse`, `invisible`, `texte`, `foret`, `eau`.

## Lire les nombres sans se tromper

- `foret : rochers ou souches imbriqués` : amas voulus, vérifiés à l'image. Ce n'est pas un défaut.
- `piste` : portes, fanions et jalons de slalom y sont normalement.
- `volant` : un téléphérique garé au milieu de sa ligne n'est pas un défaut.
- « Faces inversées » des modèles : sans effet tant que le shader dessine les deux côtés.
- `traverse` : compte les exemplaires dont plus du tiers de la partie pleine, entre les genoux et la tête, n'arrête personne.

## Ce que l'outil ne voit pas

Animations (bras, sièges en mouvement, portes), matières et couleurs, neige étirée sur les parois, raccords entre tuiles du terrain,
versions lointaines des arbres et des bâtiments, textes coupés, et tout ce qui est laid sans être faux. Les planches servent à cela.

## État des lieux

Base `f8dabd8`. Les nombres comptent les exemplaires signalés par l'outil ; « vu » veut dire confirmé sur une image.

| | Markstein | Poiana | Niseko | Jackson | Tignes | Zermatt | Total |
| --- | --- | --- | --- | --- | --- | --- | --- |
| pièces posées | 9 051 | 94 390 | 316 277 | 144 806 | 202 004 | 334 517 | 1 101 045 |
| objets | 878 | 1 493 | 7 348 | 5 341 | 16 515 | 16 816 | 48 391 |
| positions de véhicules | 9 116 | 20 882 | 61 240 | 34 644 | 153 818 | 162 831 | 442 531 |
| végétaux et rochers | 1 765 219 | 4 187 632 | 6 188 432 | 3 579 073 | 1 968 941 | 2 474 252 | 20 163 549 |
| `volant` | 20 | 59 | 152 | 84 | 4 503 | 337 | 5 155 |
| `pied` | 51 | 36 | 242 | 73 | 659 | 1 903 | 2 964 |
| `deborde` | 0 | 0 | 22 | 121 | 3 341 | 0 | 3 484 |
| `terrain` | 1 | 5 | 18 | 8 | 31 | 30 | 93 |
| `enfoui` | 33 | 382 | 229 | 344 | 1 668 | 4 940 | 7 596 |
| `croise` | 56 | 137 | 666 | 109 | 1 122 | 1 074 | 3 164 |
| `vehicule` | 7 | 34 | 132 | 99 | 393 | 378 | 1 043 |
| `texte` | 0 | 6 | 6 | 4 | 10 | 23 | 49 |
| `piste` | 270 | 303 | 1 392 | 1 107 | 6 103 | 5 480 | 14 655 |
| `traverse` | 17 151 | 26 106 | 41 901 | 38 196 | 33 004 | 63 278 | 219 636 |
| `invisible` | 0 | 0 | 0 | 0 | 0 | 5 | 5 |
| `eau` | 629 | 854 | 1 539 | 573 | 2 400 | 2 163 | 8 158 |
| `foret` hors amas | 6 | 8 | 161 | 54 | 136 | 101 | 466 |

La liste de `traverse` est coupée à 3 000 exemplaires par type de végétal : le total réel est plus haut.

### Ce que le skieur traverse

Un vrai skieur lancé à 5, 40 et 100 km/h, 36 669 passages dans les six stations. Nombre d'exemplaires traversés à chaque vitesse :

| Objet | Exemplaires | 5 km/h | 40 km/h | 100 km/h |
| --- | --- | --- | --- | --- |
| **Remontées** | | | | |
| `fut_teleski` | 102 | 101 | 94 | 85 |
| `fut_tube` | 113 | 113 | 92 | 75 |
| `fut_gros` | 105 | 105 | 83 | 63 |
| `fut_treillis` | 38 | 38 | 25 | 19 |
| `gare_siege` | 70 | 69 | 68 | 67 |
| `gare_fixe` | 54 | 54 | 52 | 51 |
| `gare_teleski` | 34 | 32 | 32 | 30 |
| `retour_teleski` | 34 | 33 | 32 | 31 |
| `gare_ouverte` | 9 | 8 | 9 | 8 |
| `gare_cabine` | 48 | 5 | 5 | 4 |
| `gare_tram` | 26 | 6 | 4 | 4 |
| `gare_funi` | 16 | 1 | 1 | 0 |
| `cabane` | 110 | 17 | 16 | 15 |
| `portillons` | 72 | 71 | 71 | 70 |
| `matelas` | 139 | 139 | 134 | 115 |
| `panneau_gare` | 101 | 88 | 88 | 84 |
| `tapis` | 40 | 40 | 39 | 34 |
| `tapis_bout` | 48 | 46 | 45 | 43 |
| `voie` | 40 | 40 | 28 | 17 |
| `viaduc` | 23 | 23 | 4 | 3 |
| **Villages** | | | | |
| `hall` | 116 | 113 | 111 | 105 |
| `deck` | 77 | 76 | 76 | 76 |
| `deck_rambarde` | 77 | 77 | 77 | 76 |
| `clocher` | 33 | 23 | 23 | 21 |
| `portail` | 20 | 16 | 17 | 15 |
| `mar_porte` | 33 | 20 | 19 | 17 |
| `zer_porte` | 32 | 19 | 16 | 15 |
| `nis_porte` | 18 | 14 | 14 | 14 |
| `poi_porte` | 35 | 28 | 28 | 28 |
| `jac_porte` | 33 | 28 | 28 | 28 |
| `mar_grange` | 36 | 4 | 3 | 1 |
| `corps` | 178 | 20 | 20 | 21 |
| `socle` | 157 | 24 | 30 | 34 |
| `vitrine` | 118 | 77 | 48 | 41 |
| `toit_pignon_lauze` | 55 | 52 | 37 | 29 |
| **Décor** | | | | |
| `lampadaire` | 92 | 92 | 92 | 90 |
| `ratelier` | 141 | 123 | 121 | 113 |
| `banc_a` | 82 | 82 | 81 | 76 |
| `banc_b` | 85 | 85 | 85 | 78 |
| `table_ronde` | 83 | 83 | 83 | 83 |
| `table_bancs` | 84 | 84 | 84 | 82 |
| `tonneau` | 87 | 87 | 87 | 86 |
| `brasero` | 64 | 64 | 64 | 64 |
| `parasol_ferme` | 77 | 77 | 77 | 77 |
| `dameuse` | 29 | 22 | 21 | 18 |
| `enneigeur_canon` | 111 | 38 | 40 | 36 |
| `enneigeur_perche` | 94 | 18 | 20 | 19 |
| `plan_pistes` | 74 | 6 | 8 | 7 |
| `barriere` | 86 | 86 | 84 | 81 |
| `filet` | 80 | 75 | 40 | 21 |
| `oratoire` | 28 | 28 | 27 | 26 |
| `croix_sommet` | 28 | 27 | 19 | 12 |
| **Souples exprès, selon le lot décor** | | | | |
| `balise_g` | 120 | 116 | 109 | 90 |
| `balise_d` | 120 | 116 | 109 | 96 |
| `jalon` | 80 | 79 | 72 | 66 |
| `bambou` | 60 | 57 | 33 | 24 |
| `fanions` | 71 | 71 | 62 | 59 |
| `porte` | 180 | 180 | 170 | 132 |
| **Forêt et rochers** | | | | |
| `chablis` | 179 | 100 | 99 | 90 |
| `tronc_couche_a` | 180 | 113 | 123 | 105 |
| `tronc_couche_b` | 179 | 90 | 101 | 85 |
| `roc_calcaire_c` | 79 | 51 | 53 | 49 |
| `roc_schiste_c` | 40 | 21 | 22 | 19 |
| `roc_gneiss_c` | 60 | 34 | 35 | 32 |
| `eboulis_calcaire_b` | 80 | 78 | 65 | 50 |
| `eboulis_gneiss_b` | 60 | 57 | 43 | 35 |

Tous les arbres sur pied essayés arrêtent le skieur (1 964 exemplaires, aucune traversée), comme les souches, les chandelles et les motoneiges.
Un même type de rocher ou de bâtiment n'est traversé que par endroits : le volume est plus petit que la forme visible.

### Poses

- Remontées dans les bâtiments : 12 gares de télésiège, 8 de télécabine, 7 de téléphérique, 6 de funiculaire et 32 cabanes mêlées à un bâtiment. Vu à
  Niseko (-251, 644, -804) et (4268, 99, -4375), à Jackson (3397, 111, 790), à Poiana (-302, 378, -824).
- Pylônes de deux lignes encastrés. Vu à Niseko (964, 279, -411) et (632, 374, -572), au Markstein (163, 642, -463).
- Lignes qui traversent un bâtiment. Vu à Niseko (-216, 211, 1902), le câble entre par le toit d'un hôtel ; mesuré à Zermatt (716, 1475, 611)
  et (485, 871, -2118), à Tignes (893, 300, -248).
- Bâtiments encastrés : 2 419 paires, la plus grande à Tignes (1213, 288, -500).
- Loggias de Tignes : 4 145 ont un poteau détaché de la façade, 3 336 un bord sans mur derrière.
- Terrasses et mobilier dans les murs : 108 terrasses, 30 tonneaux, 15 tables ; parasols à travers les tables : 122.
- Congères : 2 016 dont un bord est en l'air ; vues à Niseko, ce sont des bandes blanches plates posées sur la pente.
- Murs invisibles : les cinq sont à Zermatt. Le bâtiment est enfoui côté amont, mais son volume n'a pas de limite de hauteur et arrête le skieur
  au-dessus de la neige. Exemples : (1284, 2375, 4249), (4472, 822, -4372), (958, 1573, 1471).
- Tapis presque enfouis à Niseko : vus, pas détectés par l'outil.

### Modèles

583 modules sur 583 dans 145 fichiers .glb, 368 planches regardées. Défauts principaux : jour de 0,22 m sous le toit des cabanes, coin ouvert des
gares de télécabine et de téléphérique, faces confondues (gare de téléphérique 20,9 m², dameuse 13,8, gare de funiculaire 8,9, plan des pistes 7,1),
portail sans face arrière, loggias et couronnes de Tignes, congères et disques de neige plats, feuilles d'arbustes flottantes.
Les listes « morceaux retournés » et « faces voisines de sens opposé » ne sont pas des trous visibles : bâti, objets, véhicules, arbres et faune sont
affichés des deux côtés. Elles ne comptent que si « faces contre leur normale » est aussi levé.
Sur v3/decor `5f1dc67`, les faces confondues du plan des pistes tombent à 0,01 m² et celles de la dameuse à 0,08 m² (remesuré).
Le skieur n'a pas été jugé : il est en cours de réfection.

### Eau

5 451 bassins isolés de moins de 30 m, 1 961 berges en l'air (jusqu'à 13,72 m à Zermatt (-267, 510, -3396)), 722 torrents au fond d'une fosse de
plus de 2 m, 23 torrents et un lac au-dessus du sol.
