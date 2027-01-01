# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const F := preload("fixtures/factory.gd")


func _path() -> String:
	return "user://jres-test-%d-%d.jres" % [OS.get_process_id(), Time.get_ticks_usec()]


func test_save_overwrite_and_validate_before_writing() -> void:
	var profile := F.rules()
	var report := JRes.Report.new()
	var path := _path()
	expect_equal(JRes.save(F.hit(1000), path, profile, report), OK)
	var first := JRes.load(path, JResHit, profile, report) as JResHit
	expect_not_null(first)
	if first:
		expect_equal(first.power, 1000)
	expect_equal(JRes.save(F.hit(4), path, profile, report), OK)
	expect_equal(FileAccess.get_file_as_string(path), JRes.stringify(F.hit(4), profile))
	var second := JRes.load(path, JResHit, profile, report) as JResHit
	expect_not_null(second)
	if second:
		expect_equal(second.power, 4)
		expect_true(second.resource_path.is_empty())
	var bytes := FileAccess.get_file_as_bytes(path)
	expect_not_empty(bytes)
	expect_not_equal(JRes.save(F.hit(-1), path, profile, report), OK)
	expect_equal(report.path, "$.power")
	expect_equal(FileAccess.get_file_as_bytes(path), bytes)
	profile.max_bytes = 12
	expect_not_equal(JRes.save(F.hit(), path, profile, report), OK)
	expect_equal(FileAccess.get_file_as_bytes(path), bytes)
	expect_null(JRes.load(path, JResHit, profile, report))
	expect_not_equal(report.error, OK)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_wrong_extension_missing_path_and_directory_conflict() -> void:
	var profile := F.rules()
	var report := JRes.Report.new()
	var path := _path()
	expect_null(JRes.load(path, JResHit, profile, report))
	expect_not_equal(report.error, OK)
	expect_not_equal(JRes.save(F.hit(), path + ".tres", profile, report), OK)
	expect_false(FileAccess.file_exists(path + ".tres"))
	expect_not_equal(JRes.save(F.hit(), path + "/missing.jres", profile, report), OK)
	expect_equal(DirAccess.make_dir_absolute(path), OK)
	var file := FileAccess.open(path, FileAccess.WRITE)
	var open_error := FileAccess.get_open_error()
	expect_null(file)
	expect_not_equal(open_error, OK)
	expect_equal(JRes.save(F.hit(), path, profile, report), open_error)
	expect_equal(report.error, open_error)
	expect_true(DirAccess.dir_exists_absolute(path))
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_failed_read_does_not_change_file() -> void:
	var path := _path()
	var invalid := "not a JSON file"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(invalid)
	file.close()
	var report := JRes.Report.new()
	expect_null(JRes.load(path, JResHit, F.rules(), report))
	expect_not_equal(report.error, OK)
	expect_equal(FileAccess.get_file_as_string(path), invalid)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_utf8_bom_matches_file_access_and_counts_toward_file_size() -> void:
	var path := _path()
	var text := JRes.stringify(F.hit(74))
	var bytes := PackedByteArray([0xef, 0xbb, 0xbf])
	bytes.append_array(text.to_utf8_buffer())
	var file := FileAccess.open(path, FileAccess.WRITE)
	expect_true(file.store_buffer(bytes))
	file.close()
	expect_equal(FileAccess.get_file_as_string(path), text)
	var report := JRes.Report.new()
	var rules := F.rules()
	rules.max_bytes = bytes.size()
	var hit := JRes.load(path, JResHit, rules, report) as JResHit
	expect_not_null(hit, str(report))
	if hit:
		expect_equal(hit.power, 74)
	rules.max_bytes -= 1
	expect_null(JRes.load(path, JResHit, rules, report))
	expect_not_equal(report.error, OK)
	expect_equal(FileAccess.get_file_as_bytes(path), bytes)
	expect_equal(DirAccess.remove_absolute(path), OK)


func test_data_migration_before_construction() -> void:
	var profile := F.rules()
	profile.version = 2
	expect_true(profile.migrate_from(1, func(data: Dictionary) -> Dictionary:
		data.charge = data.old_charge
		data.erase("old_charge")
		data["$schema"] = 2
		return data))
	var data := F.meter_data()
	data.old_charge = data.charge
	data.erase("charge")
	var result := JRes.to_native(data, JResTestMeter, profile) as JResTestMeter
	expect_not_null(result)
	if result:
		expect_equal(result.charge, 15)
		expect_equal(JRes.from_native(result, profile)["$schema"], 2)
	expect_equal(data["$schema"], 1)
	expect_false(data.has("charge"))
	JResTestMeter.constructions = 0
	data.old_charge = -1
	var report := JRes.Report.new()
	expect_null(JRes.to_native(data, JResTestMeter, profile, report))
	expect_equal(JResTestMeter.constructions, 0)
	expect_not_equal(report.error, OK)


func test_nested_conversion_keeps_its_own_state() -> void:
	var profile := F.rules()
	expect_true(profile.validate_with(&"JResCombo", func(_data: Dictionary) -> bool:
		var inner := F.rules()
		var result := JRes.parse(JRes.stringify(F.hit(42), inner), JResHit, inner) as JResHit
		return result != null and result.power == 42))
	var result := JRes.parse(JRes.stringify(F.combo(), profile), JResCombo, profile) as JResCombo
	expect_not_null(result)
	if result:
		expect_true(is_same(result.steps[0], result.embedded))
		expect_equal(result.embedded.power, 37)
