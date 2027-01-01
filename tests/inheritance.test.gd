# SPDX-FileCopyrightText: 2026 RickyYCheng
# SPDX-License-Identifier: MIT

extends VestTest

const GROUP := ["primary", "effects", "lookup", "shapes", "by_name"]
const PULSE := ["pulses", "factor", "base_value", "stored_code"]


class AbstractNativeChild extends Shape2D:
	@export var amount := 1


func test_abstract_types_are_declarations_only() -> void:
	expect_false(JRes.Profile.new().allow_type(AbstractNativeChild, ["amount"], &"child"))
	expect_false(JRes.Profile.new().allow_type(JResTestEffectBase, ["base_value"]))
	expect_false(JRes.Profile.new().allow_type(JResTestScaledEffect, ["factor"]))
	expect_false(JRes.Profile.new().allow_builtin(&"Shape2D", ["custom_solver_bias"]))
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestEffectGroup, GROUP))
	var group := JResTestEffectGroup.new()
	group.effects = [null]
	group.lookup = {"idle": null}
	var data := JRes.from_native(group, profile)
	var copy := JRes.to_native(data, JResTestEffectGroup, profile) as JResTestEffectGroup
	expect_not_null(copy)
	if copy:
		expect_null(copy.primary)
		expect_true(copy.effects.is_same_typed(group.effects))
		expect_equal(copy.effects, [null])
		expect_true(copy.lookup.is_same_typed(group.lookup))
		expect_true(copy.lookup.has("idle"))
		expect_null(copy.lookup["idle"])
		expect_true(copy.shapes.is_same_typed(group.shapes))
		expect_true(copy.by_name.is_same_typed(group.by_name))
	var report := JRes.Report.new()
	data.primary = {"$type": "JResTestEffectBase", "base_value": 2}
	expect_null(JRes.to_native(data, JResTestEffectGroup, profile, report))
	expect_equal(report.path, "$.primary")
	group.primary = JResTestPulse.new()
	expect_empty(JRes.stringify(group, profile, report))
	expect_equal(report.path, "$.primary")


func test_abstract_script_and_native_slots_restore_concrete_instances() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResTestEffectGroup, GROUP))
	expect_true(profile.allow_type(JResTestPulse, PULSE))
	expect_true(profile.allow_builtin(&"CircleShape2D", ["radius"]))
	var pulse := JResTestPulse.new()
	pulse.base_value = 9
	pulse.factor = 4
	pulse.pulses = 3
	pulse.stored_code = 16
	pulse.preview_label = "not selected"
	var shape := CircleShape2D.new()
	shape.radius = 15.0
	var group := JResTestEffectGroup.new()
	group.primary = pulse
	group.effects = [pulse, null]
	group.lookup = {"first": pulse}
	group.shapes = [shape]
	group.by_name = {&"first": shape}
	var text := JRes.stringify(group, profile)
	expect_false(text.contains("preview_label"))
	expect_false(text.contains("runtime_value"))
	var copy := JRes.parse(text, JResTestEffectGroup, profile) as JResTestEffectGroup
	expect_not_null(copy)
	if copy:
		expect_true(copy.primary is JResTestPulse)
		expect_equal(copy.primary.evaluate(), 108)
		expect_equal(copy.primary.stored_code, 16)
		expect_equal(copy.primary.preview_label, "Preview")
		expect_equal(copy.effects.get_typed_script(), JResTestEffectBase)
		expect_equal(copy.lookup.get_typed_value_script(), JResTestScaledEffect)
		expect_true(is_same(copy.primary, copy.effects[0]))
		expect_true(is_same(copy.primary, copy.lookup["first"]))
		expect_equal(copy.shapes.get_typed_class_name(), &"Shape2D")
		expect_true(copy.shapes[0] is CircleShape2D)
		expect_true(is_same(copy.shapes[0], copy.by_name[&"first"]))
	var report := JRes.Report.new()
	var data := JRes.from_native(group, profile)
	data.lookup.first = data.by_name.first
	expect_null(JRes.to_native(data, JResTestEffectGroup, profile, report))
	expect_equal(report.path, "$.lookup[0]")


func test_inherited_fields_are_selected_per_concrete_class() -> void:
	var profile := JRes.Profile.new()
	expect_true(profile.allow_type(JResHit, ["power", "offset"]))
	var item := JResTestCritical.new()
	var report := JRes.Report.new()
	expect_empty(JRes.stringify(item, profile, report))
	expect_true(profile.allow_type(JResTestCritical, ["power", "multiplier"]))
	item.power = 41
	item.offset = Vector2(10, 2)
	var data := JRes.from_native(item, profile)
	expect_equal(data.power, 41)
	expect_false(data.has("offset"))
	expect_true(JRes.from_native(JResHit.new(), profile).has("offset"))
	data.offset = [10, 2]
	expect_null(JRes.to_native(data, JResTestCritical, profile, report))
	expect_not_equal(report.error, OK)


func test_project_type_hint_accepts_abstract_ancestors_without_registering_them() -> void:
	var original: Dictionary = ProjectSettings.get_setting("jres/types")
	var configured := original.duplicate()
	configured.JResTestPulse = PackedStringArray(PULSE)
	ProjectSettings.set_setting("jres/types", configured)
	var path := "res://.godot/pulse-%d.jres" % Time.get_ticks_usec()
	var pulse := JResTestPulse.new()
	pulse.base_value = 81
	expect_equal(ResourceSaver.save(pulse, path), OK)
	for hint: String in ["JResTestEffectBase", "JResTestScaledEffect", "JResTestPulse"]:
		expect_contains(ResourceLoader.get_recognized_extensions_for_type(hint), "jres")
		expect_true(ResourceLoader.exists(path, hint))
		var copy := ResourceLoader.load(path, hint, ResourceLoader.CACHE_MODE_IGNORE) as JResTestPulse
		expect_not_null(copy)
		if copy:
			expect_equal(copy.evaluate(), pulse.evaluate())
	var report := JRes.Report.new()
	expect_null(JRes.load(path, JResTestEffectBase, null, report))
	expect_not_equal(report.error, OK)
	expect_not_null(JRes.load(path, JResTestPulse, null, report))
	ProjectSettings.set_setting("jres/types", original)
	expect_equal(DirAccess.remove_absolute(path), OK)
