# Étape 0 : vérification des outils

Vérifié le 29 décembre 2026, dans l'environnement cloud de l'agent.

## Outils

| Outil | Résultat |
|---|---|
| GitHub (`mlelanno`) | accès en lecture et écriture |
| Python 3.14.8 | fonctionne ; rasterio, shapely, pyproj, numpy, osmnx, overpy et pytest s'installent et se chargent |
| Godot 4.8 stable, headless | fonctionne, script GDScript exécuté |
| Serveur MCP OpenStreetMap | aucun connecté ni trouvé : appels directs à Overpass |
| Overpass | `overpass.private.coffee` répond ; `overpass-api.de`, `kumi.systems` et `maps.mail.ru` en erreur 502/504 ce jour-là |
| API OpenStreetMap | fonctionne, utilisable en secours sur de petites zones |
| IGN, Copernicus, USGS, WorldCover | accessibles sans clé |
| PC Windows | en ligne, mais l'accès local n'est pas activé dans l'application Perplexity |

Limite : le mode headless vérifie les scripts et le chargement des scènes. Le
rendu, la fluidité et les sensations de glisse devront être jugés sur le PC.

## Corrections du brief

`BRIEF.md` est conservé tel quel. Les points ci-dessous le remplacent.

### Noms des pistes

Les noms Noire, Rouge, Slalom, Arnold, Sapin, Atomic, Mur, Weiss, JMK, Bleue et
École, ainsi que les téléskis Ballon, Combe, Ferme, Gloupe et le fil-neige Bambi,
sont ceux du **Grand-Ballon**, pas du Markstein
([plan de la station](https://www.lemarkstein.net/files/4615/4219/5686/PLAN_COMPLET_DES_PISTES_MARKSTEIN_GRAND-BALLON.pdf)).

Les 13 pistes du Markstein
([plan de secours 2023/2024](https://www.ville-soultz.fr/wp-content/uploads/2023/12/20231213-CM-Annexes.pdf))
sont toutes dans OSM :

| Couleur | Pistes |
|---|---|
| Verte | Grenouillère 1, 2 et 3 |
| Bleue | Bichettes, Tremplin 1, Steinlebach, Les Crêtes, Les Chaumes |
| Rouge | Tremplin 2, Fédérale |
| Noire | Charton, Stade de slalom, La Combe (« Les Combes » dans OSM) |

OSM contient aussi les 8 téléskis, le fil-neige Bambi Kid, une piste « Liaison »
et un snowpark. 70 tronçons nordiques n'ont pas de nom.

### Dénivelé

Le brief indique 230 à 245 m. Un site tiers qui s'appuie sur OSM et le registre
des remontées donne [169 m, de 1 032 à 1 201 m](https://skiradar.fr/stations/le-markstein/domaine).
L'écart sera tranché à l'étape 4 avec le relief IGN.
