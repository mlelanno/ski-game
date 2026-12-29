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
}


static func station(id: String) -> Dictionary:
	return STATIONS.get(id, STATIONS["tignes_val_disere"])
