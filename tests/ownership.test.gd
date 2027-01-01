# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const Flow := preload("fixtures/flow.gd")
const F := preload("fixtures/factory.gd")


class WithDefaults extends "fixtures/required_args.gd":
	func _init(initial: int = 16) -> void:
		super(initial)


class InheritedRequired extends "fixtures/required_args.gd":
	pass


class StoredFields extends Resource:
	@export var 数量 := 1
	@export_storage var _notes: Dictionary[String, Variant] = {}
	@export_storage var private_value := "not selected"


func test_only_the_effective_constructor_needs_to_accept_no_arguments() -> void:
	expect_false(JRes.Profile.new().allow_type(InheritedRequired, ["power"], &"required"))
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(WithDefaults, ["power"], &"defaults"))
	var value := WithDefaults.new()
	expect_equal(value.power, 16)
	value.power = 8
	var copy := JRes.parse(JRes.stringify(value, profile), WithDefaults, profile) as WithDefaults
	expect_not_null(copy)
	if copy:
		expect_equal(copy.power, 8)


func test_explicit_storage_properties_use_godot_names_and_variant_metadata() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(StoredFields, ["数量", "_notes"], &"记录"))
	var original := StoredFields.new()
	original.数量 = 36
	original._notes = {"items": [2, true, null], "factor": 0.5}
	var text := JRes.stringify(original, profile)
	expect_false(text.contains("private_value"))
	var copy := JRes.parse(text, StoredFields, profile) as StoredFields
	expect_not_null(copy)
	if copy:
		expect_equal(copy.数量, 36)
		expect_equal(copy._notes, original._notes)
		expect_true(copy._notes.is_same_typed(original._notes))


func test_container_base_script_does_not_require_permission_to_instantiate_it() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResCombo, ["steps", "variants"]))
	expect_true(profile.allow_type(JResTestCritical, ["power", "multiplier"]))
	var item := JResTestCritical.new()
	var combo := JResCombo.new()
	combo.steps = [item, null]
	combo.variants = {&"alias": item}
	var copy := JRes.parse(JRes.stringify(combo, profile), JResCombo, profile) as JResCombo
	expect_not_null(copy)
	if copy:
		expect_equal(copy.steps.get_typed_script(), JResHit)
		expect_equal(copy.variants.get_typed_value_script(), JResHit)
		expect_true(copy.steps[0] is JResTestCritical)
		expect_true(is_same(copy.variants[&"alias"], copy.steps[0]))
	combo.steps = [JResHit.new()]
	var report := JRes.Report.new()
	expect_empty(JRes.stringify(combo, profile, report))
	expect_equal(report.path, "$.steps[0]")


func test_property_order_and_refusal_match_direct_godot_assignment() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(Flow, ["refused", "second", "first"], &"flow"))
	var data := {"$version": 1, "$schema": 1, "$type": "flow", "second": 5, "refused": -1, "first": 6}
	var native := Flow.new()
	native.first = 6
	native.second = 5
	native.refused = -1
	var output := JRes.to_native(data, Flow, profile) as Flow
	expect_not_null(output)
	if output:
		expect_equal(output.assignments, native.assignments)
		expect_equal(output.first, 6)
		expect_equal(output.second, native.second)
		expect_equal(output.refused, native.refused)
		var saved := JRes.from_native(output, profile)
		expect_equal(saved.second, 11)
		expect_equal(saved.refused, 7)
		expect_equal(output.assignments, ["first", "second", "refused"])


func test_editor_hints_are_not_data_validation_rules() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResHit, ["power"]))
	expect_true(profile.allow_type(JResTestValues, ["mode"]))
	var data := JRes.from_native(F.hit(-5), profile)
	expect_equal(data.power, -5)
	var hit := JRes.to_native(data, JResHit, profile) as JResHit
	expect_equal(hit.power, -5)
	var mode := JRes.from_native(JResTestValues.new(), profile)
	mode.mode = 3
	var direct := JResTestValues.new()
	direct.set("mode", 3)
	var result := JRes.to_native(mode, JResTestValues, profile)
	expect_equal(result.get("mode"), direct.get("mode"))


func test_plain_dictionary_key_order_and_reserved_prefix_roundtrip() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, ["options"]))
	var sample := JResTestValues.new()
	sample.options = {"z": 2, "$ref": "ordinary", "$$ref": 4, "a": {"$type": "text"}, "": null}
	var text := JRes.stringify(sample, profile)
	var output := JRes.parse(text, JResTestValues, profile) as JResTestValues
	expect_not_null(output)
	if output:
		expect_equal(output.options.keys(), sample.options.keys())
		expect_equal(output.options, sample.options)
		expect_equal(JRes.stringify(output, profile), text)


func test_callbacks_cannot_mutate_the_source_record() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResHit, ["power", "offset"]))
	expect_true(profile.validate_field(&"JResHit", "offset", func(point: Array) -> bool:
		point[0] = 100
		return true))
	expect_true(profile.validate_with(&"JResHit", func(data: Dictionary) -> bool:
		data.power = 100
		return true))
	var data := JRes.from_native(F.hit(3), profile)
	var result := JRes.to_native(data, JResHit, profile) as JResHit
	expect_equal(data.offset[0], -1.25)
	expect_equal(result.offset.x, -1.25)
	expect_equal(data.power, 3)
	expect_equal(result.power, 3)


func test_resource_cache_refresh_only_touches_allowed_fields_once() -> void:
	var types: Dictionary = ProjectSettings.get_setting("jres/types")
	var configured := types.duplicate(true)
	configured["JResTestMeter"] = PackedStringArray(["charge"])
	ProjectSettings.set_setting("jres/types", configured)
	var path := "res://.godot/refresh-%d.jres" % Time.get_ticks_usec()
	var original := JResTestMeter.new()
	expect_equal(ResourceSaver.save(original, path), OK)
	var active := ResourceLoader.load(path) as JResTestMeter
	expect_not_null(active)
	if active:
		active.secret = "keep me"
		original.charge = 27
		expect_equal(ResourceSaver.save(original, path), OK)
		JResTestMeter.constructions = 0
		JResTestMeter.assignments = 0
		var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		expect_true(is_same(loaded, active))
		expect_equal(active.charge, 27)
		expect_equal(active.secret, "keep me")
		expect_equal(JResTestMeter.assignments, 1)
		expect_equal(JResTestMeter.constructions, 0)
	ProjectSettings.set_setting("jres/types", types)
	expect_equal(DirAccess.remove_absolute(path), OK)
