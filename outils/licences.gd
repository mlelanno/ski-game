extends SceneTree
## Écrit les licences du moteur et de ses composants, à joindre au jeu.
## godot --headless --path game -s ../outils/licences.gd -- <fichier>

func _init() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("GODOT ENGINE\n\n%s\n\nCOMPOSANTS TIERS\n" % Engine.get_license_text())
	for c: Dictionary in Engine.get_copyright_info():
		f.store_string("\n%s\n" % c.name)
		for part: Dictionary in c.parts:
			f.store_string("  (c) %s\n  Licence : %s\n" % ["\n  (c) ".join(part.copyright), part.license])
	var texts := Engine.get_license_info()
	for key: String in texts:
		f.store_string("\n\n%s\n\n%s\n" % [key, texts[key]])
	f.close()
	quit()
