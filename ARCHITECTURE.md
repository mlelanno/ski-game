# Architecture

Ce document décrit la structure générale, posée avec la V1 et toujours en place en V4.
Les nouveautés de chaque version sont dans le [journal des versions](CHANGELOG.md).

## Principe

Deux programmes séparés, reliés uniquement par des fichiers :

```text
config de station -> pipeline Python -> fichiers de station -> jeu Godot
                     (hors jeu)         (JSON + heightmap)     (lecture seule)
```

- Le pipeline télécharge, nettoie, modèle et valide. Il fait tout le calcul lourd.
- Le jeu ne télécharge rien et ne connaît aucune station en particulier.
- Ajouter une station = ajouter un fichier de config, jamais du code.

## Dossiers

```text
stations/              une config par station
pipeline/              code Python : téléchargement, relief, réseau, validation, sons
tests/                 tests des données générées, sans réseau
data/cache/            téléchargements bruts, hors Git
game/data/stations/    stations générées, lues par le jeu
game/core/             données de station, sauvegarde, commandes
game/world/            terrain, forêts, remontées, villages, ciel, objets
game/player/           physique du ski, modèle animé, caméra, neige projetée
game/activities/       épreuves, Grand Circuit, concours, stade, objectifs, objets, secours
game/ui/               menu, affichage en jeu, carte, écrans
game/tests/            tests du jeu et captures automatiques
```

## Étapes du pipeline

1. Lire la config : nom, pays, bbox, sources, POI manuels, secrets.
2. Télécharger les données OSM et le relief, avec cache local.
3. Nettoyer : fusionner les tronçons d'une même piste, normaliser les tags.
4. Projeter en mètres dans un repère local propre à la station.
5. Rééchantillonner et lisser le relief, puis l'aplanir le long des pistes damées.
6. Valider dénivelé, longueur et pente max contre les valeurs officielles.
7. Exporter le JSON et la heightmap.

Le relief reste à l'échelle 1 : rien n'est étiré, la configuration le refuse.

## Choix retenus

| Sujet | Choix | Raison |
|---|---|---|
| Pistes et remontées | données OSM brutes, lues par Overpass | chaque tronçon de piste est gardé et comparable à OSM |
| Glisse | physique écrite dans `skier.gd`, sans moteur physique | testable sans affichage, même résultat à 30 ou 120 images/s |
| Pannes Overpass | liste de serveurs, essayés dans l'ordre | 3 serveurs sur 4 en erreur à l'étape 0 |
| Reproductibilité | date des données OSM et sources notées dans chaque sortie | résultats figés et comparables |
| Relief en France | LiDAR HD de l'IGN plutôt que Copernicus | terrain nu mesuré au laser, contre une surface à 30 m qui inclut arbres et bâtiments |
| Noms de pistes | OSM, corrigés au besoin dans la config | pas de copie du plan officiel |

## Performance

- Terrain : dalles de 16 x 16 carrés choisies selon la distance (CDLOD), relief
  lu par le shader. Une seule instruction de dessin.
- Forêts : positions stockées dans une texture, trois niveaux de détail, une
  plage par essence.
- Bâtiments regroupés par carré de 512 m, objets masqués au-delà d'une distance.
- Chargement dans un fil séparé. Une station entière tient en mémoire : le
  chargement progressif n'est pas nécessaire à cette taille.

## Risques suivis

| Risque | Réponse |
|---|---|
| Données OSM incomplètes ou fausses | validation automatique et compléments dans la config |
| Relief à 30 m trop grossier hors France et USA | lissage, et qualité indiquée par station |
| Copernicus est un modèle de surface : bosses au-dessus des forêts | pistes aplanies ; relief encore visible en forêt à Niseko et Poiana Brașov |
| Terrain trop lourd en jeu | tuiles et LOD dès le premier prototype |
| Confusion avec un vrai guide de hors-piste | avertissement dans le README et au lancement du jeu |
