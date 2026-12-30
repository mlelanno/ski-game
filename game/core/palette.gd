class_name Palette
extends RefCounted
## Les gouaches du « plan peint ». Toute couleur du monde et de l'interface part d'ici.

const SNOW_LIT := Color("fff8ea")      ## neige au soleil, ivoire
const SNOW_HALF := Color("d3def3")     ## demi-teinte
const SNOW_SHADE := Color("7f97d8")    ## ombre cobalt, la signature des plans peints
const SNOW_DEEP := Color("46589f")     ## fond d'ombre
const SPRUCE := Color("1f4a48")
const SPRUCE_LIT := Color("3f7566")
const LARCH := Color("9a6a3c")
const BARK := Color("4a3a3d")
const BIRCH := Color("e8e2da")
const WOOD_OLD := Color("5b3a2c")
const WOOD_NEW := Color("a9713f")
const STONE := Color("8d8592")
const INK := Color("1c2547")           ## encre des plans, texte
const PAPER := Color("f4f1ea")
const VERMILION := Color("dd3b26")
const YELLOW := Color("f6b92b")
const STEEL := Color("6f7f92")

## Couleurs réelles des pistes, inchangées partout (monde, plan, interface).
const RUNS := {
	"verte": Color("2c9a5b"), "bleue": Color("1f63c6"), "rouge": Color("d8322a"),
	"noire": Color("1a1c26"), "itineraire": Color("e08a1e"),
	"inconnue": STEEL,
}

## Une roche et une lumière par station : on doit les distinguer sur une vignette.
const STATIONS := {
	"tignes_val_disere": {"rock_a": Color("6b5662"), "rock_b": Color("a5838a"), "shade": Color("7793dc"), "sun": Color("fff0c9"), "haze": Color("bfd7f2")},
	"zermatt": {"rock_a": Color("5c5a63"), "rock_b": Color("a98468"), "shade": Color("8792da"), "sun": Color("ffe3cf"), "haze": Color("f0c9cc")},
	"jackson_hole": {"rock_a": Color("6d6466"), "rock_b": Color("bd9c7c"), "shade": Color("7ba0d6"), "sun": Color("ffe7b0"), "haze": Color("e9d9b8")},
	"poiana_brasov": {"rock_a": Color("6a6f6c"), "rock_b": Color("a7a294"), "shade": Color("7d9ccd"), "sun": Color("ffedcf"), "haze": Color("c9dcd6")},
	"niseko": {"rock_a": Color("4a4654"), "rock_b": Color("7d7280"), "shade": Color("93a8d8"), "sun": Color("f7f1ea"), "haze": Color("d5dfe6")},
	"markstein": {"rock_a": Color("5f5a66"), "rock_b": Color("8f8478"), "shade": Color("8f97d0"), "sun": Color("ffe6c4"), "haze": Color("d9cde0")},
	"chamonix": {"rock_a": Color("6a5f66"), "rock_b": Color("ad9184"), "shade": Color("7b96dc"), "sun": Color("ffeac6"), "haze": Color("c4d6f0")},
	"val_thorens": {"rock_a": Color("625a68"), "rock_b": Color("9c8a94"), "shade": Color("7f9ae0"), "sun": Color("fff2d6"), "haze": Color("c8dcf6")},
	"alpe_dhuez": {"rock_a": Color("5f5b62"), "rock_b": Color("a89486"), "shade": Color("7d98da"), "sun": Color("fff0c2"), "haze": Color("c9daf0")},
	"la_bresse": {"rock_a": Color("66606a"), "rock_b": Color("978a7e"), "shade": Color("8b98d2"), "sun": Color("ffe8c8"), "haze": Color("d3d0e4")},
	"kitzbuehel": {"rock_a": Color("5e605f"), "rock_b": Color("978f80"), "shade": Color("8099d2"), "sun": Color("ffeccb"), "haze": Color("cbdbe6")},
	"val_gardena": {"rock_a": Color("93877c"), "rock_b": Color("d8bfa4"), "shade": Color("8f9ddc"), "sun": Color("ffdfc0"), "haze": Color("efcfc6")},
	"wengen": {"rock_a": Color("5b5d68"), "rock_b": Color("9d978f"), "shade": Color("8497dc"), "sun": Color("ffe9d0"), "haze": Color("cfd9ee")},
	"grand_tourmalet": {"rock_a": Color("5a5458"), "rock_b": Color("937f74"), "shade": Color("7e97cf"), "sun": Color("fff0c8"), "haze": Color("c6d8e8")},
	"are": {"rock_a": Color("5b5f6a"), "rock_b": Color("89898c"), "shade": Color("8ca0dc"), "sun": Color("ffd9b4"), "haze": Color("dccfdd")},
	"hemsedal": {"rock_a": Color("5d6067"), "rock_b": Color("908d8a"), "shade": Color("8a9fdb"), "sun": Color("ffdcb8"), "haze": Color("d6d2e2")},
	"glencoe": {"rock_a": Color("5e4f50"), "rock_b": Color("8d776c"), "shade": Color("8794bd"), "sun": Color("ffe3c0"), "haze": Color("c9cfd8")},
	"sierra_nevada": {"rock_a": Color("655449"), "rock_b": Color("b0906f"), "shade": Color("7a96dc"), "sun": Color("ffe9ae"), "haze": Color("e6dcc8")},
	"gudauri": {"rock_a": Color("57525a"), "rock_b": Color("8f8078"), "shade": Color("7f9ad8"), "sun": Color("ffeed0"), "haze": Color("cfdcec")},
	"jasna": {"rock_a": Color("686a70"), "rock_b": Color("a39d98"), "shade": Color("8399d0"), "sun": Color("ffeacc"), "haze": Color("c9d6e2")},
	"afriski": {"rock_a": Color("5a4a44"), "rock_b": Color("94785f"), "shade": Color("7c98d8"), "sun": Color("ffecb4"), "haze": Color("e2d8c4")},
	"whistler": {"rock_a": Color("55575f"), "rock_b": Color("8a867f"), "shade": Color("7f9fce"), "sun": Color("fff0d4"), "haze": Color("c6d6dc")},
	"tremblant": {"rock_a": Color("66606a"), "rock_b": Color("9a8f92"), "shade": Color("8a9ed8"), "sun": Color("ffe8cf"), "haze": Color("d2d8ea")},
	"aspen": {"rock_a": Color("77605a"), "rock_b": Color("c1977a"), "shade": Color("7a9cda"), "sun": Color("ffe9b6"), "haze": Color("ead6bd")},
	"valle_nevado": {"rock_a": Color("6e5448"), "rock_b": Color("b9866a"), "shade": Color("7993d8"), "sun": Color("fff0bc"), "haze": Color("ecd6c4")},
	"cerro_catedral": {"rock_a": Color("62564f"), "rock_b": Color("a08872"), "shade": Color("7b98cc"), "sun": Color("ffeac0"), "haze": Color("cddbe0")},
	"hakuba": {"rock_a": Color("54535c"), "rock_b": Color("8b8482"), "shade": Color("8aa2da"), "sun": Color("fbf0e2"), "haze": Color("d2dcea")},
	"yongpyong": {"rock_a": Color("6b625e"), "rock_b": Color("a1917f"), "shade": Color("86a0d6"), "sun": Color("fff0d6"), "haze": Color("d6dce2")},
	"shymbulak": {"rock_a": Color("5d5a5c"), "rock_b": Color("998877"), "shade": Color("7b98dc"), "sun": Color("ffecc4"), "haze": Color("d6dae8")},
	"cardrona": {"rock_a": Color("6b6052"), "rock_b": Color("a99a7c"), "shade": Color("7d9ad6"), "sun": Color("fff0c4"), "haze": Color("dcdcd2")},
	"thredbo": {"rock_a": Color("6d655f"), "rock_b": Color("a89c8e"), "shade": Color("86a0d0"), "sun": Color("ffeec8"), "haze": Color("d4dcd8")},
}

## Bâti et signalisation : chaque station reprend le jeu de pièces le plus proche de son pays.
const MODELES := {
	"chamonix": "tignes_val_disere",
	"val_thorens": "tignes_val_disere",
	"alpe_dhuez": "tignes_val_disere",
	"la_bresse": "markstein",
	"kitzbuehel": "zermatt",
	"val_gardena": "zermatt",
	"wengen": "zermatt",
	"grand_tourmalet": "tignes_val_disere",
	"are": "zermatt",
	"hemsedal": "zermatt",
	"glencoe": "markstein",
	"sierra_nevada": "tignes_val_disere",
	"gudauri": "poiana_brasov",
	"jasna": "poiana_brasov",
	"afriski": "markstein",
	"whistler": "jackson_hole",
	"tremblant": "jackson_hole",
	"aspen": "jackson_hole",
	"valle_nevado": "tignes_val_disere",
	"cerro_catedral": "tignes_val_disere",
	"hakuba": "niseko",
	"yongpyong": "niseko",
	"shymbulak": "poiana_brasov",
	"cardrona": "jackson_hole",
	"thredbo": "jackson_hole",
}


static func modele(id: String) -> String:
	return MODELES.get(id, id if id in STATIONS else "tignes_val_disere")


static func station(id: String) -> Dictionary:
	return STATIONS.get(id, STATIONS["tignes_val_disere"])
