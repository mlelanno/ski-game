extends "res://tests/shots.gd"
## Mêmes écrans dans plusieurs langues, changées à chaud :
## godot --path game res://tests/langues_vues.tscn -- <station> <dossier> langues <vue,vue…> [ru,zh…]

func _v_langues() -> void:
	var a := OS.get_cmdline_user_args()
	var codes: Array = Array(a[4].split(",")) if a.size() > 4 else Langue.NOMS.keys()
	for v in a[3].split(","):
		await call("_v_" + v)
		for c: String in codes:
			Langue.poser(c)
			await frames(4)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, id, v, c])
