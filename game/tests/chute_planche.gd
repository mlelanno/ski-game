extends "res://tests/pose_sheet.gd"
## Planches de chutes, sans station : godot res://tests/chute_planche.tscn -- <dossier> <scènes, séparées par des virgules>
## petite, grosse, planche, pied, plat, air, releve, bosse : une image toutes les 0,15 s sur une vraie pente simulée.

const CAS := {
	"petite": [18.0, 6.0, false, false], "grosse": [24.0, 15.0, false, false], "planche": [18.0, 7.0, true, false],
	"planche_vite": [22.0, 14.0, true, false], "pied": [6.0, 3.0, false, true], "plat": [0.0, 5.0, false, false],
	"air": [22.0, 12.0, false, false], "releve": [12.0, 7.0, false, false],
}
const CASE := Vector2i(480, 360)


func _ready() -> void:
	Save.persistent = false
	var a := OS.get_cmdline_user_args()
	_light()
	add_child(_cam)
	_cam.fov = 24
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for n in a[1].split(","):
		_stage = Node3D.new()
		add_child(_stage)
		await _film(n, a[0])
		_stage.free()
	get_tree().quit()


func _film(n: String, dossier: String) -> void:
	var cas: Array = CAS[n]
	var s := _slope(cas[0])
	s.board = cas[2]
	_sol_damier(cas[0])
	s.pos.y = s.ground(0, 0)
	if cas[3]:
		s.mode = Skier.Mode.MARCHE
	s.vel = s.forward() * cas[1]
	var m := SkierModel.new()
	_stage.add_child(m)
	m.dress(2, cas[2])
	var c := Skier.Controls.new()
	var pas := 1.0 / 60.0
	for i in 60:
		s.vel = Vector3(s.vel.x, s.vel.y, s.vel.z).normalized() * cas[1]
		s.step(pas, c)
		m.pose_from(s, c, pas)
	if n == "air":
		s.airborne = true
		s.pos.y += 1.4
		for i in 6:
			s.step(pas, c)
			m.pose_from(s, c, pas)
	s._crash("essai")
	var tous := n == "releve"
	var nb := 20
	var feuille := Image.create(CASE.x * 5, CASE.y * 4, false, Image.FORMAT_RGB8)
	var k := 0
	var f := 0
	var saut := 0.0
	var fond := 0.0
	var avant := {}
	while k < nb:
		if (f % (3 if tous and s.fall_timer < Tuning.RISE_TIME + 0.05 else 9) == 0 and (not tous or s.fall_timer < Tuning.RISE_TIME + 0.05)):
			var p := s.view_pos
			_cam.position = p + Vector3(5.6, 1.9, -1.2)
			_cam.look_at(p + Vector3(0, 0.55, 0))
			for i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(CASE.x * 4 / 3, CASE.y, Image.INTERPOLATE_LANCZOS)
			feuille.blit_rect(img, Rect2i(Vector2i(CASE.x / 6, 0), CASE), Vector2i(k % 5, k / 5) * CASE)
			k += 1
		s.step(pas, c)
		m.pose_from(s, c, pas)
		f += 1
		# Le plus grand saut d'un os d'une image à l'autre, retiré de l'avance du skieur.
		for b: String in SkierModel.BONES:
			var q: Vector3 = m.global_transform * m._root.transform * m._skeleton.transform * m._skeleton.get_bone_pose(m._bone[b][0]).origin - s.view_pos
			if avant.has(b):
				var d: float = (q - avant[b]).length()
				saut = maxf(saut, d)
			avant[b] = q
			var bas: float = s.ground(q.x + s.view_pos.x, q.z + s.view_pos.z) - q.y - s.view_pos.y
			fond = maxf(fond, bas)
	print("%s : plus grand pas d'un os %.1f cm par image, plus bas %.1f cm sous la neige, vitesse finale %.1f" % [n, saut * 100.0, fond * 100.0, s.speed()])
	feuille.save_png("%s/%s.png" % [dossier, n])


## Sol quadrillé : on voit la glissade.
func _sol_damier(deg: float) -> void:
	var n := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = "shader_type spatial; varying vec3 w; void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; } void fragment(){ vec2 g = abs(fract(w.xz * 0.5) - 0.5); ALBEDO = vec3(0.80, 0.84, 0.90) * (min(g.x, g.y) < 0.008 ? 0.75 : 1.0); ROUGHNESS = 0.8; }"
	plane.material = mat
	n.mesh = plane
	n.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(deg)), Vector3.ZERO)
	_stage.add_child(n)
