extends SceneTree
## Headless test runner:
##   godot --headless --path client -s res://tests/run_tests.gd
## Exit code 0 = every test passed. Tests are the test_* methods of the scripts in TEST_SCRIPTS;
## each gets a fresh instance and reports failures through check()/fail().

const TEST_SCRIPTS := [
	"res://tests/test_golden_traces.gd",
	"res://tests/test_weapon_table.gd",
	"res://tests/test_weapon_rules.gd",
	"res://tests/test_fun_pass.gd",
	"res://tests/test_owner_pass_v2.gd",
	"res://tests/test_owner_pass_v2_rules.gd",
	"res://tests/test_owner_pass_v2_set_pieces.gd",
	"res://tests/test_owner_pass_v2_stuck.gd",
	"res://tests/test_teams.gd",
	"res://tests/test_battle_royale.gd",
	"res://tests/test_royale_loot.gd",
	"res://tests/test_room_royale_ui.gd",
	"res://tests/test_health.gd",
	"res://tests/test_balance.gd",
	"res://tests/test_special_powers.gd",
	"res://tests/test_special_power_view.gd",
	"res://tests/test_state_coverage.gd",
	"res://tests/test_rollback.gd",
	"res://tests/test_protocol.gd",
	"res://tests/test_mix.gd",
	"res://tests/test_presentation.gd",
	"res://tests/test_hud.gd",
	"res://tests/test_menus.gd",
	"res://tests/test_polish.gd",
	"res://tests/test_review_fixes.gd",
	"res://tests/test_final_round.gd",
	"res://tests/test_warmup.gd",
	"res://tests/test_particles.gd",
	"res://tests/test_match_vfx.gd",
	"res://tests/test_sound_juice.gd",
	"res://tests/test_input_feel.gd",
	"res://tests/test_finish.gd",
	"res://tests/test_anim_juice.gd",
	"res://tests/test_fx_sprites.gd",
	"res://tests/test_draw_caches.gd",
	"res://tests/test_art_pack_v11.gd",
]


func _initialize() -> void:
	var failed := 0
	var passed := 0
	var only := OS.get_environment("RANGBAAZI_TEST")
	for path in TEST_SCRIPTS:
		var script: GDScript = load(path)
		if script == null:
			printerr("FAIL could not load %s" % path)
			failed += 1
			continue
		for method in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_") or (only != "" and not name.contains(only)):
				continue
			var case: RefCounted = script.new()
			var started := Time.get_ticks_msec()
			case.call(name)
			var errors: Array = case.get("errors")
			var ms := Time.get_ticks_msec() - started
			if errors.is_empty():
				passed += 1
				print("PASS %s (%d ms)" % [name, ms])
			else:
				failed += 1
				printerr("FAIL %s: %s" % [name, "\n    ".join(errors)])
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
