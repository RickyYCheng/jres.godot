extends VestTest

const F := preload("fixtures/factory.gd")


func test_native_reload_restores_inline_data_and_updates_shared_instance() -> void:
	var prefix := "res://.godot/reload-%d" % Time.get_ticks_usec()
	var parent_path := prefix + "-combo.jres"
	var child_path := prefix + "-hit.jres"
	expect_equal(ResourceSaver.save(F.hit(12), child_path), OK)
	var child := ResourceLoader.load(child_path) as JResHit
	expect_not_null(child)
	var combo := F.combo(child)
	expect_equal(ResourceSaver.save(combo, parent_path), OK)
	var first := ResourceLoader.load(parent_path) as JResCombo
	expect_not_null(first)
	if first:
		expect_true(is_same(first.shared_hit, child))
		expect_equal(ResourceSaver.save(F.hit(20), child_path), OK)
		combo.title = "Replacement"
		expect_equal(ResourceSaver.save(combo, parent_path), OK)
		var fresh := ResourceLoader.load(parent_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResCombo
		expect_equal(fresh.shared_hit.power, 20)
		expect_equal(first.shared_hit.power, 12)
		var replaced := ResourceLoader.load(parent_path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as JResCombo
		expect_not_null(replaced)
		if replaced:
			expect_true(is_same(replaced, first))
			expect_true(is_same(replaced.shared_hit, child))
			expect_equal(child.power, 20)
			expect_equal(first.title, "Replacement")
			expect_true(is_same(first.embedded, first.steps[0]))
	expect_equal(DirAccess.remove_absolute(parent_path), OK)
	expect_equal(DirAccess.remove_absolute(child_path), OK)


func test_repeated_paths_do_not_inline_resource_data() -> void:
	var path := "res://.godot/repeat-%d.jres" % Time.get_ticks_usec()
	expect_equal(ResourceSaver.save(F.hit(), path), OK)
	var child := ResourceLoader.load(path) as JResHit
	expect_not_null(child)
	if child:
		child.power = 100
		expect_equal(ResourceSaver.save(child), OK)
		var parsed := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
		expect_equal(parsed["$type"], "JResHit")
		expect_false(parsed.has("$ref"))
		expect_equal(parsed.power, 100)
		var combo := F.combo(child)
		combo.steps.append(child)
		combo.variants[&"shared"] = child
		var folder := path.get_basename() + "-parent.jres"
		expect_equal(ResourceSaver.save(combo, folder), OK)
		var saved := JSON.parse_string(FileAccess.get_file_as_string(folder)) as Dictionary
		expect_equal(saved.shared_hit, {"$ref": ResourceUID.path_to_uid(path)})
		expect_equal(saved.steps.back(), saved.shared_hit)
		expect_equal(saved.variants.shared, saved.shared_hit)
		expect_false(ProjectSettings.has_setting("jres/references"))
		var nested := ResourceLoader.load(folder, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResCombo
		expect_not_null(nested)
		if nested:
			expect_true(is_same(nested.shared_hit, nested.variants[&"shared"]))
			expect_true(is_same(nested.shared_hit, nested.steps.back()))
			expect_false(is_same(nested.shared_hit, child))
		expect_equal(DirAccess.remove_absolute(folder), OK)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_direct_api_saves_allowed_fields_without_file_access_by_reference() -> void:
	var profile := F.rules()
	var report := JRes.Report.new()
	var path := "res://.godot/orphan-%d.jres" % Time.get_ticks_usec()
	expect_equal(ResourceSaver.save(F.hit(), path), OK)
	var child := ResourceLoader.load(path) as JResHit
	expect_not_null(child)
	if child:
		var snapshot := JRes.stringify(F.combo(child), profile, report)
		expect_not_empty(snapshot)
		expect_false(snapshot.contains("res://"))
		expect_false(snapshot.contains("uid://"))
		var copy := JRes.parse(snapshot, JResCombo, profile, report) as JResCombo
		expect_not_null(copy)
		if copy:
			expect_equal(copy.shared_hit.power, child.power)
			expect_false(is_same(copy.shared_hit, child))
			expect_true(copy.shared_hit.resource_path.is_empty())
		expect_true(profile.allow_reference("known", child))
		var encoded := JRes.stringify(F.combo(child), profile, report)
		expect_not_empty(encoded)
		expect_false(encoded.contains("res://"))
	expect_equal(DirAccess.remove_absolute(path), OK)
