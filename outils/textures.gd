## Serre les grandes textures de la forêt : même qualité (BC7, mipmaps), environ deux fois moins de place que l'import normal.
## Les .png sources sont ignorés à l'import. À relancer après outils/blender/{atlas,rameaux}.py :
##   godot --path game --script ../outils/textures.gd
extends SceneTree

const DOSSIER := "res://assets/models/nature/"


func _initialize() -> void:
	for nom: String in ["atlas_teinte", "atlas_relief", "rameaux_teinte", "rameaux_relief"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(DOSSIER + nom + ".png"))
		im.generate_mipmaps()
		im.compress(Image.COMPRESS_BPTC)
		var erreur := ResourceSaver.save(ImageTexture.create_from_image(im), DOSSIER + nom + ".res", ResourceSaver.FLAG_COMPRESS)
		print(nom, " ", im.get_format(), " ", im.get_size(), " ", erreur, " ", FileAccess.get_file_as_bytes(DOSSIER + nom + ".res").size() / 1000, " ko")
	quit()
