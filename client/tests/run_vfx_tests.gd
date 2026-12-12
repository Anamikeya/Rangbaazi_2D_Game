extends SceneTree
## Runs the match-effects tests alone (test_particles.gd, test_match_vfx.gd):
##   godot --headless --path client -s res://tests/run_vfx_tests.gd
## Exit 0 = pass. They are meant to be listed in run_tests.gd's TEST_SCRIPTS as well.

const SCRIPTS := ["res://tests/test_particles.gd", "res://tests/test_match_vfx.gd"]


func _initialize() -> void:
	var failed := 0
	for path: String in SCRIPTS:
		var script: GDScript = load(path)
		for method in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var case: RefCounted = script.new()
			case.call(name)
			var errors: Array = case.get("errors")
			if errors.is_empty():
				print("PASS %s" % name)
			else:
				failed += 1
				printerr("FAIL %s: %s" % [name, "\n    ".join(errors)])
	quit(1 if failed > 0 else 0)
