# Crédits de la V3

Réunit les fiches de `docs/credits/`. Le même contenu est résumé dans le jeu, page « Données et crédits ».

## Décor : sources

Aucun fichier 3D, aucune texture et aucun logo externe : tous les modèles sortent de `outils/blender/objets.py`, `engins.py` et `faune.py`. Les engins reprennent les cotes publiées par leur constructeur ; le nom est écrit en lettres. Les teintes sont les nôtres, non relevées sur une source. La présence d'un modèle précis dans une station n'est pas affirmée, sauf à Tignes pour la PistenBully 600.

- Kässbohrer PistenBully 600 : https://www.pistenbully.com/_Resources/Persistent/a/d/e/a/adea8fe982df39c4405fc6c78136c6e9bd7124fa/Datenblatt_PistenBully_600_EN_AWB.pdf
- TechnoAlpin TT10 : https://www.technoalpin.com/en/snow-guns/fan-guns/tt10/
- TechnoAlpin TL8 : https://www.technoalpin.com/en/snow-guns/snow-lances/tl8/
- Ski-Doo Skandic SE : https://ski-doo.brp.com/us/en/models/snowmobiles/utility/skandic.html
- Dameuses de Tignes, dont onze PistenBully 600 : https://www.materielagricole.info/passion/article/728419/venez-faire-un-tour-en-dameuse-a-tignes

## Crédits : motoneige et parapente

Chaque licence a été lue sur la page du fichier. Modifications : coupe, filtrage, retrait du souffle, niveau, fondus croisés, conversion en OGG. Les prises de Freesound sont les aperçus publics de la page, sous la même licence.

| Son du jeu | Prise | Auteur | Licence |
|---|---|---|---|
| moteur_bas, moteur_haut | [motorcycle dirt bike motocross start idle, rev, stop](https://freesound.org/people/kyles/sounds/450034/) | kyles | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| voile, voile_claque | [Waving Flag.wav](https://freesound.org/people/Chelly01/sounds/541088/) | Chelly01 | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

Le moteur est celui d'une moto tout-terrain, pas celui du Summit.

Les modèles sont sculptés par nous (`outils/blender/engins_conduits.py`) aux cotes publiées par les fabricants ; aucun fichier, texture ou logo n'est repris, les marques sont écrites en lettres.

- Ski-Doo Summit X 850 E-TEC 165 : [fiche technique](https://ski-doo.brp.com/content/dam/global/en/ski-doo/my26/spec-sheets/na/en/SKI-MY26-SUM-X-SPEC-ENNA-Page-LR.pdf).
- Niviuk Kode 2 P, taille 24 : [page du fabricant](https://niviuk.com/en/kode-2-p). Niviuk ne publie ni finesse ni vitesses : celles du jeu sont des estimations.

## Crédits : forêts

Textures d'ambientCG (Lennart Demes), licence CC0 1.0 : https://docs.ambientcg.com/license/
Réduites, ramenées à un gris moyen et réunies dans `game/assets/models/nature/matieres_teinte.jpg`
et `matieres_relief.jpg` par `outils/blender/rameaux.py`.

| Couche | Usage | Fichier d'origine |
| --- | --- | --- |
| 0 | écorce des conifères | https://ambientcg.com/a/Bark014 |
| 1 | écorce des vieux arbres et du bois mort | https://ambientcg.com/a/Bark001 |
| 2 | écorce du hêtre et du tremble | https://ambientcg.com/a/Bark006 |
| 4 | schiste | https://ambientcg.com/a/Rock028 |
| 5 | gneiss | https://ambientcg.com/a/Rock032 |
| 6 | calcaire | https://ambientcg.com/a/Rock042L |
| 7 | andésite | https://ambientcg.com/a/Rock050 |
| 8 | grauwacke | https://ambientcg.com/a/Rock062 |

Dessinés pour le jeu par nos scripts : écorce de bouleau (couche 3), rameaux (`rameaux_*.png`), atlas
des arbres lointains, et les 127 modèles de `game/assets/models/nature/`.

## Crédits du lot neige (V3)

Toutes les images externes viennent de Poly Haven, sous licence CC0 (https://polyhaven.com/license).
Elles sont réduites et regroupées par `outils/roche.py` ; les originaux ne sont pas dans le dépôt.

| Fichier | Source | Auteur | Licence |
|---|---|---|---|
| `game/textures/roche_paroi.webp` | Marble Cliff 05, https://polyhaven.com/a/marble_cliff_05 | Amal Kumar | CC0 |
| `game/textures/roche_grain.webp` | Rock Face 03, https://polyhaven.com/a/rock_face_03 | Dario Barresi (photographie), Rico Cilliers (traitement) | CC0 |
| `game/textures/neige_grain.webp` | Snow 02, https://polyhaven.com/a/snow_02 | Rob Tuytel | CC0 |

Fabriqués par nous (`outils/neige.py`) : `game/data/neige/relief.bin`, `game/data/neige/cretes.bin`,
`game/textures/nuage.webp`.

## Légendes et objets rares : sources

Aucun fichier externe : les objets sont des répliques ou des évocations modelées dans le jeu. Heure, météo, tenue et matériel des skieurs sont des choix du jeu. Aucune parole ne leur est prêtée ; ils ne sont pas associés au jeu.

### Skieurs

#### Candide Thovex

- Trois médailles d'or aux Winter X Games : big air en 2000, superpipe en 2003, slopestyle en 2007. https://en.wikipedia.org/wiki/Candide_Thovex
- Vainqueur du Freeride World Tour en 2010, après une vertèbre fracturée en 2007. https://edition.cnn.com/2016/03/08/sport/candide-thovex-one-of-those-days/
- Il a sauté à travers l'Aiguille Percée en décembre 2023. Une piste porte son nom à La Clusaz. https://www.lefigaro.fr/voyages/montagne/cette-legende-vivante-du-ski-freeride-a-enfin-une-piste-a-son-nom-la-clusaz-inaugure-la-candide-thovex-20251218

#### Jean-Claude Killy

- Il vit à Val d'Isère depuis l'âge de trois ans. https://www.worldcup-valdisere.com/legendes/jean-claude-killy/
- Champion olympique de descente, de géant et de slalom à Grenoble en 1968. https://www.larousse.fr/encyclopedie/personnage/Jean-Claude_Killy/127486
- Vainqueur des deux premières Coupes du monde, en 1967 et 1968. https://www.larousse.fr/encyclopedie/personnage/Jean-Claude_Killy/127486

#### Henri Oreiller

- Champion olympique de descente et de combiné, et bronze en slalom, à Saint-Moritz en 1948. https://fr.wikipedia.org/wiki/Henri_Oreiller
- Il gagne la descente avec 4,1 secondes d'avance. https://fr.wikipedia.org/wiki/Henri_Oreiller

#### Marielle Goitschel

- Innsbruck, 1964 : Christine gagne le slalom devant Marielle, puis Marielle le géant devant Christine. https://library.olympics.com/Default/doc/SYRACUSE/69665/les-soeurs-goitschel-les-etoiles-des-neiges-par-christine-et-marielle-goitschel
- Championne olympique de slalom à Grenoble en 1968. http://www.olympedia.org/results/1234

#### Johan Clarey

- Argent en descente à Pékin en 2022, à 41 ans : le plus vieux médaillé olympique du ski alpin. https://www.olympics.com/fr/infos/johan-clarey-medaille-olympique-argent-vieux-age-descente
- 161,9 km/h à Wengen le 19 janvier 2013, record de vitesse en Coupe du monde. https://www.olympics.com/fr/infos/johan-clarey-medaille-olympique-argent-vieux-age-descente
- Argent en super-G aux Mondiaux d'Åre en 2019. https://www.equipedefrance.com/athlete/johan-clarey

#### Toni Valeruz

- Première descente à ski de la face est du Cervin depuis l'épaule du Hörnli, le 14 mai 1975. https://www.inalto.org/fr/magazine/biographies/toni-valeruz

#### Doug Coombs

- Champion du monde de ski extrême en 1991 et 1993, en Alaska. https://en.wikipedia.org/wiki/Doug_Coombs
- Fondateur, avec sa femme Emily, de stages de pente raide à Jackson Hole. https://www.skiinghistory.org/lives/doug-coombs

#### Bill Briggs

- Première descente à ski du Grand Teton, en juin 1971. Il fait photographier ses traces pour qu'on le croie. https://www.powder.com/weather/reflections-with-a-pioneer-bill-briggs
- Il a dirigé l'école de ski de Snow King, à Jackson. https://en.wikipedia.org/wiki/Bill_Briggs_(skier)

#### Pepi Stiegler

- Champion olympique de slalom à Innsbruck en 1964. https://www.larousse.fr/encyclopedie/divers/JO_dInnsbruck_1964_IX_e_jeux_Olympiques_dhiver/185497
- Directeur de l'école de ski de Jackson Hole. https://jhstylemagazine.com/from-mail-runs-to-mountain-legends

#### Lonnie Ball

- Premier dans le Corbet's Couloir, en 1967. Il a 19 ans, et la corniche casse sous lui. https://www.powder.com/ski-resorts/corbets-couloir-history

#### Dan Cristea

- Aux Jeux olympiques de 1968, 1972 et 1976. https://ro.wikipedia.org/wiki/Dan_Cristea_(schior)
- Neuvième du combiné aux championnats du monde de 1974, trente titres de champion de Roumanie. https://ro.wikipedia.org/wiki/Dan_Cristea_(schior)
- Vainqueur du slalom parallèle qui ouvre la saison à Poiana en décembre 1975. https://www.bibliotecadeva.ro/periodice/sportul/1975/12/sportul_1975_12_8181.pdf

#### Taro Tamai

- Né à Tokyo, il s'installe à Niseko à la fin des années 1980. https://tarotamai.com/en/about.html
- Fondateur des planches Gentemstick en 1998, il en a fait un style, le snowsurf. https://www.niseko.ne.jp/en/news/niseko-snowboard-icon-gentemstick-celebrates-20-years/

#### Theodor von Lerch

- Démonstration de ski à Kutchan le 16 avril 1912, avec un seul bâton. https://www.experienceniseko.com/news/a-history-of-powder-skiing-in-niseko
- Le lendemain, il est sur le mont Yōtei. https://www.experienceniseko.com/news/a-history-of-powder-skiing-in-niseko

#### Ingemar Stenmark

- Vainqueur du slalom du Markstein le 11 février 1983, puis le 14 février 1987. https://www.vosgesmatin.fr/sport/2023/02/11/ski-alpin-il-y-a-40-ans-le-markstein-servait-de-cadre-a-une-manche-de-coupe-du-monde
- 86 victoires en Coupe du monde. Celle de 1987 au Markstein est son dernier slalom gagné. https://www.speck-sports.com/fr/blog/64-le-markstein-et-son-histoire

### Objets

- Skis Olympic 41 (1948) : Réplique des skis Rossignol en bois d'Henri Oreiller, champion olympique de descente et de combiné en 1948. https://www.mountainmuseums.org/fr/items/skis-paire-14/
- Cloche du vieux Tignes (1952) : Le barrage a noyé l'ancien Tignes en 1952. Ses cloches ont été refondues en six, pour l'église des Boisses. Elles portent les noms des hameaux. https://public.tignes.net/TIGNES.NET/Brochure_Guide_pieton.pdf
- Trois médailles d'or (1968) : Descente, géant, slalom : Jean-Claude Killy, enfant de Val d'Isère, gagne les trois courses des Jeux de Grenoble. Évocation libre. https://www.larousse.fr/encyclopedie/personnage/Jean-Claude_Killy/127486
- La corde rompue (1865) : Le 14 juillet 1865, l'équipe d'Edward Whymper atteint le sommet du Cervin. À la descente, la corde casse et quatre hommes meurent. L'originale est au musée de Zermatt, ceci est une réplique. https://zermatt.swiss/en/p/matterhorn-01tVj000005DoH6IAK
- Roue de crémaillère (1898) : Le train du Gornergrat roule depuis le 20 août 1898. C'est le premier chemin de fer à crémaillère électrique de Suisse. Évocation de son système d'engrenage. https://www.gornergrat.ch/fr/stories/geschichte-developpement-touristique-gornergrat
- Pancarte de Barry Corbet (1960) : En 1960, le guide Barry Corbet voit ce couloir étroit et prédit que quelqu'un le skiera un jour. Lonnie Ball y entre en 1967. La pancarte est inventée pour le jeu. https://en.wikipedia.org/wiki/Corbet's_Couloir
- Banjo de Bill Briggs (1969) : Le premier à avoir skié le Grand Teton joue aussi du banjo : son groupe anime le Stagecoach Bar de Wilson depuis 1969. Évocation. https://exumhistory.com/bill-briggs-profile
- Cabine de 1966 (1966) : Maquette du premier téléphérique de Rendezvous Mountain, ouvert le 31 juillet 1966 et arrêté après quarante ans. Celui d'aujourd'hui date de 2008. https://en.wikipedia.org/wiki/Jackson_Hole_Aerial_Tram
- Affiche du concours de 1909 (1909) : Une affiche annonçait en 1909 un concours de ski à Poiana Brașov. Une copie est au centre d'information de la station. Celle-ci est redessinée. https://www.rri.ro/fr/chroniques-hebdomadaires/radio-tour-fr/a-la-decouverte-de-la-station-de-poiana-brasov-id983720.html
- Cabine de 1951 (1951) : En 1951, la station reçoit les Jeux mondiaux universitaires d'hiver et ouvre son premier téléphérique, long de 2 150 m. Maquette libre. https://www.poianabrasovinfoturist.ro/despre-poiana-brasov
- Aile de chasseur Zéro (1943 – 1945) : De 1943 à 1945, le physicien Ukichiro Nakaya observe le givre sur un avion installé au sommet. L'aile, retrouvée en 2004, est au musée de Kutchan. Ceci est une réplique réduite. https://www.niseko-ta.jp/knowledge/
- Bâton unique de Lerch (1912) : En avril 1912, Theodor von Lerch montre le ski aux habitants de Kutchan. Il se sert d'un seul long bâton. Réplique. https://en.wikipedia.org/wiki/Theodor_von_Lerch
- Siège du premier télésiège (1961) : Le premier télésiège de Hirafu ouvre le 17 décembre 1961. Évocation d'un siège à une place. https://vacationniseko.com/en/news/hokkaido-skiing-a-brief-history-of-niseko/
- Traîneau des chiens d'Alaska (1915) : En décembre 1915, des chiens de traîneau venus d'Alaska arrivent dans les Vosges pour ravitailler le front. Une section loge à la ferme du Hahnenbrunnen. Réplique. https://fr.wikipedia.org/wiki/Sections_d'%C3%A9quipages_canins_d'Alaska
- Dossard de 1983 (1983) : Le 11 février 1983, la Coupe du monde passe au Markstein et Ingemar Stenmark gagne le slalom. Le dossard porte l'année, pas un vrai numéro. https://www.vosgesmatin.fr/sport/2023/02/11/ski-alpin-il-y-a-40-ans-le-markstein-servait-de-cadre-a-une-manche-de-coupe-du-monde

## Remontées

Aucun fichier externe : ni modèle, ni texture, ni logo. Tous les modèles sortent de
`outils/blender/remontees.py`. Les tracés viennent d'OpenStreetMap, comme le reste des stations.

Un constructeur n'est nommé que si une page le dit pour cette remontée :

| Station | Page consultée |
| --- | --- |
| Zermatt | https://www.leitner.com/en/products-references/references/td28-matterhorn-glacier-ride-1900 |
| Jackson Hole | https://www.skiresort.com/en/ski-resort/jackson-hole/ski-lifts/ |
| Poiana Brașov | https://www.skiresort.fr/domaine-skiable/poiana-brasov/remontees-mecaniques/ |
| Tignes et Val d'Isère | https://www.skiresort.fr/domaine-skiable/tignesval-disere/remontees-mecaniques/ |
| Niseko | https://www.skiresort.com/en/ski-resort/niseko-united-annupuri-grand-hirafu-hanazono-niseko-village/ski-lifts/ |
| Le Markstein | https://www.skiresort.fr/domaine-skiable/le-markstein/remontees-mecaniques/ |

Les silhouettes sont génériques. Les couleurs ont été relevées à l'œil, sans nuancier officiel.

## Crédits : sons de la V3

Écrit par `python -m pipeline.audio`. Chaque licence a été lue sur la page du fichier. Aucune prise « NC », « ND » ou sans licence claire.

Modifications communes : coupe, filtrage, retrait du souffle, niveau, fondus croisés, conversion en OGG. Les prises de Freesound sont les aperçus publics de la page, sous la même licence.

| Son du jeu | Prise | Auteur | Licence |
|---|---|---|---|
| arbre | [CrackingDryWood.wav](https://freesound.org/people/HerbertBoland/sounds/33206/) | HerbertBoland | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| derapage, glisse_glace | [Ice Block - Sliding, Crunching, Scraping.wav](https://freesound.org/people/Percy%20Duke/sounds/420634/) | Percy Duke | [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| eau_glisse | [Water Wading.wav](https://freesound.org/people/Motion_S/sounds/221764/) | Motion_S | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| foret | [strong wind in the winter forest / the sound of moving trees rear](https://freesound.org/people/CRAFTCREST.com/sounds/260670/) | CRAFTCREST.com | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| glace | [Breaking_Ice_01.wav](https://freesound.org/people/dheming/sounds/268023/) | dheming | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| glisse_glace | [Ice Hockey Sound Library_LR Strides with stop](https://freesound.org/people/AudioAlchemyDesigns/sounds/826196/) | AudioAlchemyDesigns | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| glisse_lourde | [Hiihtoa ladulla puusuksilla, hiihto, sukset / Cross-country skiing on a track, traditional style, wooden skis](https://freesound.org/people/YleArkisto/sounds/243987/) | YleArkisto | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| mesange | [calm forest 0853 am 240320_0695](https://freesound.org/people/klankbeeld/sounds/825281/) | klankbeeld | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| pic | [pine forest crow Great Spotted Woodpeckers call 101 PM 170215_1084](https://freesound.org/people/klankbeeld/sounds/824907/) | klankbeeld | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| pylone | [Fr, Ski lift, drag lift, by the motor, poles coming past .stereo.wav](https://freesound.org/people/Dan_AudioFile/sounds/631819/) | Dan_AudioFile | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| remontee | [chair_lift.wav](https://freesound.org/people/zanox/sounds/533015/) | zanox | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| sommet | [Cold Snowy wind](https://freesound.org/people/cgiFox9/sounds/462172/) | cgiFox9 | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| torrent | [Mountain River.wav](https://freesound.org/people/tosha73/sounds/584595/) | tosha73 | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| vent | [20080322.wind.strong.wav](https://freesound.org/people/dobroide/sounds/51037/) | dobroide | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| arbre, miss | [FXSaSc Wood Tree Trunk Impact Ground Forest 5 Variants](https://freesound.org/people/Profispiesser/sounds/550918/) | Profispiesser | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| baton | [Snow Footsteps Crunch 1 Mono.wav](https://freesound.org/people/JRWEntertainment/sounds/614137/) | JRWEntertainment | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| carre, derapage, glisse_damee, glisse_glace | [Alpine_ski_POV -  - Stereo Out.wav](https://freesound.org/people/Lydmakeren/sounds/567839/) | Lydmakeren | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| chime | [Glockenspiel_30_b3_03](https://freesound.org/people/cabled_mess/sounds/348905/) | cabled_mess | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| chute | [Locking in skiing shoes](https://freesound.org/people/13GPanska_Lakota_Jan/sounds/378358/) | 13GPanska_Lakota_Jan | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| chute, roche | [S29-30 Body falls in hard snow.wav](https://freesound.org/people/craigsmith/sounds/675895/) | craigsmith | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| click, hover | [Snowboard Binding Strap](https://freesound.org/people/andriiperevodchyk/sounds/519453/) | andriiperevodchyk | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| corbeau | [Ravens calling in rural Estonia (Kurgja)](https://freesound.org/people/inspire153/sounds/849152/) | inspire153 | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| derapage | [sled inuit drag across snow.wav](https://freesound.org/people/kyles/sounds/450847/) | kyles | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| derapage, glisse_glace | [Ski passby](https://freesound.org/people/cribbler/sounds/592379/) | cribbler | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| eau, eau_glisse | [Water Splash.wav](https://freesound.org/people/CountryRoadFilms/sounds/449005/) | CountryRoadFilms | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| eau_glisse | [Cannonball off dock, splashing, swimming.wav](https://freesound.org/people/SpliceSound/sounds/260131/) | SpliceSound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| foret | [Ambiance_Wind_Forest_Trees_Loop_01.wav](https://freesound.org/people/Nox_Sound/sounds/530908/) | Nox_Sound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| gate | [Small Cowbell](https://freesound.org/people/Zott820/sounds/213125/) | Zott820 | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glace | [Ice cracking](https://freesound.org/people/timbreknight/sounds/342546/) | timbreknight | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glisse_glace | [Skates on Ice.wav](https://freesound.org/people/Rehanjo/sounds/593623/) | Rehanjo | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glisse_poudre | [Snowboard_Slide_Loop_Mono_04.wav](https://freesound.org/people/Nox_Sound/sounds/612662/) | Nox_Sound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glisse_poudre | [Snowboard_Slide_Loop_Mono_03.wav](https://freesound.org/people/Nox_Sound/sounds/612663/) | Nox_Sound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glisse_poudre | [Snowboard_Slide_Loop_Mono_02.wav](https://freesound.org/people/Nox_Sound/sounds/612664/) | Nox_Sound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| glisse_poudre | [Snowboard_Slide_Loop_Mono_01.wav](https://freesound.org/people/Nox_Sound/sounds/612665/) | Nox_Sound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| metal | [Metal pole, dropping, set down, metal ring.wav](https://freesound.org/people/SpliceSound/sounds/188206/) | SpliceSound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| miss | [wood hit](https://freesound.org/people/Ian_G/sounds/547414/) | Ian_G | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| musique | [Sunset Plains](https://opengameart.org/content/sunset-plains) | Yoiyami | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| musique | [Calm Track](https://opengameart.org/content/calm-track) | pmiller | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| pas, reception | [Snow Footsteps](https://freesound.org/people/unfa/sounds/554326/) | unfa | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| photo | [Camera Shutter](https://freesound.org/people/roachpowder/sounds/170229/) | roachpowder | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| photo | [3 Analog Camera Shutters](https://freesound.org/people/jgrzinich/sounds/155385/) | jgrzinich | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| reception_douce, saut | [Shoveling snow.wav](https://freesound.org/people/XiiiSamples/sounds/382270/) | XiiiSamples | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| remontee | [chairlift.aif](https://freesound.org/people/dmartinp/sounds/263134/) | dmartinp | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| roche | [Axe chopping wood](https://freesound.org/people/xkeril/sounds/753925/) | xkeril | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| secret | [Glockenspiel_16_g3_02](https://freesound.org/people/cabled_mess/sounds/348885/) | cabled_mess | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| sommet | [Wind blowing in the bush on the top of Kitt Peak mountain. (USA, Arizona)](https://freesound.org/people/felix.blume/sounds/135193/) | felix.blume | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| torrent | [Mountain Stream Flowing Past from the Riverbank, Boscoverde, Dolomites - Torrente Pettorina](https://freesound.org/people/bassimat/sounds/869104/) | bassimat | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| vent | [High Winds Through Bare Trees](https://freesound.org/people/lakewoodsound/sounds/719095/) | lakewoodsound | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| vent_doux | [Winter wind.wav](https://freesound.org/people/Elanor1995/sounds/688841/) | Elanor1995 | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |
| vent_fort | [Wind, winter, strong, trees, cold, 08.mp3](https://freesound.org/people/TRP/sounds/575245/) | TRP | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

## Crédits du lot « vie »

Aucun fichier, aucune image et aucun logo n'a été repris : les véhicules et les mâts sont modélisés par `outils/blender/vehicules.py`, les gens par le code du jeu.

### Routes, parkings, lampadaires

Données © les contributeurs d'[OpenStreetMap](https://www.openstreetmap.org/copyright), licence ODbL. Les places de parking sont réparties par nous dans les parkings de la carte. Les lampadaires et les mâts absents de la carte sont placés par nous le long des rues et des pistes éclairées.

### Véhicules : cotes

| Véhicule | Où | Source |
|---|---|---|
| Renault Clio | France, Roumanie | [notice Renault](https://www.user-manual.renault.com/fr/content/nouvelle-renault-clio-1/caracteristiques-techniques/informations-vehicule/dimensions-en) |
| Peugeot 208 | France | [Peugeot](https://www.peugeot.fr/nos-vehicules/208/hybride-essence.html) |
| Dacia Duster | France, Roumanie | [Dacia](https://www.dacia.fr/faq-vehicules/duster/dimensions.html) |
| Dacia Logan | Roumanie | [Dacia, dossier de presse](https://media.dacia.com/wp-content/uploads/2022/07/1e29cb521c0467b4cc6bd0468d4ba07b-keeexed.pdf) |
| Honda N-BOX | Japon | [Honda](https://www.honda.co.jp/Nbox/common/pdf/nbox_spec_list.pdf) |
| Suzuki Jimny | Japon | [Wikipedia](https://en.wikipedia.org/wiki/Suzuki_Jimny) |
| Toyota Hiace | Japon | [Toyota](https://toyota.jp/hiacevan/pdf/?type=spec) |
| Subaru Forester | Japon, Wyoming | [Subaru](https://media.subaru.com/pressrelease/2162/1/2025-subaru-forester-press-kit?fIId=2123) |
| Ford F-150 | Wyoming | [Ford](https://www.fromtheroad.ford.com/content/dam/fordmediasite/us/en/library/2024/specs/2024-Ford-F-150-Technical-Specs.pdf) |
| Toyota 4Runner | Wyoming | [MotorTrend](https://www.motortrend.com/cars/toyota/4runner/specs) |
| Stimbo | Zermatt | [Stimbo](https://stimbo.ch/kipper.html), [Tierwelt](https://www.tierwelt.ch/news/natur-umwelt/ein-dorf-das-elektrisiert) |
| E-bus | Zermatt | [commune de Zermatt](https://gemeinde.zermatt.ch/mobilitaet-und-verkehr/e-bus) |

Choix des modèles par pays : [ventes en France](https://www.auto-moto.com/actualites/top-50-des-voitures-les-plus-vendues-en-france-68817), [en Roumanie](https://arenait.ro/masini-cumparat-romanii-2025-branduri-auto-motorizari-statistici-interesante/), [au Japon](https://carview.yahoo.co.jp/news/detail/c368f48fd0987d8172fe92f84e69f988853ba7af/), [dans le Wyoming](https://www.fremontmotors.com/blog/best-selling-vehicles-in-wyomingq1-2026-edition). Zermatt n'admet que des [véhicules électriques](https://lutetia-group.com/zermatt-car-free/).

### Ski du soir

| Station | Dans le jeu | Source |
|---|---|---|
| Niseko | 16 h à 19 h | [Grand Hirafu](https://www.niseko.ne.jp/en/map/grand-hirafu/) |
| Markstein | 18 h à 22 h ; en réalité mardi et vendredi seulement | [Visit Grand Est](https://visitgrandest.fr/activites/ski-markstein/) |
| Poiana Brașov | Bradul ; 18 h à 21 h, horaire supposé | [Schi Poiana Brașov](https://www.schipoianabrasov.ro/) |
| Tignes | pistes éclairées sur OpenStreetMap, pas de ski du soir | [ANMSM](https://www.anmsm.fr/station/tignes) |
| Zermatt | aucune piste éclairée | [Zermatt Tourisme](https://zermatt.swiss/p/pistenzauber-bei-nacht-01tVj000004sIqXIAU) |
| Jackson Hole | aucune piste éclairée | [Snowpak](https://cdn.snowpak.com/wyoming/jackson-hole/ski-and-terrain) |

### Carte du monde

- Côtes, lacs et frontières : [Natural Earth](https://www.naturalearthdata.com/), domaine public.
- Relief : [NOAA NCEI, ETOPO 2022](https://doi.org/10.25921/fd45-gt74), domaine public (États-Unis). La carte est repeinte à partir de ces altitudes par `outils/monde.py` ; `outils/index_stations.py` résume les fiches des stations.

### Météo réelle

- [Open-Meteo](https://open-meteo.com/), données sous licence [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Une demande part seulement si le réglage est choisi.

### Chiffres du matériel

Poids, rayon, rigidité et plage DIN : page « source » ou « source_chiffres » de chaque article dans `game/data/materiel.json`. Un chiffre introuvable est écrit « non publié » et compte comme moyen. Les effets sur la glisse sont un choix de jeu, bornés à 20 %.

### Épreuves

Noms descriptifs avec la vraie piste : aucune compétition réelle n'est reprise. Les concurrents sont inventés (noms cherchés dans la base de la FIS et dans Wikidata le 30 décembre 2026 : aucun homonyme connu) ; leurs temps et leurs points sont calculés d'après la longueur et la pente.

### Drapeaux

- [flag-icons 7.10.0](https://github.com/lipis/flag-icons), © 2013 Panayiotis Lipiridis, licence [MIT](https://github.com/lipis/flag-icons/blob/main/LICENSE) (copie dans `game/assets/drapeaux/LICENSE.txt`). Dessins au format 4:3 convertis en images de 256 × 192 points.

## Avalanches et sécurité : sources et choix de jeu

Le jeu n'utilise aucun bulletin réel. Le degré affiché est une « estimation du jeu », calculée depuis la météo et la neige simulées.
Il n'a aucune valeur pour une vraie sortie : seul le bulletin officiel du massif compte.

### Risque

- Noms et degrés (Faible, Limité, Marqué, Fort, Très fort), valables pour une région de plus de 100 km² : https://www.avalanches.org/glossary/?lang=fr , https://www.avalanches.org/wp-content/uploads/2022/09/Echelle_de_risque_davalanche-EAWS.pdf , https://meteofrance.fr/sites/default/files/files/editorial/guide-avalanche-2025-meteo-france.pdf
- Quantité critique de neige fraîche (10 à 20 cm en conditions défavorables, 30 à 50 cm en conditions favorables), pente d'au moins 30° : https://www.slf.ch/fileadmin/user_upload/SLF/Lawinen/Lawinenkunde_und_Praevention/KAT/20221004_Lawinenfolder_f_web.pdf
- Drapeaux jaune, damier, noir : https://meteofrance.fr/sites/meteofrance.fr/files/files/editorial/Guide_avalanche.pdf . En France, des pictogrammes les remplacent : https://www.afnor.org/actualites/signalisation-risques-davalanche-pictogrammes-remplacer-drapeaux/

### Plaque et coulée

- Pente moyenne 36°, cassure médiane 50 m de large et 60 cm d'épaisseur, rupture propagée à environ 20 m/s, 88 % des plaques déclenchées par leurs victimes : https://www.umr-cnrm.fr/IMG/pdf/dossier_plaque_bd.pdf
- Avalanche de skieur typique, 70 m sur 200 m, 50 cm : https://www.bafu.admin.ch/dam/fr/sd-web/OsQ5Iukogihd/lawinen.pdf
- Dépôt sur les pentes de moins de 25° : https://www.babs.admin.ch/dam/fr/sd-web/W6aXN44vicwu/10-Lawinenwinter-GD-fr.pdf
- Frottement de Voellmy, mu 0,30 pour les petites avalanches : https://nhess.copernicus.org/articles/16/2325/2016/nhess-16-2325-2016.pdf . En forêt, xi 400 et mu + 0,05 : https://www.cambridge.org/core/services/aop-cambridge-core/content/view/S0260305500261119

### Secours

- Survie : 91 % dans les 10 premières minutes, 76 % après 15 minutes : https://jamanetwork.com/journals/jamanetworkopen/fullarticle/2824053
- Sac airbag, ensevelissement critique 47 % non gonflé et 20 % gonflé : https://europepmc.org/article/MED/37184835
- Sac porté dans le jeu : https://www.mammut.com/fr/en/products/2610-02131-0001/pro-35-removable-airbag-3-0
- Portée d'un DVA, 50 m : https://www.pieps.com/fr/lvs-geraete/
- Recherche au sol sous 3 m, sonde, pelle par l'aval : https://www.ski-nordique.net/dva-pelle-sonde-le-trio-obligatoire-en-ski-de-randonnee/
- Terrain d'exercice, enfouissement vers 1 m : https://www.montagnes-magazine.com/pedago-savoir-utiliser-dva

### Choix de jeu, sans source

- La formule qui combine neige fraîche, vent, froid et redoux.
- La chance de départ par tranche de 10 m skiée (0 au degré 1, 10 % au degré 5) et les 4 minutes de repos entre deux départs.
- Une coulée qui risquerait d'atteindre une piste ou un bâtiment ne part pas.
- Le temps de recherche passe quatre fois plus vite, une pelletée complète dure 7 secondes.
- Une fois sur deux, un autre skieur est enseveli après une coulée dont on sort indemne.
- Emplacement du panneau et du parc DVA : calculé, pas relevé sur place.
