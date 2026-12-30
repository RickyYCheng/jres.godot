extends VestTest

const ALPHA := preload("res://examples/alpha.jres")
const BETA := preload("res://examples/beta.jres")
const SHARED := preload("res://examples/shared.jres")
const PATH := "res://examples/alpha.jres"


func test_native_preload_and_load_use_the_same_resource() -> void:
	var item := load(PATH) as JResCombo
	expect_not_null(item)
	expect_true(is_same(ALPHA, item))
	expect_true(is_same(ALPHA.shared_hit, SHARED))
	expect_true(is_same(BETA.shared_hit, SHARED))
	expect_true(is_same(ALPHA.embedded, ALPHA.steps[3]))
	expect_equal(SHARED.power, 23)
	expect_equal(item.resource_path, PATH)
	expect_equal(item.shared_hit.resource_path, "res://examples/shared.jres")
	expect_equal(item.embedded.resource_path, "")


func test_cache_ignore_and_deep_ignore() -> void:
	var fresh := ResourceLoader.load(PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE) as JResCombo
	expect_not_null(fresh)
	if fresh:
		expect_false(is_same(fresh, ALPHA))
		expect_true(is_same(fresh.shared_hit, SHARED))
	var deep := ResourceLoader.load(PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as JResCombo
	expect_not_null(deep)
	if deep:
		expect_false(is_same(deep.shared_hit, SHARED))
		expect_equal(deep.shared_hit.power, 23)
		expect_equal(deep.shared_hit.resource_path, SHARED.resource_path)
		expect_true(is_same(ResourceLoader.get_cached_ref(SHARED.resource_path), SHARED))


func test_dependency_metadata_from_registered_ids() -> void:
	expect_true(ResourceLoader.exists(PATH))
	expect_true(ResourceLoader.exists(PATH, "JResCombo"))
	var deps := ResourceLoader.get_dependencies(PATH)
	expect_equal(deps.size(), 3)
	var paths := []
	for dep in deps:
		paths.append(dep.split("::")[-1])
	expect_contains(paths, SHARED.resource_path)
	expect_contains(paths, "res://examples/combo.gd")
	expect_contains(paths, "res://examples/hit.gd")
	expect_equal(ResourceLoader.get_resource_type(PATH), "Resource")


func test_saver_is_selective() -> void:
	expect_contains(ResourceSaver.get_recognized_extensions(ALPHA), "jres")
	expect_contains(ResourceSaver.get_recognized_extensions(ALPHA), "tres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(Resource.new()), "jres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(JResTestMeter.new()), "jres")
	expect_does_not_contain(ResourceSaver.get_recognized_extensions(JResHit), "jres")


func test_external_file_is_not_a_native_resource() -> void:
	var path := "user://external-%d.jres" % Time.get_ticks_usec()
	expect_equal(JRes.save(SHARED, path), OK)
	expect_false(ResourceLoader.exists(path))
	expect_equal(ResourceLoader.get_resource_type(path), "")
	expect_equal(ResourceSaver.save(SHARED, path), ERR_FILE_UNRECOGNIZED)
	var copy := JRes.load(path, JResHit) as JResHit
	expect_not_null(copy)
	if copy:
		expect_equal(copy.power, 23)
		expect_true(copy.resource_path.is_empty())
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_project_authority_does_not_leak_into_external_api() -> void:
	var report := JRes.Report.new()
	expect_null(JRes.load(PATH, JResCombo, null, report))
	expect_not_equal(report.error, OK)
	expect_empty(JRes.stringify(ALPHA, null, report))
	expect_not_equal(report.error, OK)
	expect_not_empty(JRes.stringify(SHARED, null, report))
	expect_equal(report.error, OK)


func test_native_save_and_cold_read() -> void:
	var path := "res://.godot/check-%d.jres" % Time.get_ticks_usec()
	expect_equal(ResourceSaver.save(ALPHA, path), OK)
	var data := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	expect_equal(data.shared_hit, {"$ref": "effects.spark"})
	expect_equal(data.embedded.power, 37)
	var item := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as JResCombo
	expect_not_null(item)
	if item:
		expect_equal(item.steps.size(), 4)
		expect_true(is_same(item.shared_hit, SHARED))
	expect_equal(DirAccess.remove_absolute(path), OK)
