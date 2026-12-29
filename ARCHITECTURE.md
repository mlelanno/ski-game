# Architecture

Ce document décrit la cible. Les dossiers sont créés à l'étape qui en a besoin.

## Principe

Deux programmes séparés, reliés uniquement par des fichiers :

```text
config de station -> pipeline Python -> fichiers de station -> jeu Godot
                     (hors jeu)         (JSON + heightmap)     (lecture seule)
```

- Le pipeline télécharge, nettoie, modèle et valide. Il fait tout le calcul lourd.
- Le jeu ne télécharge rien et ne connaît aucune station en particulier.
- Ajouter une station = ajouter un fichier de config, jamais du code.

## Dossiers prévus

```text
stations/           une config par station                  (étape 2)
pipeline/           code Python                            (étape 2)
tests/              tests du pipeline, sans réseau         (étape 2)
data/cache/         téléchargements bruts, hors Git        (étape 2)
data/stations/      résultats versionnés par station       (étape 2)
game/               projet Godot 4                         (étape 5)
docs/               brief et comptes rendus d'étape
```

## Étapes du pipeline

1. Lire la config : nom, pays, bbox, sources, POI manuels, secrets.
2. Télécharger OSM et le relief, avec cache local.
3. Nettoyer : fusionner les tronçons d'une même piste, normaliser les tags.
4. Projeter en mètres dans un repère local propre à la station.
5. Rééchantillonner et lisser le relief, puis l'aplanir le long des pistes damées.
6. Valider dénivelé, longueur et pente max contre les valeurs officielles.
7. Exporter le JSON et la heightmap.

L'exagération du relief est appliquée après la validation, sinon les chiffres
comparés seraient faux.

## Choix retenus

| Sujet | Choix | Raison |
|---|---|---|
| OSM | requêtes Overpass directes | moins de dépendances qu'osmnx, tags complets |
| Pannes Overpass | liste de serveurs, essayés dans l'ordre | 3 serveurs sur 4 en erreur à l'étape 0 |
| Reproductibilité | date des données OSM et sources notées dans chaque sortie | résultats figés et comparables |
| Relief en France | RGE ALTI plutôt que Copernicus | terrain nu à 1 ou 5 m, contre une surface à 30 m qui inclut arbres et bâtiments |
| Noms de pistes | OSM, corrigés au besoin dans la config | pas de copie du plan officiel |

## Performance (à partir de l'étape 5)

Terrain en tuiles avec LOD et chargement progressif, MultiMesh pour les arbres,
culling, et pré-calcul dans le pipeline plutôt que dans le jeu.

## Risques suivis

| Risque | Réponse |
|---|---|
| Données OSM incomplètes ou fausses | validation automatique et compléments dans la config |
| Relief à 30 m trop grossier hors France et USA | lissage, et qualité indiquée par station |
| Copernicus est un modèle de surface : bosses au-dessus des forêts | filtrage à prévoir, à mesurer à l'étape 6 |
| Terrain trop lourd en jeu | tuiles et LOD dès le premier prototype |
| Confusion avec un vrai guide de hors-piste | avertissement dans le README et au lancement du jeu |
