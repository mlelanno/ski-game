extends Node
## Chargements répétés d'une station comme le fait le jeu ; compte les erreurs du moteur.
## Arguments : station, nombre de tours.

class Mouchard extends Logger:
	var suite: Array = []
	var fautes := 0
	var attend := false
	func _log_error(_f: String, file: String, line: int, code: String, _r: String, _e: bool, type: int, _b: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		fautes += 1
		attend = true
		print("  ! %s (%s:%d) après %s" % [code, file, line, suite.back() if suite else ""])

var _m := Mouchard.new()


func _ready() -> void:
	OS.add_logger(_m)
	var a := OS.get_cmdline_user_args()
	var id: String = a[0] if a.size() > 0 else "markstein"
	var tours := int(a[1]) if a.size() > 1 else 10
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.progress = {"derniere": id}
	GameInput.install()
	get_tree().node_added.connect(_note)
	var m: Node = load("res://main.tscn").instantiate()
	m.scripted = true
	add_child(m)
	var t0 := Time.get_ticks_msec()
	for k in tours:
		while not m.loaded():
			await get_tree().process_frame
		await get_tree().process_frame
		_m.suite.clear()
		if k % 10 == 0:
			print("  tour %d : %d Mo, %d objets, %d ressources, %d noeuds, %d orphelins" % [k, int(OS.get_static_memory_usage() / 1048576.0), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
		m.request_station(id)
	while not m.loaded():
		await get_tree().process_frame
	print("V31 CHARGEMENTS %s : %d tours en %d s, %d Mo, %s" % [id, tours + 1, (Time.get_ticks_msec() - t0) / 1000, int(OS.get_static_memory_usage() / 1048576.0), "OK" if _m.fautes == 0 else "%d fautes" % _m.fautes])
	get_tree().quit(mini(_m.fautes, 1))


func _note(n: Node) -> void:
	var p := n.get_parent()
	var s := "%s %s dans %s" % [n.get_class(), n.name, p.get_script().resource_path if p and p.get_script() else (p.get_class() if p else "")]
	if _m.attend:
		_m.attend = false
		print("    puis ", s)
	_m.suite.append(s)