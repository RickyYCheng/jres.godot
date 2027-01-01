# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const F := preload("fixtures/factory.gd")


func _reject(data: Dictionary, profile: JRes.Profile = null) -> void:
	var report := JRes.Report.new()
	if profile == null:
		profile = F.rules()
	JResTestMeter.constructions = 0
	JResTestMeter.assignments = 0
	var result := JRes.to_native(data, JResTestMeter, profile, report)
	expect_null(result)
	expect_not_equal(report.error, OK)
	expect_equal(JResTestMeter.constructions, 0)
	expect_equal(JResTestMeter.assignments, 0)


func test_allowlisted_constructors_run_only_after_validation() -> void:
	var profile := F.rules()
	JResTestMeter.constructions = 0
	JResTestMeter.assignments = 0
	var result := JRes.to_native(F.meter_data(), JResTestMeter, profile) as JResTestMeter
	expect_not_null(result)
	expect_equal(JResTestMeter.constructions, 1)
	expect_equal(JResTestMeter.assignments, 1)
	if result:
		expect_equal(result.charge, 15)
		expect_equal(result.hit.power, 37)


func test_default_deny_and_wrong_expected_type() -> void:
	_reject(F.meter_data(), JRes.Profile.new())
	var report := JRes.Report.new()
	expect_null(JRes.to_native(F.meter_data(), JResHit, F.rules(), report))
	expect_not_equal(report.error, OK)
	expect_null(JRes.to_native(F.meter_data(), null, F.rules(), report))
	expect_not_equal(report.error, OK)
	expect_empty(JRes.from_native(F.hit(), JRes.Profile.new(), report))
	expect_not_equal(report.error, OK)


func test_writing_never_visits_unlisted_fields() -> void:
	var item := JResTestMeter.new()
	item.unsafe = JResHit
	item.secret = "local-value"
	item.set_meta("private", "never-export")
	var text := JRes.stringify(item, F.rules())
	expect_not_empty(text)
	for word in ["secret", "local-value", "internal", "hidden", "private", "never-export", ".gd", "res://", "unsafe", "script"]:
		expect_false(text.contains(word))
	var data := JSON.parse_string(text) as Dictionary
	expect_equal(data.keys().size(), 5)


func test_unsafe_field_or_type_cannot_be_registered() -> void:
	for name in ["script", "unsafe", "resource_path", "missing", "metadata/private", "hit"]:
		var profile := JRes.Profile.new()
		expect_false(profile.allow_type(JResTestMeter, ["hit", name]))
		expect_false(profile.is_valid())
	for id in ["GDScript", "Script", "Node", "PackedScene", "Resource"]:
		var profile := JRes.Profile.new()
		expect_false(profile.allow_builtin(id, ["script"]))
		expect_false(profile.is_valid())


func test_input_cannot_set_unlisted_or_engine_fields() -> void:
	for name in ["secret", "internal", "script", "resource_path", "metadata/test", "$code", "$id"]:
		var data := F.meter_data()
		data[name] = "not-a-field"
		_reject(data)
	var missing := F.meter_data()
	missing.erase("charge")
	_reject(missing)


func test_nested_values_are_checked_before_any_target_construction() -> void:
	for malformed: Variant in [false, 0.1, "10", null, -1, 2000, [], {}]:
		var data := F.meter_data()
		data.hit.power = malformed
		_reject(data)
	var missing := F.meter_data()
	missing.hit.erase("power")
	_reject(missing)


func test_type_and_reference_ids_do_not_accept_paths_or_scripts() -> void:
	for tag: Variant in ["GDScript", "Script", "res://examples/hit.gd", "user://x.jres", "uid://foo", null, [], {}]:
		var data := F.meter_data()
		data.hit["$type"] = tag
		_reject(data)
		data.hit = {"$ref": tag}
		_reject(data)


func test_unknown_and_mismatched_registered_references() -> void:
	var data := F.meter_data()
	data.hit = {"$ref": "hits.missing"}
	_reject(data)
	var profile := F.rules()
	expect_true(profile.allow_reference("hits.missing", F.combo()))
	_reject(data, profile)
	data.hit = {"$ref": 42}
	_reject(data)
	data.hit = {"$ref": 1, "$type": "JResHit"}
	_reject(data)


func test_wrong_type_and_duplicate_inline_ids() -> void:
	var profile := F.rules()
	var data := JRes.from_native(F.combo(), profile)
	var report := JRes.Report.new()
	data.steps[2]["$id"] = data.embedded["$id"]
	expect_null(JRes.to_native(data, JResCombo, profile, report))
	expect_not_equal(report.error, OK)
	var wrong := F.meter_data()
	wrong.hit = JRes.from_native(F.combo(), profile)
	wrong.hit.erase("$version")
	wrong.hit.erase("$schema")
	_reject(wrong)


func test_direct_data_only_accepts_json_values() -> void:
	for value: Variant in [JResHit, F.hit(), Callable(self, "get_class"), Signal(), RID(), INF, NAN, &"string"]:
		var data := F.meter_data()
		data.charge = value
		_reject(data)


func test_invalid_or_duplicate_keys_and_invalid_versions() -> void:
	var profile := F.rules()
	var text := JSON.stringify(F.meter_data())
	var report := JRes.Report.new()
	for invalid: String in ["", "[]", "{", text + "x", text.left(-1) + ",}", text.left(-1) + ', "charge":5}',
			text.replace('"charge":15', '"charge":01'), text.replace('"charge":15', '"charge":1e9999')]:
		expect_null(JRes.parse(invalid, JResTestMeter, profile, report))
		expect_not_equal(report.error, OK)
	for bad: Variant in [2, "1", false, {}, null]:
		var data := F.meter_data()
		data["$version"] = bad
		_reject(data)
		data = F.meter_data()
		data["$schema"] = bad
		_reject(data)


func test_budget_counts_plain_text_and_nested_input() -> void:
	var report := JRes.Report.new()
	var profile := F.rules()
	var text := JSON.stringify(F.meter_data())
	profile.max_bytes = 12
	expect_null(JRes.parse(text, JResTestMeter, profile, report))
	_reject(F.meter_data(), profile)
	profile = F.rules()
	profile.max_items = 4
	expect_null(JRes.parse(text, JResTestMeter, profile, report))
	_reject(F.meter_data(), profile)
	profile = F.rules()
	profile.max_depth = 2
	expect_null(JRes.parse(text, JResTestMeter, profile, report))
	_reject(F.meter_data(), profile)


func test_error_location_does_not_expose_values() -> void:
	var data := F.meter_data()
	data.hit.offset[1] = "sensitive"
	var report := JRes.Report.new()
	expect_null(JRes.to_native(data, JResTestMeter, F.rules(), report))
	expect_equal(report.path, "$.hit.offset[1]")
	expect_false(str(report).contains("sensitive"))
	expect_not_null(JRes.to_native(F.meter_data(), JResTestMeter, F.rules(), report))
	expect_equal(report.error, OK)
	expect_empty(report.path)


func test_validator_applies_on_write_and_read() -> void:
	var profile := F.rules()
	expect_true(profile.validate_with(&"JResTestMeter", func(data: Dictionary) -> bool: return data.charge <= 10))
	_reject(F.meter_data(), profile)
	var report := JRes.Report.new()
	expect_empty(JRes.stringify(JResTestMeter.new(), profile, report))
	expect_not_equal(report.error, OK)
	var accepted := F.meter_data()
	accepted.charge = 10
	expect_not_null(JRes.to_native(accepted, JResTestMeter, profile, report))
	expect_equal(report.error, OK)


func test_different_profiles_do_not_share_permissions() -> void:
	var first := F.rules()
	var second := JRes.Profile.new()
	expect_true(second.allow_type(JResTestMeter, ["charge"]))
	var meter := JResTestMeter.new()
	expect_equal(JRes.from_native(meter, first).size(), 5)
	expect_equal(JRes.from_native(meter, second).size(), 4)
	_reject(F.meter_data(), second)
	expect_not_null(JRes.to_native(F.meter_data(), JResTestMeter, first))
