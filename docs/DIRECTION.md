# V2, direction : « le plan des pistes peint qui prend vie »

Grand Domaine V2 garde les six stations. Ce document fait foi pour tous.
La V3 le complète et l'emporte en cas de contradiction : `docs/historique/V3.md` (le monde 3D devient semi-réaliste).

## 1. Règle non négociable : la réalité

Les pistes, remontées, altitudes, noms, couleurs de difficulté, forêts, lacs et
bâtiments viennent des données réelles. **Personne n'invente, ne déplace, ne
renomme ni n'embellit un tracé.** Le relief est à l'échelle 1 (exagération = 1).
Le style est libre ; la géographie ne l'est pas. Un élément décoratif ajouté
(rocher, buisson, balise) ne doit jamais barrer une piste ni suggérer une piste
qui n'existe pas. S'il manque une donnée, on le dit, on n'invente pas.

## 2. L'idée graphique

Les plans des pistes de montagne étaient peints à la main, à la gouache et à
l'aérographe, avec des ombres bleues franches ; les cartes suisses dessinent les
rochers à la hachure. Le jeu a l'air d'être à l'intérieur d'un de ces plans.
On reprend une technique, jamais une œuvre : aucune copie de plan existant.

Ce que cela veut dire, concrètement :

1. **Trois valeurs franches** (lumière ivoire, demi-teinte, ombre cobalt) dont
   le bord tremble comme un coup de pinceau. Pas de dégradé lisse, pas d'aplat vide.
2. **La neige est la vedette.** Elle porte des volumes : corniches, vagues de vent,
   bosses, traces en creux, cordons rejetés par les carres, velours de la dameuse.
3. **La roche est dessinée** : hachures dans le sens de la pente, deux pigments,
   neige accrochée sur les vires. Géologie différente par station.
4. **Low poly taillé, pas low poly paresseux.** Silhouettes complexes, facettes
   assumées, asymétrie, variantes. Interdits : cône pour un arbre, sphère pour un
   buisson, boîte pour un chalet, objets clonés sans variation.
5. **Pigment sombre et saturé contre neige claire** : sapins vert bouteille, bois
   brûlé, et de rares accents vermillon ou jaune (balises, cabines, tenue).
6. **Une lumière par station** (`Palette.STATIONS`) : on reconnaît la station sur
   une vignette de 200 px.

Références de qualité, sans imiter : `D:\OpenSkiTour\refs` (captures officielles).
On n'extrait et on ne copie aucun modèle ou texture d'un jeu commercial.

## 3. L'expérience propre au jeu

- **Le plan et le monde ne font qu'un.** Ouvrir le plan, c'est prendre de la
  hauteur jusqu'à voir la station comme un plan peint, avec les vraies pistes à
  l'encre ; le fermer, c'est redescendre dans la neige.
- **La journée se dessine.** Tes traces restent sur la montagne et sur le plan.
- **La neige est vivante.** Vent, chute, froid et soleil la changent, et cela
  s'entend, se voit et se ressent sous les skis.
- Aucun PNJ. La montagne est à toi.

## 4. Contrats techniques

| Élément | Contrat |
|---|---|
| `core/palette.gd` | seule source de couleurs (monde et interface) |
| `shaders/gouache.gdshaderinc` | tout shader du monde l'inclut et utilise `gouache_light` |
| Globales de shader | `brush_tex`, `wind`, `snow_cover`, `snow_air`, `night_glow` ; écrites par `sky.gd` seulement |
| `SnowField.sample(x, z)` | profondeur, dureté, humidité ; lu par le skieur et le son |
| `SnowField.carve(...)` | appelé par le skieur ; creuse la neige visible |
| `SkyCycle.wind_at(pos)` | vent local (m/s), `fresh_cm`, `temperature` |
| Modèles | `.glb` dans `game/assets/models/<famille>/`, 1 unité = 1 m, Y en haut, origine au sol, couleurs de sommets (rgb = pigment, a = aptitude à porter la neige) |
| Sources de modèles | scripts Blender dans `outils/blender/`, relançables sans interface |

## 5. Budget (RX 6800, 1920 × 1080, qualité haute)

90 images/s en moyenne, 60 au pire centile ; 4 millions de triangles au plus dans
l'image ; chargement d'une station sous 8 s. Mesure : `tests/perf.tscn`.

## 6. Définition de fini

Tests verts, captures relues sur les six stations, mesure de fluidité faite, pas
d'erreur ni d'avertissement dans la console. On décrit ce qui a été vérifié, et
ce qui ne l'a pas été.

## 7. Leçons de Lonely Mountains (Snow Riders et Downhill)

L'utilisateur adore ces deux jeux, surtout leur graphisme, leur neige et leur eau.
On en reprend des principes, jamais un modèle, une image ou un personnage. Notre
identité reste le plan peint. Captures : `D:\OpenSkiTour\refs\lms_*.jpg` (Snow
Riders), `lmd_*.jpg` (Downhill), planches `planche_lms.jpg` et `planche_lmd.jpg`.

Ce que leurs développeurs expliquent (80.lv, unitycontainer.org) :

1. **Low poly détaillé.** Beaucoup d'objets, chacun plus détaillé que la moyenne
   du genre. Feuilles et branches sont de la vraie géométrie, pas des images plates.
2. **Matière discrète.** Grain fin type papier sur tous les objets, ombre de contact
   peinte dans les sommets, normales mélangées entre facette et lissé, légère
   variation de couleur par objet. C'est ce qui évite le côté plastique.
3. **Palette forte par lieu.** Sol et roche en tons harmonieux, quelques accents vifs.
4. **Le fond compte autant que la piste.** Vues profondes, brume, plans successifs.
5. **Lisible d'un coup d'oeil** à pleine vitesse ; des repères mémorables. Les
   grandes formes d'abord, les détails ensuite.
6. **Physique : vraies forces d'abord** (inertie, traînée, gravité, frottement), puis
   aides et animations par-dessus. Peu de touches. Beaucoup d'essais.
7. **Caméra** qui vise la position future du joueur, sans à-coups.

Ce que leurs captures montrent :

8. **Contraste neige / objets.** Neige riche, modelée, scintillante, ombres longues et
   colorées ; objets à facettes franches posés dessus.
9. **Neige épaisse.** Bord de berge avec une vraie tranche, blocs et poudre projetés
   au virage, sillons, paquets de neige anguleux sur branches et rochers.
10. **Glace et eau profondes.** Turquoise à bleu nuit, réseau de fissures claires, fond
    visible, liseré lumineux au bord, reflet du soleil, écume et embruns en cascade.
11. **Sol habité.** Troncs brisés, souches, herbes, rochers groupés : des petites
    scènes composées, pas un semis régulier.

Limite : eux inventent leurs montagnes ; nous gardons la géographie réelle (chapitre 1).

## 8. Contrat de l'eau

Données : `game/data/<station>/water.bin` (ou à côté des données de la station si elles
sont rangées à plat), en mètres de jeu, écrit par `pipeline/` :

- `lakes` : `name`, `kind` (`lake`, `reservoir`, `pond`), `level` (y), `rings` (anneau
  extérieur puis îles, listes de `[x, z]`) ;
- `streams` : `name`, `kind` (`river`, `stream`), `width` (m), `line` (liste de
  `[x, y, z]`, de l'amont vers l'aval), `intermittent` ;
- `falls` : `name`, `top` et `bottom` (`[x, y, z]`), `width`.

Tout vient d'OpenStreetMap. Fichier absent ou vide : le jeu fonctionne sans eau.

Code : `world/water.gd` (`class_name Water`), créé par `world.gd` sous le nom `water` :

- `Water.surface_at(x, z) -> Water.Surface` : `kind` (`NONE`, `ICE`, `THIN`, `OPEN`),
  `height` (y), `thickness` (m de glace), `flow` (Vector2, m/s) ;
- `Water.touch(pos, velocity, weight)` : appelé par le skieur ; fissures, rides, gerbes ;
- `Water.touched` : signal vers le son (`kind`, `strength`, `pos`).
