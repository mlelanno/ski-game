# V2, direction : « le plan des pistes peint qui prend vie »

Grand Domaine V2 garde les six stations. Ce document fait foi pour tous.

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
