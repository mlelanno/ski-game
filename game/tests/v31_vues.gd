extends "res://tests/shots.gd"
## Changement de qualité en pause, comme depuis le panneau des réglages.

func _v_qualite() -> void:
	Save.settings.quality = 2
	main.set_quality(2)
	await _v_glisse()
	for i in 60:
		await get_tree().process_frame
	main.set_process(true)
	main.open_settings() if main.has_method("open_settings") else null
	for i in 20:
		await get_tree().process_frame
	await _garde("q2_avant")
	for q: int in [1, 0, 2, 3, 1]:
		main.set_quality(q)
		for k: int in [1, 2, 6, 40]:
			for i in (k if k < 6 else k - 2):
				await get_tree().process_frame
			await _garde("q%d_%02d" % [q, k])


func _garde(nom: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, nom])

## Glisse de près et de loin dans chaque qualité.
func _v_niveaux() -> void:
	for q: int in [1, 0, 2]:
		main.set_quality(q)
		_play()
		main.set_quality(q)
		main.place(main.world.spawn(), main.world.spawn_heading())
		main._fade.visible = false
		sim(9.0, 0.6, 0.7)
		main.set_process(true)
		for i in 90:
			await get_tree().process_frame
		await _garde("niveau%d_a" % q)
		main.set_process(false)
		main.cam.global_position += Vector3(0, 25, 0)
		main.cam.rotation.x = -0.35
		main.world.update_view(main.cam)
		for i in 4:
			await get_tree().process_frame
		await _garde("niveau%d_b" % q)


## Moyenne, puis une seule ligne remontée à la fois : d'où viennent les hachures ?
func _v_hachures() -> void:
	main.set_quality(1)
	_play()
	main.set_quality(1)
	main.place(main.world.spawn(), main.world.spawn_heading())
	main._fade.visible = false
	sim(9.0, 0.6, 0.7)
	main.set_process(false)
	var cas := {
		"base": {}, "sans_ombre": {"shadows": 0}, "sans_ao": {"ambient_occlusion": 0}, "sans_volume": {"volumetric": 0},
		"sans_reflet": {"reflections": 0}, "smaa": {"antialiasing": 1}, "aucun": {"antialiasing": 0}, "taa": {"antialiasing": 4},
		"maille": {"_p": 1}, "detail": {"_d": 1},
	}
	for nom: String in cas:
		main.set_quality(1)
		for k: String in cas[nom]:
			if not k.begins_with("_"):
				main.set_graphic(k, cas[nom][k])
		var t: Node = main.world.terrain
		if cas[nom].has("_p"):
			t.set_quality(2)
			t.material.set_shader_parameter("detail", 0.7)
		if cas[nom].has("_d"):
			t.material.set_shader_parameter("detail", 1.0)
		main.world.update_view(main.cam)
		for i in 12:
			await get_tree().process_frame
		await _garde("hach_" + nom)
	main.set_quality(1)

## Un matériau volontairement invalide dans le ciel : point noir et halo sans le filet, rien avec.
func _v_invalide() -> void:
	main.set_quality(2)
	_play()
	main.set_quality(2)
	main.place(main.world.spawn(), main.world.spawn_heading())
	main._fade.visible = false
	sim(2.0, 0.6, 0.0)
	main.set_process(false)
	var s := Shader.new()
	s.code = "shader_type spatial; render_mode unshaded; uniform float zero = 0.0; void fragment() { ALBEDO = vec3(1.0 / zero, zero / zero, -1.0 / zero); }"
	var m := ShaderMaterial.new()
	m.shader = s
	var q := MeshInstance3D.new()
	q.mesh = SphereMesh.new()
	(q.mesh as SphereMesh).radius = 0.25
	(q.mesh as SphereMesh).height = 0.5
	q.material_override = m
	main.add_child(q)
	q.global_position = main.cam.global_transform * Vector3(4, 5, -30)
	for on: bool in [false, true]:
		main.world.sky._sain.enabled = on
		for i in 12:
			await get_tree().process_frame
		await _garde("invalide_" + ("avec" if on else "sans"))