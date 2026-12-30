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
- `traverse` : compte les exemplaires dont au moins un quart de la partie pleine, entre les genoux et la tête, n'arrête personne.

## Ce que l'outil ne voit pas

Animations (bras, sièges en mouvement, portes), matières et couleurs, neige étirée sur les parois, raccords entre tuiles du terrain,
versions lointaines des arbres et des bâtiments, textes coupés, et tout ce qui est laid sans être faux. Les planches servent à cela.
