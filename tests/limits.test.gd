# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const F := preload("fixtures/factory.gd")
const Adjusted := preload("fixtures/adjusted.gd")
const Required := preload("fixtures/required_args.gd")


func test_exact_type_registration_and_allowed_polymorphism() -> void:
	var profile := F.rules()
	var report := JRes.Report.new()
	var combo := JResCombo.new()
	var critical := JResTestCritical.new()
	critical.power = 18
	combo.embedded = critical
	combo.steps.append(critical)
	expect_empty(JRes.from_native(combo, profile, report))
	expect_not_equal(report.error, OK)
	expect_true(profile.allow_type(JResTestCritical, ["power", "offset", "multiplier"], &"critical"))
	var text := JRes.stringify(combo, profile, report)
	expect_not_empty(text)
	expect_contains(text, "critical")
	var restored := JRes.parse(text, JResCombo, profile, report) as JResCombo
	expect_not_null(restored)
	if restored:
		expect_true(restored.embedded is JResTestCritical)
		expect_equal(restored.embedded.power, 18)
		expect_equal(restored.steps[0].get("multiplier"), 1.5)
		expect_true(is_same(restored.steps[0], restored.embedded))


func test_required_constructor_arguments_rejected_at_registration() -> void:
	var profile := JRes.Profile.new()
	expect_false(profile.allow_type(Required, ["power"], &"required"))
	expect_false(profile.is_valid())


func test_storage_fields_keep_declared_container_types() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestItem, ["notes", "journal"]))
	var item := JResTestItem.new()
	item.notes = ["a", "b"]
	item.journal = {"first": 1}
	var report := JRes.Report.new()
	var data := JRes.from_native(item, profile, report)
	expect_not_empty(data, str(report))
	var restored := JRes.to_native(data, JResTestItem, profile, report) as JResTestItem
	expect_not_null(restored, str(report))
	if restored:
		expect_equal(restored.notes.get_typed_builtin(), TYPE_STRING)
		expect_equal(restored.journal.get_typed_value_builtin(), TYPE_INT)
		expect_equal(restored.journal, item.journal)


func test_self_reference_survives_write_and_read() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestItem, ["child", "amount"]))
	var report := JRes.Report.new()
	var item := JResTestItem.new()
	item.child = item
	var encoded := JRes.stringify(item, profile, report)
	item.child = null
	expect_not_empty(encoded)
	expect_equal(report.error, OK)
	var result := JRes.parse(encoded, JResTestItem, profile, report) as JResTestItem
	expect_not_null(result)
	if result:
		expect_true(is_same(result, result.child))
		expect_equal(JRes.stringify(result, profile), encoded)
		result.child = null
	var data := JRes.from_native(item, profile)
	data.child = {"$type": "JResTestItem", "$id": 1, "amount": 1, "child": {"$ref": 1}}
	var nested := JRes.to_native(data, JResTestItem, profile, report) as JResTestItem
	expect_not_null(nested)
	if nested:
		expect_true(is_same(nested.child, nested.child.child))
		nested.child.child = null
	data.child.child = {"$ref": 2}
	expect_null(JRes.to_native(data, JResTestItem, profile, report))
	expect_equal(report.path, "$.child.child")


func test_builtin_setters_match_godot_and_explicit_rules_can_reject() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_builtin(&"Gradient", ["offsets", "colors", "interpolation_mode"]))
	expect_true(profile.allow_builtin(&"RectangleShape2D", ["size"]))
	var report := JRes.Report.new()
	var gradient := Gradient.new()
	var data := JRes.from_native(gradient, profile, report)
	var restored := JRes.to_native(data, &"Gradient", profile, report) as Gradient
	expect_not_null(restored, str(report))
	if restored:
		expect_equal(gradient.offsets, restored.offsets)
		expect_equal(gradient.colors, restored.colors)
	data.offsets = [0.1]
	var native := Gradient.new()
	native.offsets = PackedFloat32Array([0.1])
	native.colors = gradient.colors
	var adjusted := JRes.to_native(data, &"Gradient", profile, report) as Gradient
	expect_not_null(adjusted, str(report))
	if adjusted:
		expect_equal(adjusted.offsets, native.offsets)
		expect_equal(adjusted.colors, native.colors)
		expect_equal(JRes.from_native(adjusted, profile), JRes.from_native(native, profile))
	expect_true(profile.validate_with(&"Gradient", func(input: Dictionary) -> bool:
		return input.offsets.size() * 4 == input.colors.size()))
	expect_null(JRes.to_native(data, &"Gradient", profile, report))
	expect_not_equal(report.error, OK)
	var shape := JRes.from_native(RectangleShape2D.new(), profile)
	expect_true(profile.validate_with(&"RectangleShape2D", func(input: Dictionary) -> bool:
		return input["size"][0] >= 0 and input["size"][1] >= 0))
	shape.size = [-2.0, 5.0]
	expect_null(JRes.to_native(shape, &"RectangleShape2D", profile, report))
	expect_not_equal(report.error, OK)


func test_normalizing_setter_returns_usable_resource_and_saves_adjusted_value() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(Adjusted, ["amount"], &"gauge"))
	var data := {"$version": 1, "$schema": 1, "$type": "gauge", "amount": 120}
	var report := JRes.Report.new()
	var result := JRes.to_native(data, Adjusted, profile, report) as Adjusted
	expect_not_null(result)
	expect_equal(report.error, OK)
	if result:
		expect_equal(result.previous, 120)
		expect_equal(result.amount, 100)
		expect_equal(JRes.from_native(result, profile).amount, 100)
		expect_equal(data.amount, 120)
	expect_true(profile.validate_field(&"gauge", "amount", func(value: Variant) -> bool: return value <= 100))
	expect_null(JRes.to_native(data, Adjusted, profile, report))
	expect_not_equal(report.error, OK)


func test_plain_data_cannot_supply_dynamic_objects() -> void:
	var profile := F.rules()
	expect_true(profile.allow_type(JResTestValues, ["raw", "anything"]))
	var sample := JResTestValues.new()
	var report := JRes.Report.new()
	for item: Variant in [JResHit, F.hit(), Callable(), Signal(), RID(), Vector2.ONE]:
		sample.raw = [{"nested": [item]}]
		expect_empty(JRes.stringify(sample, profile, report))
		expect_not_equal(report.error, OK)
	sample.raw = []
	var data := JRes.from_native(sample, profile)
	data.anything = {"$type": "JResHit", "power": 50, "offset": [0, 0]}
	expect_null(JRes.to_native(data, JResTestValues, profile, report))
	expect_not_equal(report.error, OK)


func test_malformed_numeric_and_tagged_values() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestValues, F.VALUES))
	expect_true(profile.validate_field(&"JResTestValues", "mode", func(value: Variant) -> bool:
		return value in [JResTestValues.Mode.FIRST, JResTestValues.Mode.SECOND]))
	var report := JRes.Report.new()
	var data := JRes.from_native(JResTestValues.new(), profile)
	for name in ["bytes", "point", "ids", "mode", "tint", "speed", "vectors", "number", "counts"]:
		var invalid: Dictionary = {
			"bytes": [256], "point": [2, 2.5, 1], "ids": [1.25], "mode": 3,
			"tint": [1, 0, 0], "speed": true, "vectors": [1, 2, 3],
			"number": {"$i64": "01"}, "counts": {"01": 1},
		}
		var changed := data.duplicate(true)
		changed[name] = invalid[name]
		expect_null(JRes.to_native(changed, JResTestValues, profile, report), name)
		expect_not_equal(report.error, OK, name)


func test_subresource_named_id_reuse_and_local_reference_resolution() -> void:
	var profile := F.rules()
	expect_true(profile.allow_type(JResTestItem, ["value", "child"]))
	var parent := JResTestItem.new()
	parent.child = JResTestItem.new()
	parent.child.value = F.hit(19)
	parent.value = parent.child.value
	var result := JRes.parse(JRes.stringify(parent, profile), JResTestItem, profile) as JResTestItem
	expect_not_null(result)
	if result:
		expect_true(is_same(result.child.value, result.value))
		expect_equal(result.value.get("power"), 19)


func test_strict_json_escaped_keys_and_optional_whitespace() -> void:
	var profile := F.rules()
	var report := JRes.Report.new()
	var text := JRes.stringify(F.hit(12), profile)
	var spaced := " \t\n" + text.replace('"power"', '"po\\u0077er"') + "\r\n"
	expect_not_null(JRes.parse(spaced, JResHit, profile, report))
	var duplicate := spaced.replace('"po\\u0077er"', '"power":1,"po\\u0077er"')
	expect_null(JRes.parse(duplicate, JResHit, profile, report))
	expect_not_equal(report.error, OK)


func test_unregistered_script_instance_in_generic_resource_slot() -> void:
	var profile := F.rules()
	expect_true(profile.allow_type(JResTestItem, ["value"]))
	var report := JRes.Report.new()
	var item := JResTestItem.new()
	item.value = JResHit
	expect_empty(JRes.stringify(item, profile, report))
	expect_not_equal(report.error, OK)
	item.value = Resource.new()
	expect_empty(JRes.stringify(item, profile, report))
	expect_not_equal(report.error, OK)
