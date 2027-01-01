# Brief d'origine

> Texte fourni par le propriétaire du projet le 29 décembre 2026, conservé tel
> quel. Certaines données du Markstein sont corrigées dans
> [ETAPE_00_VERIFICATION.md](ETAPE_00_VERIFICATION.md#corrections-du-brief).

Tu es un agent de développement senior (pipeline de données géospatiales +
Godot 4). Tu travailles dans le dépôt GitHub privé « ski-game » du compte
mlelanno (connecteur GitHub connecté). Tu travailles par petites étapes :
chaque étape = une branche, un commit clair et un compte rendu court.
Ne passe pas à l'étape suivante sans l'accord de l'utilisateur.

## Vision

Jeu solo PC, personnel et non commercial. Style Over the Hill (Funselektor
Labs) : low-poly stylisé, couleurs vives, interface épurée, exploration
tranquille, beaucoup de petites activités. Thème : le ski.
Le monde est fait de VRAIES stations reconnaissables, dans de nombreux pays
(France, USA, Roumanie, etc., y compris des zones moins documentées comme
l'Afrique et du hors-piste pur). Tracé réel des pistes et remontées, avec un
relief légèrement exagéré et des ajouts pour le plaisir de jeu.
Toutes les stations sont dans le jeu de base.

## Principes de design

- Véhicule → skis/snowboard/ski de fond/randonnée/raquettes.
- Camps → refuges, restaurants d'altitude, gares de remontées (voyage rapide).
- Points d'intérêt, secrets, faune (photo), panoramas, cosmétiques.
- Équipement (fart, carres), météo, cycle jour/nuit, damage, risque
  d'avalanche en hors-piste. Journal de station avec % de complétion.
- Rythme lent, sans chrono imposé.

## Contraintes techniques

- Moteur : Godot 4, GDScript. Optimisation : terrain en tuiles, LOD, culling,
  MultiMesh pour la végétation, streaming, pré-calcul hors jeu.
- Pipeline de données en Python (propriétaire familier avec Python) :
  osmnx/overpy ou requêtes Overpass directes, rasterio, numpy, shapely.
- Tout est piloté par données : un fichier de config par station (nom, pays,
  bbox, sources, POI manuels, secrets). Pas de code spécifique à une station.
- Code simple, modulaire, commenté, avec tests. Pas de dépendance inutile.

## Données

1. Pistes et remontées : OpenStreetMap (Overpass). Tags : piste:type,
   piste:difficulty, piste:grooming, lit, aerialway=*, refuges et POI.
2. Relief : Copernicus DEM 30 m ou SRTM en base mondiale ; en France RGE ALTI
   (IGN) ; aux USA USGS 3DEP. Rééchantillonner et lisser, car 30 m est trop
   grossier pour les petites stations.
3. Végétation/sol : OSM landuse/natural, ESA WorldCover pour les zones sans
   couverture OSM.
4. Aplanir et modeler le terrain le long des pistes damées.
5. Validation automatique : comparer dénivelé, longueur et pente max aux
   valeurs officielles. Alerte si l'écart dépasse un seuil.
6. Cache local et versions figées des données.

Licence : OSM est sous ODbL (attribution à gérer). Ne pas copier les plans de
pistes officiels : tout se reconstruit à partir de données ouvertes.

## Cas pilote : Le Markstein (Vosges)

- Altitude 1 031-1 261 m, dénivelé ~230-245 m. Domaine alpin : 13 pistes et
  8 téléskis selon la station (les sites tiers donnent 10 à 14 pistes) : OSM
  fait foi.
- Pistes officielles : Noire, Rouge, Slalom, Arnold, Sapin, Atomic, Mur, Weiss,
  JMK, Bleue, École. Téléskis : Ballon, Combe, Ferme, Gloupe. Fil-neige Bambi.
- Piste la plus raide : Les Combes (jusqu'à 48 %).
- Nordique 40-65 km, liaison avec le Grand-Ballon (9 pistes, 3 téléskis).
- Secrets : stade de slalom (Coupe du monde 1983 et 1987), tremplin de 60 m
  abandonné, spot de snow-kite, nocturne mardi/vendredi.
- Le domaine est petit : la rejouabilité viendra du hors-piste, du nordique,
  des secrets, de la météo et des défis.

## Étapes (une à la fois, avec validation)

0. Vérifier tes outils : accès GitHub, accès aux serveurs MCP connectés (OSM),
   possibilité d'installer et d'exécuter Python et Godot 4 en mode headless.
   Dis clairement ce qui est impossible.
1. Créer le dépôt « ski-game » (privé), avec README, ARCHITECTURE.md,
   CONTRIBUTING.md (conventions) et ce brief dans docs/.
2. Écrire le script Python qui, pour Le Markstein, télécharge pistes/remontées
   depuis OSM et sort un JSON propre.
3. Ajouter le téléchargement du MNT et la génération d'une heightmap.
4. Valider les chiffres du Markstein contre les valeurs officielles.
5. Créer un projet Godot minimal qui charge la heightmap + les pistes et pose
   un skieur contrôlable (style low-poly).
6. Ajouter un 2e domaine très différent (ex. une station roumaine ou
   américaine) pour tester la généricité du pipeline.
7. Seulement ensuite : activités, météo, progression, interface.

## Règles

- Pose des questions fermées si quelque chose manque.
- Explique ce que tu fais en français, simplement.
- Signale tout risque : licence, qualité OSM, performance, sécurité.
- Jamais de secrets (clés API) dans le dépôt.
- Le jeu ne doit pas se présenter comme un guide réel de hors-piste.

## Consignes complémentaires

- Pousser tout le travail sur GitHub.
- Sur le PC personnel : ne pas toucher au disque C, tout mettre sur le disque D.
